import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/models/event_sub_models.dart';
import '../data/repositories/qa_repository.dart';
import '../features/qa/logic/qa_logic.dart';
import '../features/qa/logic/qa_moderation_logic.dart';
import 'auth_provider.dart';
import 'connectivity_provider.dart';

/// M23 — Q&A Moderation (`/o/event/:id/qa`, `/a/review/:eventId/qa`):
/// stat cards, filter tabs + sort (live, "Load more" raises the limit),
/// pinned on top of All, reply / edit / delete, pin, hide, clear reports.
class QaModerationProvider extends ChangeNotifier {
  QaModerationProvider({
    required this._auth,
    required this._connectivity,
    required this._repository,
    required this.eventId,
    EventModel? initial,
  }) : _event = initial;

  final AuthProvider _auth;
  final ConnectivityProvider _connectivity;
  final QaRepository? _repository;
  final String eventId;

  /// Counts follow the live list, at most once per this delay.
  static const Duration countsDelay = Duration(milliseconds: 800);

  StreamSubscription<List<QuestionModel>>? _pinnedSub;
  StreamSubscription<List<QuestionModel>>? _listSub;
  Timer? _countsTimer;

  EventModel? _event;
  AppException? _error;
  bool _eventLoading = false;
  QaFilter _filter = QaFilter.all;
  QaOrder _order = QaOrder.newest;
  int _limit = QaModerationLogic.pageSize;
  List<QuestionModel> _pinned = const [];
  List<QuestionModel> _items = const [];
  bool _pinnedReady = false;
  bool _listReady = false;
  bool _loadingMore = false;
  AppException? _listError;
  QaModCounts? _counts;

  final Set<String> _busy = {};
  final Map<String, List<ReplyModel>> _replies = {};
  final Set<String> _expanded = {};
  final Set<String> _repliesLoading = {};
  final Set<String> _repliesDone = {};

  /// Composer: replying to [target] (or editing [editing] of it).
  QuestionModel? _target;
  ReplyModel? _editing;
  bool _posting = false;
  bool _disposed = false;

  EventModel? get event => _event;
  String? get uid => _auth.user?.uid;
  AppException? get error => _error;
  bool get loading => _event == null && _error == null;
  bool get allowed {
    final e = _event;
    return e != null && QaModerationLogic.canModerate(_auth.user, e);
  }

  QaFilter get filter => _filter;
  QaOrder get order => _order;
  QaModCounts? get counts => _counts;
  bool get loadingMore => _loadingMore;
  AppException? get listError => _listError;
  QuestionModel? get target => _target;
  ReplyModel? get editing => _editing;
  bool get posting => _posting;

  /// Pinned questions above the All list.
  List<QuestionModel> get pinned =>
      _filter == QaFilter.all ? _pinned : const [];

  List<QuestionModel> get questions =>
      _filter == QaFilter.all ? QaLogic.unpinned(_items) : _items;

  bool get ready => _listReady && (_filter != QaFilter.all || _pinnedReady);
  bool get hasMore => _items.length >= _limit;
  bool get isEmpty => ready && pinned.isEmpty && questions.isEmpty;

  bool isBusy(String qid) => _busy.contains(qid);
  bool isExpanded(String qid) => _expanded.contains(qid);
  bool repliesLoading(String qid) => _repliesLoading.contains(qid);
  List<ReplyModel> replies(String qid) => _replies[qid] ?? const [];
  bool moreReplies(QuestionModel q) =>
      !_repliesDone.contains(q.id) && replies(q.id).length < q.replyCount;

  /// Why [q] can't be pinned now (null = OK).
  String? pinBlock(QuestionModel q) => QaModerationLogic.pinBlock(
    q,
    [
      for (final x in _pinned)
        if (x.id != q.id) x,
    ].length,
  );

  bool canEdit(ReplyModel r) => QaModerationLogic.canEditReply(r, uid);
  bool canDelete(ReplyModel r) =>
      QaModerationLogic.canDeleteReply(r, _auth.user);

