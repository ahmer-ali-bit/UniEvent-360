import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show DocumentSnapshot;
import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../core/utils/roll_number_parser.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_model.dart';
import '../data/models/event_sub_models.dart';
import '../data/repositories/inventory_repository.dart';
import '../features/inventory/logic/inventory_logic.dart';
import 'auth_provider.dart';

/// Roll number field states.
enum RollState { empty, invalid, looking, linked, unregistered, failed }

/// M20 — Issue Walk-in Ticket: roll lookup (app account → locked name),
/// tier + quantity, live price, payment and the issue transaction.
class WalkInProvider extends ChangeNotifier {
  WalkInProvider({
    required this._auth,
    required this._repository,
    required this.eventId,
    EventModel? initial,
    this.maxPerStudent = 5,
    this.lookupDelay = const Duration(milliseconds: 450),
    DateTime Function()? clock,
  }) : _event = initial,
       _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final InventoryRepository? _repository;
  final String eventId;
  final int maxPerStudent;
  final Duration lookupDelay;
  final DateTime Function() _clock;

  EventModel? _event;
  bool _eventReady = false;
  Map<String, InventoryModel> _inventory = const {};
  StreamSubscription<EventModel?>? _eventSub;
  StreamSubscription<List<InventoryModel>>? _invSub;

  RollState _rollState = RollState.empty;
  RollNumberInfo? _info;
  WalkInHolder? _linked;
  String _name = '';
  String? _rollError;
  Timer? _debounce;
  int _lookupToken = 0;

  String? _tierId;
  int _quantity = 1;
  WalkInPay _pay = WalkInPay.cash;
  bool _cashConfirmed = false;
  bool _issuing = false;
  AppException? _error;
  (BookingModel, List<TicketModel>)? _result;
  bool _disposed = false;

  List<BookingModel> _history = const [];
  DocumentSnapshot<Map<String, dynamic>>? _historyCursor;
  bool _historyAsked = false;
  bool _historyLoading = false;
  bool _historyMore = false;

  EventModel? get event => _event;
  bool get loading => _repository != null && !_eventReady;
  RollState get rollState => _rollState;
  String? get rollError => _rollError;
  String get name => _linked?.name ?? _name;
  String? get tierId => _tierId;
  int get quantity => _quantity;
  WalkInPay get pay => _pay;
  bool get free => _pay == WalkInPay.free;
  bool get cashConfirmed => _cashConfirmed;
  bool get issuing => _issuing;
  AppException? get error => _error;
  (BookingModel, List<TicketModel>)? get result => _result;
  DateTime get now => _clock();

  /// Walk-ins already issued for this event, newest first.
  List<BookingModel> get history => _history;
  bool get historyLoading => _historyLoading;
  bool get historyMore => _historyMore;

  /// Issued tickets can be reopened / shared until the event completes.
  bool get canReopen => switch (_event?.status) {
    null || EventStatus.completed || EventStatus.cancelled => false,
    _ => true,
  };

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void start() {
    final repo = _repository;
    if (repo == null) return;
    _eventSub = repo
        .watchEvent(eventId)
        .listen(
          (e) {
            _event = e;
            _eventReady = true;
            _pickTier();
            _notify();
            if (e != null && !_historyAsked) {
              _historyAsked = true;
              loadHistory();
            }
          },
          onError: (Object e) {
            _error = ErrorMapper.map(e);
            _eventReady = true;
            _notify();
          },
        );
    _invSub = repo.watchInventory(eventId).listen((list) {
      _inventory = {for (final i in list) i.tierId: i};
      _pickTier();
      _quantity = _quantity.clamp(1, _atLeast1(maxQuantity));
      _notify();
    }, onError: (_) {});
  }

  static int _atLeast1(int v) => v < 1 ? 1 : v;

  /// First tier with seats left (or the first tier).
  void _pickTier() {
    final tiers = _event?.sortedTiers ?? const [];
    if (tiers.isEmpty || tiers.any((t) => t.id == _tierId)) return;
    _tierId = tiers
        .firstWhere(
          (t) => (_inventory[t.id]?.available ?? 0) > 0,
          orElse: () => tiers.first,
        )
        .id;
  }

  // ───────────────────────── Holder ─────────────────────────

  void setRoll(String raw) {
    final value = RollNumberParser.normalize(raw);
    _debounce?.cancel();
    _lookupToken++;
    _linked = null;
    _rollError = null;
    _info = RollNumberParser.parse(value);
    if (value.isEmpty) {
      _rollState = RollState.empty;
    } else if (_info == null) {
      _rollState = RollState.invalid;
      if (value.length >= 13) _rollError = 'Not a valid IUB roll number';
    } else {
      _rollState = RollState.looking;
      _debounce = Timer(lookupDelay, _lookup);
    }
    _notify();
  }

