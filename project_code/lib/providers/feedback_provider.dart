import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_model.dart';
import '../data/models/event_sub_models.dart';
import '../data/repositories/feedback_repository.dart';
import '../features/feedback/logic/feedback_logic.dart';
import 'auth_provider.dart';
import 'settings_provider.dart';

/// M11 — Rate Event (`/feedback/:eventId`): stars (synced emoji row),
/// optional review + quick chips. Edit mode when I rated before.
class FeedbackProvider extends ChangeNotifier {
  FeedbackProvider({
    required this._auth,
    required this._settings,
    required this._repository,
    required this.eventId,
    EventModel? initial,
    DateTime Function()? clock,
  }) : _event = initial,
       _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final SettingsProvider _settings;
  final FeedbackRepository? _repository;
  final String eventId;
  final DateTime Function() _clock;

  EventModel? _event;
  TicketModel? _ticket;
  FeedbackModel? _mine;
  bool _loaded = false;
  AppException? _error;
  int _rating = 0;
  String _review = '';
  Set<String> _tags = {};
  bool _saving = false;
  bool _disposed = false;

  EventModel? get event => _event;
  TicketModel? get ticket => _ticket;
  FeedbackModel? get mine => _mine;
  bool get loaded => _loaded;
  AppException? get error => _error;
  int get rating => _rating;
  String get review => _review;
  Set<String> get tags => Set.unmodifiable(_tags);
  bool get saving => _saving;
  bool get editing => _mine != null;
  int get days => _settings.settings.feedbackWindowDays;
  DateTime get now => _clock();

  DateTime? get windowEnd {
    final e = _event;
    return e == null ? null : FeedbackLogic.windowEnd(e, days);
  }

  /// "Attended on …" = gate scan time (event start as a fallback).
  DateTime? get attendedOn => _ticket?.usedAt ?? _ticket?.eventStartAt;

  /// Null while loading or when rating is allowed.
  FeedbackBlock? get block {
    final e = _event;
    if (e == null || !_loaded) return null;
    return FeedbackLogic.block(
      event: e,
      attended: _ticket != null,
      now: _clock(),
      days: days,
    );
  }

  String? get reviewError => FeedbackLogic.reviewError(_review);

  /// Edit mode: something differs from the saved rating.
  bool get changed {
    final m = _mine;
    if (m == null) return true;
    return m.rating != _rating ||
        (m.review ?? '') != (FeedbackLogic.cleanReview(_review) ?? '') ||
        !setEquals(m.quickTags.toSet(), _tags);
  }

  bool get canSubmit =>
      _loaded &&
      _repository != null &&
      _ticket != null &&
      block == null &&
      FeedbackLogic.ratingError(_rating) == null &&
      reviewError == null &&
      changed &&
      !_saving;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    final repo = _repository;
    final uid = _auth.user?.uid;
    _loaded = false;
    _error = null;
    _notify();
    try {
      if (repo == null || uid == null) throw AppException.network();
      final c = await repo.load(eventId: eventId, uid: uid);
      _event = c.event;
      _ticket = c.ticket;
      _prefill(c.mine);
    } catch (err, st) {
      _error = ErrorMapper.map(err, st);
    } finally {
      _loaded = true;
      _notify();
    }
  }

  void _prefill(FeedbackModel? m) {
    _mine = m;
    if (m == null) return;
    _rating = m.rating;
    _review = m.review ?? '';
    _tags = m.quickTags.toSet();
  }

  void setRating(int v) {
    if (v < 1 || v > 5 || v == _rating) return;
    _rating = v;
    _notify();
  }

  void setReview(String v) {
    final was = reviewError;
    final wasChanged = changed;
    _review = v;
    if (was != reviewError || wasChanged != changed) _notify();
  }

  void toggleTag(String tag) {
    if (!FeedbackLogic.quickTags.contains(tag)) return;
    _tags = {..._tags};
    if (!_tags.remove(tag)) _tags.add(tag);
    _notify();
  }

  /// Saves the rating. True when saved.
  Future<bool> submit() async {
    final repo = _repository;
    final user = _auth.user;
    final t = _ticket;
    if (!canSubmit || repo == null || user == null || t == null) return false;
    _saving = true;
    _notify();
    try {
      final saved = await repo.submit(
        user: user,
        eventId: eventId,
        ticketId: t.ticketId,
        rating: _rating,
        review: _review,
        tags: _tags,
        windowDays: days,
      );
      _event = _event?.copyWith(counters: _counters(_mine?.rating, saved));
      _prefill(saved);
      return true;
    } catch (err, st) {
      throw ErrorMapper.map(err, st);
    } finally {
      _saving = false;
      _notify();
    }
  }

  /// The event's counters after my rating (no extra read).
  EventCounters? _counters(int? old, FeedbackModel saved) {
    final c = _event?.counters;
    if (c == null) return null;
    final (sum, count) = FeedbackLogic.delta(old, saved.rating);
    return EventCounters(
      bookings: c.bookings,
      waitlist: c.waitlist,
      ratingSum: c.ratingSum + sum,
      ratingCount: c.ratingCount + count,
      scanned: c.scanned,
      bookmarks: c.bookmarks,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