  /// The newest copy of [qid] from the live lists.
  QuestionModel? find(String qid) {
    for (final q in [..._pinned, ..._items]) {
      if (q.id == qid) return q;
    }
    return null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  QaRepository _online() {
    final repo = _repository;
    if (!_connectivity.isOnline || repo == null) throw AppException.network();
    return repo;
  }

  // ───────────────────────── Loading ─────────────────────────

  /// Event first (the moderator check needs it), then the listeners.
  Future<void> start() async {
    final repo = _repository;
    _error = null;
    if (repo == null) {
      _error = AppException.network();
      _notify();
      return;
    }
    if (_eventLoading) return;
    _eventLoading = true;
    _notify();
    try {
      _event = await repo.event(eventId);
    } catch (err, st) {
      _error = ErrorMapper.map(err, st);
    } finally {
      _eventLoading = false;
    }
    if (_error == null && allowed) {
      _watchPinned(repo);
      _watchList(repo);
      unawaited(refreshCounts());
    }
    _notify();
  }

  void _watchPinned(QaRepository repo) {
    _pinnedSub?.cancel();
    _pinnedSub = repo
        .watchModeration(
          eventId,
          filter: QaFilter.pinned,
          order: QaOrder.newest,
          limit: QaLogic.maxPinned,
        )
        .listen(
          (list) {
            _pinned = list;
            _pinnedReady = true;
            _notify();
          },
          onError: (Object _) {
            _pinnedReady = true;
            _notify();
          },
          cancelOnError: true,
        );
  }

  void _watchList(QaRepository repo) {
    _listSub?.cancel();
    _listError = null;
    _listSub = repo
        .watchModeration(eventId, filter: _filter, order: _order, limit: _limit)
        .listen(
          (list) {
            _items = list;
            _listReady = true;
            _loadingMore = false;
            _scheduleCounts();
            _notify();
          },
          onError: (Object e) {
            _listError = e is AppException ? e : AppException.unknown(e);
            _listReady = true;
            _loadingMore = false;
            _notify();
          },
          cancelOnError: true,
        );
  }

  void _scheduleCounts() {
    _countsTimer?.cancel();
    _countsTimer = Timer(countsDelay, () => unawaited(refreshCounts()));
  }

  /// Stat cards; a failure keeps the old numbers.
  Future<void> refreshCounts() async {
    final repo = _repository;
    if (repo == null || _disposed) return;
    try {
      _counts = await repo.moderationCounts(eventId);
      _notify();
    } on AppException {
      // Optional: the list still works without the numbers.
    }
  }

  void setFilter(QaFilter f) {
    final repo = _repository;
    if (f == _filter || repo == null) return;
    _filter = f;
    _restart(repo);
  }

  void setOrder(QaOrder o) {
    final repo = _repository;
    if (o == _order || repo == null) return;
    _order = o;
    _restart(repo);
  }

  void _restart(QaRepository repo) {
    _limit = QaModerationLogic.pageSize;
    _items = const [];
    _listReady = false;
    _loadingMore = false;
    _watchList(repo);
    _notify();
  }

  void loadMore() {
    final repo = _repository;
    if (!hasMore || _loadingMore || repo == null) return;
    _limit += QaModerationLogic.pageSize;
    _loadingMore = true;
    _watchList(repo);
    _notify();
  }

  Future<void> retry() => start();

  // ───────────────────────── Composer ─────────────────────────

  void startReply(QuestionModel q) {
    _target = q;
    _editing = null;
    _notify();
  }

  void startEdit(QuestionModel q, ReplyModel r) {
    _target = q;
    _editing = r;
    _notify();
  }

  void closeComposer() {
    if (_posting) return;
    _target = null;
    _editing = null;
    _notify();
  }

  /// Posts / saves the composer text. True when done.
  Future<bool> submit(String text) async {
    final q = _target, e = _event, u = _auth.user;
    if (_posting || q == null || e == null || u == null) return false;
    final repo = _online();
    final edit = _editing;
    _posting = true;
    _notify();
    try {
      if (edit == null) {
        final r = await repo.reply(staff: u, event: e, qid: q.id, text: text);
        if (_replies.containsKey(q.id) && _repliesDone.contains(q.id)) {
          _replies[q.id] = [...replies(q.id), r];
        }
      } else {
        final r = await repo.editReply(
          staff: u,
          event: e,
          qid: q.id,
          reply: edit,
          text: text,
        );
        _replace(q.id, r);
      }
      _target = null;
      _editing = null;
      unawaited(refreshCounts());
      return true;
    } catch (err, st) {
      throw ErrorMapper.map(err, st);
    } finally {
      _posting = false;
      _notify();
    }
  }

  void _replace(String qid, ReplyModel r) {
    final list = _replies[qid];
    if (list == null) return;
    _replies[qid] = [for (final x in list) x.id == r.id ? r : x];
  }

  // ───────────────────────── Moderation ─────────────────────────

  Future<void> _run(String qid, Future<void> Function(QaRepository) job) async {
    if (_busy.contains(qid)) return;
    final repo = _online();
    _busy.add(qid);
    _notify();
    try {
      await job(repo);
      unawaited(refreshCounts());
    } catch (err, st) {
      throw ErrorMapper.map(err, st);
    } finally {
      _busy.remove(qid);
      _notify();
    }
  }

  Future<void> togglePin(QuestionModel q) => _run(
    q.id,
    (repo) => repo.setPinned(
      staff: _auth.user!,
      event: _event!,
      qid: q.id,
      pinned: !q.isPinned,
    ),
  );

  Future<void> toggleHidden(QuestionModel q) => _run(
    q.id,
    (repo) => repo.setHidden(
      staff: _auth.user!,
      event: _event!,
      qid: q.id,
      hidden: !q.isHidden,
    ),
  );

  Future<void> clearReports(QuestionModel q) => _run(
    q.id,
    (repo) => repo.clearReports(staff: _auth.user!, event: _event!, qid: q.id),
  );

  Future<void> deleteReply(QuestionModel q, ReplyModel r) =>
      _run(q.id, (repo) async {
        await repo.deleteReply(
          staff: _auth.user!,
          event: _event!,
          qid: q.id,
          reply: r,
        );
        final list = _replies[q.id];
        if (list != null) {
          _replies[q.id] = [
            for (final x in list)
              if (x.id != r.id) x,
          ];
        }
        if (_editing?.id == r.id) {
          _target = null;
          _editing = null;
        }
      });

  // ───────────────────────── Replies ─────────────────────────

  /// Shows / hides every reply (first page loads on the first open).
  Future<void> toggleReplies(QuestionModel q) async {
    if (!_expanded.remove(q.id)) {
      _expanded.add(q.id);
      if (!_replies.containsKey(q.id)) {
        _notify();
        await _loadReplies(q);
        return;
      }
    }
    _notify();
  }

  Future<void> loadMoreReplies(QuestionModel q) => _loadReplies(q);

  Future<void> _loadReplies(QuestionModel q) async {
    final repo = _repository;
    if (repo == null || _repliesLoading.contains(q.id)) return;
    final have = replies(q.id);
    _repliesLoading.add(q.id);
    _notify();
    try {
      final page = await repo.replies(
        eventId,
        q.id,
        after: have.isEmpty ? null : have.last.createdAt,
      );
      _replies[q.id] = [...have, ...page];
      if (page.length < QaLogic.repliesPage) _repliesDone.add(q.id);
    } catch (err, st) {
      if (have.isEmpty) _expanded.remove(q.id);
      throw ErrorMapper.map(err, st);
    } finally {
      _repliesLoading.remove(q.id);
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _countsTimer?.cancel();
    _pinnedSub?.cancel();
    _listSub?.cancel();
    super.dispose();
  }
}
