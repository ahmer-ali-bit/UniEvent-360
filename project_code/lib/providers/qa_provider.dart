import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/models/event_sub_models.dart';
import '../data/repositories/qa_repository.dart';
import '../features/qa/logic/qa_logic.dart';
import 'auth_provider.dart';
import 'connectivity_provider.dart';

/// M12 — Event Q&A (`/event/:id/qa`): pinned questions on top, then
/// Latest / Top (live, "Load more" raises the limit), likes with instant
/// feedback, replies on demand, report, delete and the composer.
class QaProvider extends ChangeNotifier {
  QaProvider({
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

  StreamSubscription<List<QuestionModel>>? _pinnedSub;
  StreamSubscription<List<QuestionModel>>? _listSub;

  EventModel? _event;
  AppException? _error;
  bool _eventLoading = false;
  QaSort _sort = QaSort.latest;
  int _limit = QaLogic.liveLimit;
  List<QuestionModel> _pinned = const [];
  List<QuestionModel> _items = const [];
  bool _pinnedReady = false;
  bool _listReady = false;
  bool _loadingMore = false;
  AppException? _listError;

  /// Optimistic likes until the listener shows the same state.
  final Map<String, QuestionModel> _optimistic = {};
  final Set<String> _liking = {};

  /// Posted in this visit → green "NEW" card.
  final Set<String> _mine = {};
  final Map<String, List<ReplyModel>> _replies = {};
  final Set<String> _expanded = {};
  final Set<String> _repliesLoading = {};
  final Set<String> _repliesDone = {};
  bool _posting = false;
  bool _disposed = false;

  EventModel? get event => _event;
  String? get uid => _auth.user?.uid;
  AppException? get error => _event == null ? _error : null;
  bool get loading => _event == null && _error == null;
  QaSort get sort => _sort;
  bool get posting => _posting;
  bool get loadingMore => _loadingMore;
  AppException? get listError => _listError;

  QaBlock? get block {
    final e = _event;
    return e == null ? null : QaLogic.askBlock(_auth.user, e);
  }

  QuestionModel _view(QuestionModel q) => _optimistic[q.id] ?? q;

  List<QuestionModel> get pinned => [for (final q in _pinned) _view(q)];

  /// The main list (pinned ones are shown above it).
  List<QuestionModel> get questions => _sort == QaSort.pinned
      ? const []
      : [for (final q in QaLogic.unpinned(_items)) _view(q)];

  bool get ready => _pinnedReady && (_sort == QaSort.pinned || _listReady);
  bool get hasMore => _sort != QaSort.pinned && _items.length >= _limit;
  bool get isEmpty => ready && _pinned.isEmpty && questions.isEmpty;

  bool isMine(QuestionModel q) => _mine.contains(q.id);
  bool isLiking(String qid) => _liking.contains(qid);
  bool isExpanded(String qid) => _expanded.contains(qid);
  bool repliesLoading(String qid) => _repliesLoading.contains(qid);
  List<ReplyModel> replies(String qid) => _replies[qid] ?? const [];
  bool moreReplies(QuestionModel q) =>
      !_repliesDone.contains(q.id) && replies(q.id).length < q.replyCount;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _ensureOnline() {
    if (!_connectivity.isOnline || _repository == null) {
      throw AppException.network();
    }
  }

  /// Event (shown at once when passed in) + the listeners.
  Future<void> start() async {
    final repo = _repository;
    _error = null;
    if (repo == null) {
      _error = AppException.network();
      _notify();
      return;
    }
    _watchPinned(repo);
    _watchList(repo);
    if (_eventLoading) return;
    _eventLoading = true;
    try {
      _event = await repo.event(eventId);
    } catch (err, st) {
      _error = ErrorMapper.map(err, st);
    } finally {
      _eventLoading = false;
      _notify();
    }
  }

  void _watchPinned(QaRepository repo) {
    _pinnedSub?.cancel();
    _pinnedSub = repo
        .watchQuestions(eventId, sort: QaSort.pinned, limit: QaLogic.maxPinned)
        .listen(
          (list) {
            _pinned = list;
            _pinnedReady = true;
            _settle(list);
            _notify();
          },
          // Pinned is optional: the list still works without it.
          onError: (Object _) {
            _pinnedReady = true;
            _notify();
          },
          cancelOnError: true,
        );
  }

  void _watchList(QaRepository repo) {
    _listSub?.cancel();
    _listSub = null;
    _listError = null;
    if (_sort == QaSort.pinned) return;
    _listSub = repo
        .watchQuestions(eventId, sort: _sort, limit: _limit)
        .listen(
          (list) {
            _items = list;
            _listReady = true;
            _loadingMore = false;
            _settle(list);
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

  /// Drops optimistic likes the server now agrees with.
  void _settle(List<QuestionModel> list) {
    final me = uid;
    if (me == null) return;
    for (final q in list) {
      final o = _optimistic[q.id];
      if (o != null && !_liking.contains(q.id)) {
        if (o.isLikedBy(me) == q.isLikedBy(me)) _optimistic.remove(q.id);
      }
    }
  }

  void setSort(QaSort s) {
    final repo = _repository;
    if (s == _sort || repo == null) return;
    _sort = s;
    _limit = QaLogic.liveLimit;
    _items = const [];
    _listReady = false;
    _loadingMore = false;
    _watchList(repo);
    _notify();
  }

  void loadMore() {
    final repo = _repository;
    if (!hasMore || _loadingMore || repo == null) return;
    _limit += QaLogic.liveLimit;
    _loadingMore = true;
    _watchList(repo);
    _notify();
  }

  Future<void> retry() => start();

  /// Posts my question (then shows Latest). Throws [AppException].
  Future<QuestionModel?> ask(String text) async {
    final e = _event, u = _auth.user;
    if (_posting || e == null || u == null) return null;
    _ensureOnline();
    _posting = true;
    _notify();
    try {
      final q = await _repository!.ask(user: u, event: e, text: text);
      _mine.add(q.id);
      setSort(QaSort.latest);
      return q;
    } catch (err, st) {
      throw ErrorMapper.map(err, st);
    } finally {
      _posting = false;
      _notify();
    }
  }

  /// Instant like / unlike; reverted when the write fails.
  Future<void> toggleLike(QuestionModel q) async {
    final me = uid;
    if (me == null || _liking.contains(q.id)) return;
    _ensureOnline();
    final shown = _view(q);
    _optimistic[q.id] = QaLogic.toggledLike(shown, me);
    _liking.add(q.id);
    _notify();
    try {
      await _repository!.toggleLike(eventId: eventId, qid: q.id, uid: me);
    } catch (err, st) {
      _optimistic.remove(q.id);
      throw ErrorMapper.map(err, st);
    } finally {
      _liking.remove(q.id);
      _settle([..._pinned, ..._items]);
      _notify();
    }
  }

  /// True when my report hid the question. Throws [AppException].
  Future<bool> report(QuestionModel q, ReportReason reason) async {
    final me = uid;
    if (me == null) return false;
    _ensureOnline();
    try {
      return await _repository!.report(
        eventId: eventId,
        qid: q.id,
        uid: me,
        reason: reason,
      );
    } catch (err, st) {
      throw ErrorMapper.map(err, st);
    }
  }

  Future<void> delete(QuestionModel q) async {
    final me = uid;
    if (me == null) return;
    _ensureOnline();
    try {
      await _repository!.delete(eventId: eventId, qid: q.id, uid: me);
      _mine.remove(q.id);
    } catch (err, st) {
      throw ErrorMapper.map(err, st);
    }
  }

  /// Shows / hides the replies (first page loads on the first open).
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
    _pinnedSub?.cancel();
    _listSub?.cancel();
    super.dispose();
  }
}
