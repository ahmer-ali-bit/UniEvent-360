import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart' show XFile;
import 'package:latlong2/latlong.dart';

import '../core/constants/app_constants.dart';
import '../core/constants/enums.dart';
import '../core/constants/event_categories.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/models/venue_model.dart';
import '../data/models/venue_slot.dart';
import '../data/repositories/event_repository.dart';
import '../data/repositories/venue_repository.dart';
import '../data/services/cloudinary_service.dart';
import '../features/events/logic/event_form_logic.dart';
import '../features/users/logic/scope_logic.dart';
import 'auth_provider.dart';
import 'map_picker_provider.dart';

enum EventImageState { uploading, failed, done }

/// One cover / gallery image. Picked images upload at once; the tile shows
/// a spinner, or a retry button when the upload failed.
class EventImage {
  const EventImage._(this.id, this.file, this.url, this.state);

  final int id;
  final XFile? file;
  final String? url;
  final EventImageState state;

  /// URL or local path / blob URL.
  String get source => url ?? file?.path ?? '';
}

enum ClashStatus { idle, checking, free, clash, failed }

enum DraftSaveState { idle, saving, saved, failed }

/// M18 — Create / Edit Event wizard (4 steps). Owns every choice of the
/// form, uploads images as soon as they are picked, auto-saves the draft
/// when a step is finished, runs the live anti-clash check, and submits.
class EventFormProvider extends ChangeNotifier {
  EventFormProvider({
    required this._auth,
    required this._repository,
    required this._venues,
    required this._cloudinary,
    this.initial,
    this.seatLimit,
    DateTime Function()? clock,
    this.clashDelay = const Duration(milliseconds: 500),
  }) : _clock = clock ?? DateTime.now {
    final i = initial;
    final me = _auth.user;
    final (start, end) = EventFormLogic.defaultSchedule(_clock());
    eventId = i?.id ?? _repository.newId();
    _title = i?.title ?? '';
    _description = i?.description ?? '';
    _category = EventCategories.all.any((c) => c.id == i?.category)
        ? i?.category
        : null;
    _audience = switch ((i, me)) {
      (final e?, _) when minorOnly => ScopeLogic.scopeOfEvent(e),
      (_, null) => StaffScope.university,
      (final e?, final u?)
          when ScopeLogic.levelOptions(
            u,
          ).contains(ScopeLogic.scopeOfEvent(e)) =>
        ScopeLogic.scopeOfEvent(e),
      (_, final u?) => ScopeLogic.eventScopeOf(u),
    };
    _start = i?.startAt ?? start;
    _end = i?.endAt ?? end;
    _venueId = (i?.venueId.isEmpty ?? true) ? null : i?.venueId;
    _customVenue = i != null && EventFormLogic.isCustomVenue(i);
    _placeName = _customVenue ? i!.venueName : '';
    _placeAddress = _customVenue ? i!.venueAddress : '';
    _placePoint = _customVenue && (i!.venueLat != 0 || i.venueLng != 0)
        ? LatLng(i.venueLat, i.venueLng)
        : null;
    _tags = [...?i?.interestTags];
    _images = [
      for (final u in [
        if (i != null && i.coverUrl.isNotEmpty) i.coverUrl,
        ...?i?.galleryUrls,
      ])
        EventImage._(_seq++, null, u, EventImageState.done),
    ];
    _speakers = [...?i?.speakers];
    _isFree = i?.isFree ?? false;
    _mode = i?.ticketMode ?? TicketMode.simple;
    _tiers = {
      for (final id in EventFormLogic.tierIds)
        id: i?.tiers[id] ?? EventFormLogic.presetTier(id),
    };
    _enabled = i == null || i.ticketMode == TicketMode.simple
        ? {...EventFormLogic.tierIds}
        : {...i.tiers.keys.where(EventFormLogic.tierIds.contains)};
    _bookingMode = i?.bookingMode ?? BookingMode.both;
    _allowOutsiders = i?.allowOutsiders ?? true;
    _refundAllowed = i?.refundAllowed ?? false;
    _refundCutoff = i?.refundCutoffHours ?? EventModel.defaultRefundCutoffHours;
    _refundNote = i?.refundNote ?? '';
    _stepsDone = i?.draftStep ?? 0;
    _step = i?.status == EventStatus.draft
        ? EventFormLogic.resumeStep(_stepsDone)
        : 0;
    _persisted = i != null;
    _saved = i == null ? null : _compose();
  }

