import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart' show XFile;
import 'package:latlong2/latlong.dart';

import '../core/constants/app_constants.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../core/utils/validators.dart';
import '../data/models/event_model.dart';
import '../data/models/venue_model.dart';
import '../data/repositories/venue_repository.dart';
import '../data/services/cloudinary_service.dart';
import '../features/venues/logic/venue_logic.dart';
import 'auth_provider.dart';

/// One photo of the form: already on Cloudinary ([url]) or just picked.
class VenuePhoto {
  const VenuePhoto.remote(String this.url) : file = null;
  const VenuePhoto.local(XFile this.file) : url = null;

  final String? url;
  final XFile? file;

  /// URL or local path / blob URL (what [ImagePickerGrid]-style tiles show).
  String get source => url ?? file?.path ?? '';
}

/// Text fields of the form (the screen owns the controllers).
typedef VenueText = ({
  String name,
  String description,
  String capacity,
  String address,
  String phone,
});

enum VenueSaveStep { idle, checking, uploading, saving }

/// M27 — Add / Edit Venue: choices, photos, map pin, status, and the save
/// flow (duplicate check → upload new photos → one batch write).
/// Uploaded URLs are kept, so a retry after a failed save never uploads
/// the same photo twice.
class VenueFormProvider extends ChangeNotifier {
  VenueFormProvider({
    required this._auth,
    required this._repository,
    required this._cloudinary,
    this.initial,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _campus = _known(initial?.campus, VenueCatalog.campuses),
       _type = _known(initial?.type, VenueCatalog.types),
       _facilities = [
         for (final f in VenueCatalog.facilities)
           if (initial?.facilities.contains(f) ?? false) f,
       ],
       _photos = [
         for (final u in initial?.photoUrls ?? const <String>[])
           VenuePhoto.remote(u),
       ],
       _location = initial?.hasLocation ?? false
           ? LatLng(initial!.lat, initial.lng)
           : null,
       _active = initial?.isActive ?? true,
       _maintenance = initial?.isUnderMaintenance ?? false;

  final AuthProvider _auth;
  final VenueRepository _repository;
  final CloudinaryService _cloudinary;
  final DateTime Function() _clock;

  /// Null = Add Venue.
  final VenueModel? initial;

  String? _campus;
  String? _type;
  List<String> _facilities;
  List<VenuePhoto> _photos;
  LatLng? _location;
  bool _active;
  bool _maintenance;
  VenueSaveStep _step = VenueSaveStep.idle;
  int _uploadDone = 0;
  int _uploadTotal = 0;
  final Map<String, String> _uploaded = {};
  String? _newId;
  bool _disposed = false;

  static String? _known(String? v, List<String> list) =>
      list.contains(v) ? v : null;

  bool get isEdit => initial != null;
  String? get campus => _campus;
  String? get type => _type;
  List<String> get facilities => _facilities;
  List<VenuePhoto> get photos => _photos;
  LatLng? get location => _location;
  bool get active => _active;
  bool get maintenance => _maintenance;
  VenueSaveStep get step => _step;
  bool get busy => _step != VenueSaveStep.idle;
  int get uploadDone => _uploadDone;
  int get uploadTotal => _uploadTotal;
  bool get canAddPhoto => _photos.length < AppConstants.maxVenuePhotos;

  bool get isAvailable {
    final uid = _auth.user?.uid;
    return uid != null && !uid.startsWith('demo-');
  }

  /// Non-text choices changed since opening.
  bool get changed {
    final i = initial;
    if (i == null) {
      return _campus != null ||
          _type != null ||
          _facilities.isNotEmpty ||
          _photos.isNotEmpty ||
          _location != null ||
          !_active ||
          _maintenance;
    }
    return _campus != _known(i.campus, VenueCatalog.campuses) ||
        _type != _known(i.type, VenueCatalog.types) ||
        !listEquals(_facilities, [
          for (final f in VenueCatalog.facilities)
            if (i.facilities.contains(f)) f,
        ]) ||
        !listEquals([for (final p in _photos) p.source], i.photoUrls) ||
        _location != (i.hasLocation ? LatLng(i.lat, i.lng) : null) ||
        _active != i.isActive ||
        _maintenance != i.isUnderMaintenance;
  }

  /// Saving now would hide a venue that organizers can book today.
  bool get losesBooking =>
      initial?.isBookable == true && !(_active && !_maintenance);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void setCampus(String? v) {
    _campus = v;
    _notify();
  }

  void setType(String? v) {
    _type = v;
    _notify();
  }

  /// Keeps catalogue order (same picks = no change).
  void toggleFacility(String f) {
    final picked = {..._facilities};
    picked.contains(f) ? picked.remove(f) : picked.add(f);
    _facilities = [
      for (final x in VenueCatalog.facilities)
        if (picked.contains(x)) x,
    ];
    _notify();
  }

  /// Adds picked files up to the limit. Returns how many were dropped.
  int addPhotos(List<XFile> files) {
    final room = AppConstants.maxVenuePhotos - _photos.length;
    final take = files.take(room < 0 ? 0 : room).toList();
    _photos = [..._photos, for (final f in take) VenuePhoto.local(f)];
    _notify();
    return files.length - take.length;
  }

  void removePhoto(int i) {
    if (i < 0 || i >= _photos.length) return;
    _photos = [..._photos]..removeAt(i);
    _notify();
  }

  /// Long-press "Make cover": moves photo [i] to the front.
  void makeCover(int i) {
    if (i <= 0 || i >= _photos.length) return;
    final p = _photos[i];
    _photos = [p, ..._photos.where((x) => !identical(x, p))];
    _notify();
  }

  void setLocation(LatLng p) {
    _location = p;
    _notify();
  }

  void setActive(bool v) {
    _active = v;
    _notify();
  }

  void setMaintenance(bool v) {
    _maintenance = v;
    _notify();
  }

  /// Events that still need this venue (shown before hiding it).
  Future<List<EventModel>> holdingEvents() async {
    final i = initial;
    if (i == null) return const [];
    try {
      final now = _clock();
      return VenueLogic.holdingEvents(
        await _repository.eventsFrom(i.id, now),
        now,
      );
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    }
  }

  /// Validates, uploads new photos, writes the venue + audit log.
  /// Returns the saved venue. Throws [AppException].
  Future<VenueModel> save(VenueText t) async {
    final actor = _auth.user;
    final campus = _campus;
    final type = _type;
    final loc = _location;
    if (busy) throw AppException.validation('Already saving…');
    if (actor == null || !isAvailable) throw AppException.permission();
    if (campus == null || type == null) {
      throw AppException.validation('Choose the campus and venue type.');
    }
    if (loc == null) {
      throw AppException.validation('Pick the venue location on the map.');
    }
    final name = VenueLogic.cleanName(t.name);
    _step = VenueSaveStep.checking;
    _notify();
    try {
      final taken = await _repository.nameTaken(
        name: name,
        campus: campus,
        exceptId: initial?.id,
      );
      if (taken) {
        throw AppException.validation(
          'A venue with this name already exists in this campus.',
        );
      }
      final urls = await _upload();
      _step = VenueSaveStep.saving;
      _notify();
      final phone = t.phone.trim();
      final venue = VenueModel(
        id: initial?.id ?? (_newId ??= _repository.newId()),
        name: name,
        searchName: VenueLogic.searchKey(name),
        campus: campus,
        description: t.description.trim(),
        capacity: int.parse(t.capacity.trim()),
        type: type,
        facilities: _facilities,
        photoUrls: urls,
        lat: loc.latitude,
        lng: loc.longitude,
        address: t.address.trim(),
        phone: phone.isEmpty ? null : Validators.normalizePhone(phone),
        isActive: _active,
        isUnderMaintenance: _maintenance,
        createdBy: initial?.createdBy ?? actor.uid,
        createdAt: initial?.createdAt ?? _clock(),
        updatedAt: _clock(),
      );
      final before = initial;
      if (before == null) {
        await _repository.create(actor: actor, venue: venue);
      } else {
        await _repository.update(actor: actor, before: before, after: venue);
      }
      return venue;
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    } finally {
      _step = VenueSaveStep.idle;
      _notify();
    }
  }

  Future<List<String>> _upload() async {
    final pending = [
      for (final p in _photos)
        if (p.file case final f? when !_uploaded.containsKey(f.path)) f,
    ];
    _uploadDone = 0;
    _uploadTotal = pending.length;
    if (pending.isNotEmpty) {
      _step = VenueSaveStep.uploading;
      _notify();
    }
    for (final f in pending) {
      _uploaded[f.path] = await _cloudinary.uploadImage(f, folder: 'venues');
      _uploadDone++;
      _notify();
    }
    return [
      for (final p in _photos)
        if (p.url case final u?) u else _uploaded[p.source] ?? '',
    ];
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