  Future<void> _lookup() async {
    final repo = _repository, info = _info;
    if (repo == null || info == null) return;
    final token = _lookupToken;
    try {
      final found = await repo.lookupRoll(info.normalized);
      if (token != _lookupToken) return;
      _linked = found;
      _rollState = found == null ? RollState.unregistered : RollState.linked;
    } on AppException catch (e) {
      if (token != _lookupToken) return;
      _rollState = RollState.failed;
      _rollError = e.message;
    }
    _notify();
  }

  void setName(String v) {
    _name = v;
    _notify();
  }

  /// Linked account, or the roll's department (name typed below).
  WalkInHolder? get preview => switch ((_rollState, _info)) {
    (RollState.linked, _) => _linked,
    (RollState.unregistered, final info?) => WalkInHolder.fromRoll(info, _name),
    _ => null,
  };

  WalkInHolder? get holder {
    final p = preview;
    if (p == null) return null;
    if (!p.registered && InventoryLogic.holderName(p.name) != null) {
      return null;
    }
    return p;
  }

  // ───────────────────────── Ticket ─────────────────────────

  InventoryModel? inventoryOf(String tierId) => _inventory[tierId];

  TicketTier? get tier => _event?.tiers[_tierId];

  int get maxQuantity => InventoryLogic.maxQuantity(
    _tierId == null ? null : _inventory[_tierId],
    maxPerStudent,
  );

  void setTier(String id) {
    _tierId = id;
    _quantity = _quantity.clamp(1, _atLeast1(maxQuantity));
    _notify();
  }

  void setQuantity(int q) {
    _quantity = q;
    _notify();
  }

  void setPay(WalkInPay v) {
    _pay = v;
    _notify();
  }

  void setCashConfirmed(bool v) {
    _cashConfirmed = v;
    _notify();
  }

  PricingType? get pricingType => switch ((_event, preview)) {
    (final e?, final h?) => InventoryLogic.pricingFor(e, h),
    _ => null,
  };

  int get unitPrice {
    final e = _event, t = tier;
    if (e == null || t == null) return 0;
    return InventoryLogic.unitPrice(
      e,
      t,
      pricingType ?? PricingType.student,
      free: free,
    );
  }

  int get total => unitPrice * _quantity;

  /// The tier price itself is 0 → no cash step.
  bool get priceIsZero {
    final e = _event, t = tier;
    if (e == null || t == null) return true;
    return InventoryLogic.unitPrice(
          e,
          t,
          pricingType ?? PricingType.student,
          free: false,
        ) ==
        0;
  }

  // ───────────────────────── Checks ─────────────────────────

  (bool, String?) get open => switch (_event) {
    final e? => InventoryLogic.canIssue(e, now),
    null => (false, 'Event details are still loading.'),
  };

  bool get inventoryOk => maxQuantity >= _quantity && _quantity >= 1;

  (bool, String?) get attend => switch ((_event, preview)) {
    (final e?, final h?) => InventoryLogic.canAttend(e, h),
    _ => (false, null),
  };

  bool get canIssue =>
      !_issuing &&
      open.$1 &&
      holder != null &&
      tier != null &&
      inventoryOk &&
      attend.$1 &&
      (total == 0 || _cashConfirmed);

  Future<void> issue() async {
    final repo = _repository, staff = _auth.user, e = _event, h = holder;
    final id = _tierId;
    if (repo == null || staff == null || e == null || h == null) return;
    if (id == null || !canIssue) return;
    _issuing = true;
    _error = null;
    _notify();
    try {
      _result = await repo.issueWalkIn(
        event: e,
        staff: staff,
        holder: h,
        tierId: id,
        quantity: _quantity,
        pay: _pay,
      );
      if (_result case (final b, _)) _history = [b, ..._history];
    } finally {
      _issuing = false;
      _notify();
    }
  }

  /// "Issue another": clears the student, keeps the tier.
  void reset() {
    _debounce?.cancel();
    _lookupToken++;
    _result = null;
    _rollState = RollState.empty;
    _info = null;
    _linked = null;
    _name = '';
    _rollError = null;
    _quantity = 1;
    _pay = WalkInPay.cash;
    _cashConfirmed = false;
    _notify();
  }

  /// First page, or the next one with [more].
  Future<void> loadHistory({bool more = false}) async {
    final repo = _repository, e = _event;
    if (repo == null || e == null || _historyLoading) return;
    _historyLoading = true;
    _notify();
    try {
      final page = await repo.fetchBookings(
        event: e,
        filter: BookingFilter.walkIn,
        startAfter: more ? _historyCursor : null,
      );
      _history = [if (more) ..._history, ...page.items];
      _historyCursor = page.lastDoc;
      _historyMore = page.hasMore;
    } on AppException catch (err) {
      _error = err;
    } finally {
      _historyLoading = false;
      _notify();
    }
  }

  /// The QR tickets of an issued walk-in (to show / share again).
  Future<List<TicketModel>> ticketsOf(BookingModel b) async =>
      await _repository?.fetchTickets(b) ?? const [];

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _eventSub?.cancel();
    _invSub?.cancel();
    super.dispose();
  }
}