  final AuthProvider _auth;
  final EventRepository _repository;
  final VenueRepository _venues;
  final CloudinaryService _cloudinary;
  final DateTime Function() _clock;

  /// Wait before the anti-clash query (typing / picking several values).
  final Duration clashDelay;

  /// Null = new event.
  final EventModel? initial;

  /// M32 "Max seats per event" (read live; null / 0 = no limit).
  final int Function()? seatLimit;
  late final String eventId;

  late String _title;
  late String _description;
  String? _category;

  /// Level + department / faculty: the organizer's scope (set by the
  /// admin who made them), or the approved event's own. Not editable.
  late StaffScope _audience;
  late DateTime _start;
  late DateTime _end;
  String? _venueId;
  late bool _customVenue;
  late String _placeName;
  late String _placeAddress;
  LatLng? _placePoint;
  String _autoName = '';
  List<VenueModel> _venueList = const [];
  bool _venuesLoaded = false;
  AppException? _venuesError;
  late List<String> _tags;
  late List<EventImage> _images;
  late List<SpeakerModel> _speakers;
  late bool _isFree;
  late TicketMode _mode;
  late Map<String, TicketTier> _tiers;
  late Set<String> _enabled;
  late BookingMode _bookingMode;
  late bool _allowOutsiders;
  late bool _refundAllowed;
  late int _refundCutoff;
  late String _refundNote;
  late int _step;
  late int _stepsDone;
  final Set<int> _tried = {};

  ClashStatus _clash = ClashStatus.idle;
  VenueSlot? _clashSlot;
  Timer? _clashTimer;
  int _clashToken = 0;
  Completer<void>? _clashDone;

  bool _submitting = false;
  bool _savingMinor = false;
  bool _submitted = false;
  bool _persisted = false;
  EventModel? _saved;
  DraftSaveState _draftState = DraftSaveState.idle;
  Future<void> _queue = Future.value();

  int _seq = 0;
  bool _disposed = false;

  // ───────────────────────── Getters ─────────────────────────

  bool get isEdit => initial != null;
  EventEditMode get editMode => initial == null
      ? EventEditMode.full
      : EventFormLogic.editMode(initial!, _clock());

  /// Approved / postponed: only description, media, speakers and tags.
  bool get minorOnly => editMode == EventEditMode.minor;

  /// Pending / rejected: changes are saved by re-submitting.
  bool get isResubmit =>
      initial?.status == EventStatus.pending ||
      initial?.status == EventStatus.rejected;

  /// Drafts (and new events) are saved as drafts; others never go back.
  bool get canSaveDraft =>
      !_submitted &&
      editMode == EventEditMode.full &&
      (initial == null || initial!.status == EventStatus.draft);

  String get title => _title;
  String get description => _description;
  String? get category => _category;
  StaffScope get audience => _audience;
  EventLevel get level => _audience.level;

  /// Audiences the organizer may pick (just the saved one when locked).
  List<StaffScope> get audienceOptions => switch (_auth.user) {
    final u? when !minorOnly => ScopeLogic.levelOptions(u),
    _ => [_audience],
  };

  /// Who reviews the submission (null for approved / postponed events).
  String? get approverName =>
      minorOnly ? null : _auth.user?.managerName ?? 'Super Admin';
  DateTime get start => _start;
  DateTime get end => _end;
  String? get venueId => _venueId;

