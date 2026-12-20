import 'package:equatable/equatable.dart';

import '../../core/constants/enums.dart';
import 'model_utils.dart';

/// `settings/app` — system settings editable by the Super Admin (M32).
/// Missing document or fields → safe defaults ([AppSettings.defaults]).
class AppSettings extends Equatable {
  const AppSettings({
    this.paymentMode = PaymentMode.sandbox,
    this.registrationOpen = true,
    this.maintenanceMode = false,
    this.maxEventCapacityDefault = 2000,
    this.maxTicketsPerUserPerEvent = 5,
    this.waitlistOfferMinutes = 10,
    this.feedbackWindowDays = 7,
    this.reservationHoldMinutes = 10,
    this.refundOptOutHours = 48,
    this.criticalAlerts = true,
    this.updatedAt,
    this.updatedBy,
  });

  static const AppSettings defaults = AppSettings();

  /// Only `sandbox` or `live` (never `offline`).
  final PaymentMode paymentMode;
  final bool registrationOpen;
  final bool maintenanceMode;

  /// Highest total seats of one event (M32 "Max seats per event").
  final int maxEventCapacityDefault;
  final int maxTicketsPerUserPerEvent;
  final int waitlistOfferMinutes;
  final int feedbackWindowDays;
  final int reservationHoldMinutes;
  final int refundOptOutHours;

  /// Super Admins also get cancellation requests + failed refund runs.
  final bool criticalAlerts;
  final DateTime? updatedAt;
  final String? updatedBy;

  bool get isSandbox => paymentMode != PaymentMode.live;

  factory AppSettings.fromMap(Map<String, dynamic> m) {
    const d = AppSettings.defaults;
    final mode = PaymentMode.fromValue(Fx.strOrNull(m['paymentMode']));
    return AppSettings(
      paymentMode: mode == PaymentMode.live
          ? PaymentMode.live
          : PaymentMode.sandbox,
      registrationOpen: Fx.boolean(m['registrationOpen'], d.registrationOpen),
      maintenanceMode: Fx.boolean(m['maintenanceMode'], d.maintenanceMode),
      maxEventCapacityDefault: Fx.integer(
        m['maxEventCapacityDefault'],
        d.maxEventCapacityDefault,
      ),
      maxTicketsPerUserPerEvent: Fx.integer(
        m['maxTicketsPerUserPerEvent'],
        d.maxTicketsPerUserPerEvent,
      ),
      waitlistOfferMinutes: Fx.integer(
        m['waitlistOfferMinutes'],
        d.waitlistOfferMinutes,
      ),
      feedbackWindowDays: Fx.integer(
        m['feedbackWindowDays'],
        d.feedbackWindowDays,
      ),
      reservationHoldMinutes: Fx.integer(
        m['reservationHoldMinutes'],
        d.reservationHoldMinutes,
      ),
      refundOptOutHours: Fx.integer(
        m['refundOptOutHours'],
        d.refundOptOutHours,
      ),
      criticalAlerts: Fx.boolean(m['criticalAlerts'], d.criticalAlerts),
      updatedAt: Fx.dateOrNull(m['updatedAt']),
      updatedBy: Fx.strOrNull(m['updatedBy']),
    );
  }

  /// `updatedAt` / `updatedBy` are added by the repository.
  Map<String, dynamic> toMap() => {
    'paymentMode': paymentMode.value,
    'registrationOpen': registrationOpen,
    'maintenanceMode': maintenanceMode,
    'maxEventCapacityDefault': maxEventCapacityDefault,
    'maxTicketsPerUserPerEvent': maxTicketsPerUserPerEvent,
    'waitlistOfferMinutes': waitlistOfferMinutes,
    'feedbackWindowDays': feedbackWindowDays,
    'reservationHoldMinutes': reservationHoldMinutes,
    'refundOptOutHours': refundOptOutHours,
    'criticalAlerts': criticalAlerts,
  };

  PublicSettings get publicPart => PublicSettings(
    registrationOpen: registrationOpen,
    maintenanceMode: maintenanceMode,
  );

  AppSettings copyWith({
    PaymentMode? paymentMode,
    bool? registrationOpen,
    bool? maintenanceMode,
    int? maxEventCapacityDefault,
    int? maxTicketsPerUserPerEvent,
    int? waitlistOfferMinutes,
    int? feedbackWindowDays,
    int? reservationHoldMinutes,
    int? refundOptOutHours,
    bool? criticalAlerts,
  }) => AppSettings(
    paymentMode: paymentMode ?? this.paymentMode,
    registrationOpen: registrationOpen ?? this.registrationOpen,
    maintenanceMode: maintenanceMode ?? this.maintenanceMode,
    maxEventCapacityDefault:
        maxEventCapacityDefault ?? this.maxEventCapacityDefault,
    maxTicketsPerUserPerEvent:
        maxTicketsPerUserPerEvent ?? this.maxTicketsPerUserPerEvent,
    waitlistOfferMinutes: waitlistOfferMinutes ?? this.waitlistOfferMinutes,
    feedbackWindowDays: feedbackWindowDays ?? this.feedbackWindowDays,
    reservationHoldMinutes:
        reservationHoldMinutes ?? this.reservationHoldMinutes,
    refundOptOutHours: refundOptOutHours ?? this.refundOptOutHours,
    criticalAlerts: criticalAlerts ?? this.criticalAlerts,
    updatedAt: updatedAt,
    updatedBy: updatedBy,
  );

  @override
  List<Object?> get props => [
    paymentMode,
    registrationOpen,
    maintenanceMode,
    maxEventCapacityDefault,
    maxTicketsPerUserPerEvent,
    waitlistOfferMinutes,
    feedbackWindowDays,
    reservationHoldMinutes,
    refundOptOutHours,
    criticalAlerts,
    updatedAt,
    updatedBy,
  ];
}

/// `settings/public` — readable WITHOUT login (splash / register screens).
class PublicSettings extends Equatable {
  const PublicSettings({
    this.registrationOpen = true,
    this.maintenanceMode = false,
  });

  static const PublicSettings defaults = PublicSettings();

  final bool registrationOpen;
  final bool maintenanceMode;

  factory PublicSettings.fromMap(Map<String, dynamic> m) => PublicSettings(
    registrationOpen: Fx.boolean(m['registrationOpen'], true),
    maintenanceMode: Fx.boolean(m['maintenanceMode']),
  );

  Map<String, dynamic> toMap() => {
    'registrationOpen': registrationOpen,
    'maintenanceMode': maintenanceMode,
  };

  @override
  List<Object?> get props => [registrationOpen, maintenanceMode];
}