  /// "Other place": typed name + map pin (not from the Venue Database).
  bool get customVenue => _customVenue;
  String get placeName => _placeName;
  String get placeAddress => _placeAddress;
  LatLng? get placePoint => _placePoint;
  List<VenueModel> get venues => _venueList;
  bool get venuesLoaded => _venuesLoaded;
  AppException? get venuesError => _venuesError;
  List<String> get tags => _tags;
  List<EventImage> get images => _images;
  List<SpeakerModel> get speakers => _speakers;
  bool get isFree => _isFree;
  TicketMode get mode => _mode;
  Map<String, TicketTier> get tiers => _tiers;
  Set<String> get enabledTiers => _enabled;
  BookingMode get bookingMode => _bookingMode;
  bool get allowOutsiders => _allowOutsiders;

  /// Faculty / department events only (university has no outsiders).
  bool get hasOutsiders => EventFormLogic.hasOutsiders(level);

  /// Other faculties / departments can book → they get their own price.
  bool get outsidersOn => hasOutsiders && _allowOutsiders;

  bool get refundAllowed => _refundAllowed && !_isFree;
  int get refundCutoff => _refundCutoff;
  String get refundNote => _refundNote;
  int get step => _step;
  int get stepsDone => _stepsDone;
  bool tried(int step) => _tried.contains(step);
  ClashStatus get clash => _clash;
  VenueSlot? get clashSlot => _clashSlot;
  bool get submitting => _submitting;
  bool get savingMinor => _savingMinor;
  bool get busy => _submitting || _savingMinor;
  DraftSaveState get draftState => _draftState;
  DateTime get now => _clock();

  bool get isAvailable {
    final uid = _auth.user?.uid;
    return uid != null && !uid.startsWith('demo-');
  }

  /// The chosen campus venue (null for "Other place").
  VenueModel? get venue {
    if (_customVenue) return null;
    for (final v in _venueList) {
      if (v.id == _venueId) return v;
    }
    return null;
  }

  /// The saved venue was deactivated / put under maintenance.
  bool get venueUnavailable =>
      _venuesLoaded &&
      !minorOnly &&
      !_customVenue &&
      initial != null &&
      initial!.venueId.isNotEmpty &&
      _venueId == null;

  bool get canAddImage => _images.length < AppConstants.maxGalleryImages;
  bool get uploading =>
      _images.any((i) => i.state == EventImageState.uploading);
  bool get uploadFailed =>
      _images.any((i) => i.state == EventImageState.failed);

  Map<String, TicketTier> get finalTiers => EventFormLogic.finalTiers(
    all: _tiers,
    enabled: _enabled,
    mode: _mode,
    isFree: _isFree,
    outsiders: outsidersOn,
  );

  TierCheck get tierCheck => EventFormLogic.checkTiers(
    tiers: finalTiers,
    isFree: _isFree,
    venueCapacity: venue?.capacity ?? 0,
    level: level,
    seatLimit: seatLimit?.call() ?? 0,
  );

  /// Unsaved changes (or images still uploading).
  bool get dirty =>
      !_submitted &&
      (_images.any((i) => i.url == null) ||
          (_saved == null ? _hasInput : _compose() != _saved));

  bool get _hasInput =>
      _title.trim().isNotEmpty ||
      _description.trim().isNotEmpty ||
      _category != null ||
      _venueId != null ||
      _placeName.trim().isNotEmpty ||
      _placePoint != null ||
      _tags.isNotEmpty ||
      _images.isNotEmpty ||
      _speakers.isNotEmpty;

  // ───────────────────────── Field errors ─────────────────────────

  String? get scheduleError => minorOnly
      ? null
      : EventFormLogic.startError(_start, _clock()) ??
            EventFormLogic.endError(_start, _end);

  String? get venueError {
    if (!_customVenue) return _venueId == null ? 'Choose a venue' : null;
    return EventFormLogic.placeNameError(_placeName);
  }

  String? get imagesError {
    if (_images.isEmpty) return 'Add at least a cover image';
    if (uploading) return 'Please wait — images are still uploading';
    if (uploadFailed) return 'Some images failed. Retry or remove them';
    return null;
  }

  /// First problem that blocks leaving [step] (null = fine).
  String? stepError(int step) => switch (step) {
    0 =>
      EventFormLogic.titleError(_title) ??
          EventFormLogic.descriptionError(_description) ??
          (minorOnly
              ? null
              : (_category == null ? 'Choose a category' : null) ??
                    scheduleError ??
                    venueError ??
                    (_clash == ClashStatus.clash && _clashSlot != null
                        ? EventFormLogic.clashMessage(_clashSlot!, _start)
                        : null)),
    1 => imagesError,
    2 => minorOnly ? null : tierCheck.formError ?? _firstTierError,
    _ => null,
  };

  String? get _firstTierError {
    final e = tierCheck.errors;
    return e.isEmpty ? null : 'Fix the ticket tiers (${e.values.first})';
  }

  // ───────────────────────── Setup ─────────────────────────

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Bookable venues (active, not under maintenance), A–Z.
  Future<void> loadVenues() async {
    _venuesError = null;
    _notify();
    try {
      final all = await _venues.fetchAll();
      _venueList = [
        for (final v in all)
          if (v.isBookable) v,
      ];
      if (_venueId != null && venue == null && !minorOnly && !_customVenue) {
        _venueId = null;
      }
      _venuesLoaded = true;
      _checkClash();
    } catch (e, st) {
      _venuesError = ErrorMapper.map(e, st);
    }
    _notify();
  }

  // ───────────────────────── Step 1 ─────────────────────────

  void setTitle(String v) {
    _title = v;
    _notify();
  }

  void setDescription(String v) {
    _description = v;
    _notify();
  }

  void setAudience(StaffScope v) {
    if (v == _audience || !audienceOptions.contains(v)) return;
    _audience = v;
    _notify();
  }

  void setCategory(String? v) {
    _category = v;
    _notify();
  }

  /// Moving the start keeps the event length.
  void setStart(DateTime v) {
    _end = EventFormLogic.shiftedEnd(_start, _end, v);
    _start = v;
    _checkClash();
    _notify();
  }

  void setEnd(DateTime v) {
    _end = v;
    _checkClash();
    _notify();
  }

  /// Campus venue. Seats are not filled in — the organizer types them.
  void setVenue(String? id) {
    _venueId = id;
    _checkClash();
    _notify();
  }

  /// Campus venue (false) or "Other place" (true).
  void setCustomVenue(bool v) {
    if (v == _customVenue) return;
    _customVenue = v;
    _checkClash();
    _notify();
  }

  void setPlaceName(String v) {
    _placeName = v;
    _notify();
  }

  void setPlaceAddress(String v) {
    _placeAddress = v;
    _notify();
  }

  /// Map picker result. A searched place name fills the venue name unless
  /// the organizer typed their own.
  void setPlace(PickedLocation l) {
    _placePoint = l.point;
    final address = l.address.trim();
    if (address.isNotEmpty) {
      _placeAddress = address.length > EventFormLogic.placeAddressMax
          ? address.substring(0, EventFormLogic.placeAddressMax)
          : address;
    }
    final name = l.name.trim();
    if (name.isNotEmpty &&
        (_placeName.trim().isEmpty || _placeName == _autoName)) {
      _placeName = name.length > EventFormLogic.placeNameMax
          ? name.substring(0, EventFormLogic.placeNameMax)
          : name;
      _autoName = _placeName;
    }
    _notify();
  }

  /// Returns false when the 5-tag limit is reached.
  bool toggleTag(String id) {
    if (_tags.contains(id)) {
      _tags = [..._tags]..remove(id);
    } else {
      if (_tags.length >= AppConstants.maxInterestTags) return false;
      _tags = [..._tags, id];
    }
    _notify();
    return true;
  }

  // ───────────────────────── Anti-clash ─────────────────────────

  void _checkClash() {
    _clashTimer?.cancel();
    final token = ++_clashToken;
    final id = _customVenue ? null : _venueId;
    if (minorOnly ||
        id == null ||
        EventFormLogic.endError(_start, _end) != null) {
      _clash = ClashStatus.idle;
      _clashSlot = null;
      _clashDone?.complete();
      _clashDone = null;
      return;
    }
    _clash = ClashStatus.checking;
    _clashDone ??= Completer<void>();
    final start = _start, end = _end;
    _clashTimer = Timer(clashDelay, () async {
      VenueSlot? slot;
      var status = ClashStatus.free;
      try {
        slot = await _repository.findClash(
          venueId: id,
          start: start,
          end: end,
          eventId: eventId,
        );
        if (slot != null) status = ClashStatus.clash;
      } catch (_) {
        status = ClashStatus.failed; // the submit transaction still checks
      }
      if (token != _clashToken || _disposed) return;
      _clash = status;
      _clashSlot = slot;
      _clashDone?.complete();
      _clashDone = null;
      _notify();
    });
  }

  /// Waits for a running check (Next pressed right after a change).
  Future<void> _awaitClash() async => _clashDone?.future;

  // ───────────────────────── Step 2 ─────────────────────────

  /// Adds and starts uploading. Returns how many were dropped (limit).
  int addImages(List<XFile> files) {
    final room = AppConstants.maxGalleryImages - _images.length;
    final take = files.take(room < 0 ? 0 : room).toList();
    final added = [
      for (final f in take)
        EventImage._(_seq++, f, null, EventImageState.uploading),
    ];
    _images = [..._images, ...added];
    _notify();
    for (final img in added) {
      unawaited(_upload(img));
    }
    return files.length - take.length;
  }

  Future<void> _upload(EventImage img) async {
    final file = img.file;
    if (file == null) return;
    EventImage next;
    try {
      final url = await _cloudinary.uploadImage(
        file,
        folder: 'events/$eventId',
      );
      next = EventImage._(img.id, file, url, EventImageState.done);
    } catch (_) {
      next = EventImage._(img.id, file, null, EventImageState.failed);
    }
    if (_disposed) return;
    _images = [for (final x in _images) x.id == img.id ? next : x];
    _notify();
    if (next.state == EventImageState.done && _persisted && !uploading) {
      _autosave();
    }
  }

  void retryImage(int id) {
    final img = _images.where((x) => x.id == id).firstOrNull;
    if (img == null || img.state != EventImageState.failed) return;
    final again = EventImage._(id, img.file, null, EventImageState.uploading);
    _images = [for (final x in _images) x.id == id ? again : x];
    _notify();
    unawaited(_upload(again));
  }

  void removeImage(int id) {
    _images = [
      for (final x in _images)
        if (x.id != id) x,
    ];
    _notify();
  }

  /// [to] = final index. The first image is the cover.
  void moveImage(int from, int to) {
    if (from < 0 || from >= _images.length) return;
    final list = [..._images];
    final img = list.removeAt(from);
    list.insert(to.clamp(0, list.length), img);
    _images = list;
    _notify();
  }

  Future<String> uploadSpeakerPhoto(XFile file) async {
    try {
      return await _cloudinary.uploadImage(
        file,
        folder: 'events/$eventId/speakers',
      );
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    }
  }

  String newSpeakerId() => 'sp${DateTime.now().microsecondsSinceEpoch}';

  /// Adds, or replaces the speaker with the same id.
  void saveSpeaker(SpeakerModel s) {
    final i = _speakers.indexWhere((x) => x.id == s.id);
    _speakers = i < 0 ? [..._speakers, s] : ([..._speakers]..[i] = s);
    _notify();
  }

  void removeSpeaker(String id) {
    _speakers = [
      for (final s in _speakers)
        if (s.id != id) s,
    ];
    _notify();
  }

  void moveSpeaker(int from, int to) {
    if (from < 0 || from >= _speakers.length) return;
    final list = [..._speakers];
    final s = list.removeAt(from);
    list.insert(to.clamp(0, list.length), s);
    _speakers = list;
    _notify();
  }

  // ───────────────────────── Step 3 ─────────────────────────

  void setFree(bool v) {
    _isFree = v;
    _notify();
  }

  void setAllowOutsiders(bool v) {
    _allowOutsiders = v;
    _notify();
  }

  void setMode(TicketMode m) {
    _mode = m;
    _notify();
  }

  void setTierEnabled(String id, bool on) {
    _enabled = on ? {..._enabled, id} : ({..._enabled}..remove(id));
    _notify();
  }

  void updateTier(
    String id, {
    int? studentPrice,
    int? outsiderPrice,
    int? capacity,
    List<String>? perks,
  }) {
    final t = _tiers[id];
    if (t == null) return;
    _tiers = {
      ..._tiers,
      id: t.copyWith(
        studentPrice: studentPrice,
        outsiderPrice: outsiderPrice,
        capacity: capacity,
        perks: perks,
      ),
    };
    _notify();
  }

  // ───────────────────────── Step 4 ─────────────────────────

  void setBookingMode(BookingMode m) {
    _bookingMode = m;
    _notify();
  }

  void setRefundAllowed(bool v) {
    _refundAllowed = v;
    _notify();
  }

  void setRefundCutoff(int hours) {
    _refundCutoff = hours;
    _notify();
  }

  void setRefundNote(String v) {
    _refundNote = v;
    _notify();
  }

  // ───────────────────────── Navigation ─────────────────────────

  /// Validates the current step, moves on and auto-saves the draft.
  /// Returns the blocking error (null = moved on).
  Future<String?> next() async {
    if (_step == 0) await _awaitClash();
    final err = stepError(_step);
    if (err != null) {
      _tried.add(_step);
      _notify();
      return err;
    }
    _stepsDone = max(_stepsDone, _step + 1);
    if (_step < EventFormLogic.stepCount - 1) _step++;
    _notify();
    _autosave();
    return null;
  }

  void back() {
    if (_step == 0) return;
    _step--;
    _notify();
  }

  /// Web step rail: any finished step, the next one, or a step before.
  bool canOpen(int step) => step <= _stepsDone || step < _step;

  void openStep(int step) {
    if (!canOpen(step) || step == _step) return;
    _step = step;
    _notify();
  }

  // ───────────────────────── Saving ─────────────────────────

  /// The event as it would be saved now (also used by the preview).
  EventModel compose() => _compose();

  EventModel _compose() {
    final i = initial;
    final me = _auth.user;
    final v = venue;
    final custom = _customVenue;
    final point = _placePoint;
    final sameVenue =
        !custom && v == null && _venueId != null && _venueId == i?.venueId;
    final urls = [for (final img in _images) ?img.url];
    final tiers = finalTiers;
    return EventModel(
      id: eventId,
      title: _title.trim(),
      description: _description.trim(),
      category: _category ?? '',
      level: audience.level,
      facultyCode: audience.facultyCode,
      departmentCode: audience.departmentCode,
      organizerId: i?.organizerId ?? me?.uid ?? '',
      organizerName: i?.organizerName ?? me?.name ?? '',
      venueId: custom ? '' : _venueId ?? '',
      venueName: custom
          ? _placeName.trim()
          : v?.name ?? (sameVenue ? i!.venueName : ''),
      venueAddress: custom
          ? _placeAddress.trim()
          : v?.address ?? (sameVenue ? i!.venueAddress : ''),
      venueLat: custom
          ? point?.latitude ?? 0
          : v?.lat ?? (sameVenue ? i!.venueLat : 0),
      venueLng: custom
          ? point?.longitude ?? 0
          : v?.lng ?? (sameVenue ? i!.venueLng : 0),
      startAt: _start,
      endAt: _end,
      coverUrl: urls.firstOrNull ?? '',
      galleryUrls: urls.skip(1).toList(growable: false),
      speakers: _speakers,
      interestTags: _tags,
      searchKeywords: i?.searchKeywords ?? const [],
      ticketMode: _mode,
      isFree: _isFree,
      tiers: tiers,
      totalCapacity: EventFormLogic.totalCapacity(tiers.values),
      bookingMode: _bookingMode,
      onlineBookingEnabled: _bookingMode.allowsOnline,
      allowOutsiders: _allowOutsiders,
      refundAllowed: refundAllowed,
      refundCutoffHours: _refundCutoff,
      refundNote: refundAllowed ? _refundNote.trim() : '',
      status: i?.status ?? EventStatus.draft,
      statusHistory: i?.statusHistory ?? const [],
      rejectionReason: i?.rejectionReason,
      adminFeedback: i?.adminFeedback,
      draftStep: _stepsDone,
      pendingChange: i?.pendingChange,
      refundOptOutUntil: i?.refundOptOutUntil,
      publishedAt: i?.publishedAt,
      completedAt: i?.completedAt,
      counters: i?.counters ?? const EventCounters(),
      createdAt: i?.createdAt,
      updatedAt: i?.updatedAt,
    );
  }

  /// Background save after a step / finished upload (errors shown in the
  /// header as "Not saved").
  void _autosave() {
    if (!canSaveDraft || _title.trim().isEmpty || !isAvailable) return;
    unawaited(_enqueue().catchError((_) {}));
  }

  Future<void> _enqueue() {
    final run = _queue.then((_) => _writeDraft());
    _queue = run.catchError((_) {});
    return run;
  }

  Future<void> _writeDraft() async {
    if (!canSaveDraft) return;
    final e = _compose();
    if (_persisted && e == _saved) return;
    _draftState = DraftSaveState.saving;
    _notify();
    try {
      await _repository.saveDraft(e, isNew: !_persisted);
      _persisted = true;
      _saved = e;
      _draftState = DraftSaveState.saved;
    } catch (err, st) {
      _draftState = DraftSaveState.failed;
      throw ErrorMapper.map(err, st);
    } finally {
      _notify();
    }
  }

  /// "Save Draft" button. Throws [AppException].
  Future<void> saveDraft() async {
    if (!isAvailable) throw AppException.permission();
    if (!canSaveDraft) {
      throw AppException.validation('This event is not a draft any more.');
    }
    if (_title.trim().isEmpty) {
      _tried.add(0);
      _notify();
      throw AppException.validation('Add an event title to save the draft.');
    }
    await _enqueue();
  }

  /// Submit (or re-submit) for approval. Jumps to the first step with a
  /// problem. Throws [AppException].
  Future<EventModel> submit() async {
    final actor = _auth.user;
    if (actor == null || !isAvailable) throw AppException.permission();
    if (busy) throw AppException.validation('Already submitting…');
    await _awaitClash();
    for (var s = 0; s < EventFormLogic.stepCount - 1; s++) {
      final err = stepError(s);
      if (err != null) {
        _tried.add(s);
        _step = s;
        _notify();
        throw AppException.validation(err);
      }
    }
    _submitting = true;
    _notify();
    try {
      await _queue;
      final saved = await _repository.submit(
        actor: actor,
        event: _compose(),
        now: _clock(),
      );
      _submitted = true;
      _persisted = true;
      _saved = saved;
      return saved;
    } catch (e, st) {
      final err = ErrorMapper.map(e, st);
      if (err.message.startsWith('Clash with')) {
        _step = 0;
        _checkClash();
      }
      throw err;
    } finally {
      _submitting = false;
      _notify();
    }
  }

  /// Approved / postponed event: saves the minor fields only.
  Future<EventModel> saveMinor() async {
    if (!isAvailable) throw AppException.permission();
    final err = stepError(0) ?? stepError(1);
    if (err != null) {
      _tried.addAll(const [0, 1]);
      _notify();
      throw AppException.validation(err);
    }
    _savingMinor = true;
    _notify();
    try {
      final saved = await _repository.saveMinor(_compose());
      _saved = _compose();
      _submitted = true;
      return saved;
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    } finally {
      _savingMinor = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _clashTimer?.cancel();
    _clashDone?.complete();
    super.dispose();
  }
}
