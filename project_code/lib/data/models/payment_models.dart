import 'package:equatable/equatable.dart';

import '../../core/constants/enums.dart';
import 'model_utils.dart';

/// JazzCash / EasyPaisa receiving wallet.
class WalletAccount extends Equatable {
  const WalletAccount({required this.number, required this.title});

  /// `03XXXXXXXXX`.
  final String number;

  /// Account holder name shown in the wallet app.
  final String title;

  static WalletAccount? fromMap(Object? v) {
    if (v is! Map) return null;
    final m = Fx.map(v);
    return WalletAccount(
      number: Fx.str(m['number']),
      title: Fx.str(m['title']),
    );
  }

  Map<String, dynamic> toMap() => {'number': number, 'title': title};

  @override
  List<Object?> get props => [number, title];
}

/// Bank account for IBFT / Raast transfers.
class BankAccount extends Equatable {
  const BankAccount({
    required this.bankName,
    required this.title,
    required this.iban,
  });

  final String bankName;
  final String title;

  /// `PK36HABB0000001123456702` (24 chars).
  final String iban;

  static BankAccount? fromMap(Object? v) {
    if (v is! Map) return null;
    final m = Fx.map(v);
    return BankAccount(
      bankName: Fx.str(m['bankName']),
      title: Fx.str(m['title']),
      iban: Fx.str(m['iban']),
    );
  }

  Map<String, dynamic> toMap() => {
    'bankName': bankName,
    'title': title,
    'iban': iban,
  };

  @override
  List<Object?> get props => [bankName, title, iban];
}

/// `payoutAccounts/{organizerId}` — where students send money in live mode.
/// The money goes straight to the organizer (no gateway, no fees).
class PayoutAccounts extends Equatable {
  const PayoutAccounts({
    required this.organizerId,
    this.organizerName = '',
    this.jazzcash,
    this.easypaisa,
    this.bank,
    this.updatedAt,
  });

  final String organizerId;
  final String organizerName;
  final WalletAccount? jazzcash;
  final WalletAccount? easypaisa;
  final BankAccount? bank;
  final DateTime? updatedAt;

  /// Live payment methods this organizer can receive.
  List<PaymentMethod> get methods => [
    if (jazzcash != null) PaymentMethod.jazzcash,
    if (easypaisa != null) PaymentMethod.easypaisa,
    if (bank != null) PaymentMethod.bank,
  ];

  bool get hasAny => methods.isNotEmpty;

  /// (account title, number / IBAN, bank name) for one method.
  (String, String, String?)? receiver(PaymentMethod m) => switch (m) {
    PaymentMethod.jazzcash => switch (jazzcash) {
      final w? => (w.title, w.number, null),
      null => null,
    },
    PaymentMethod.easypaisa => switch (easypaisa) {
      final w? => (w.title, w.number, null),
      null => null,
    },
    PaymentMethod.bank => switch (bank) {
      final b? => (b.title, b.iban, b.bankName),
      null => null,
    },
    _ => null,
  };

  factory PayoutAccounts.fromMap(Map<String, dynamic> m, String id) =>
      PayoutAccounts(
        organizerId: id,
        organizerName: Fx.str(m['organizerName']),
        jazzcash: WalletAccount.fromMap(m['jazzcash']),
        easypaisa: WalletAccount.fromMap(m['easypaisa']),
        bank: BankAccount.fromMap(m['bank']),
        updatedAt: Fx.dateOrNull(m['updatedAt']),
      );

  /// `updatedAt` is added by the repository.
  Map<String, dynamic> toMap() => {
    'organizerName': organizerName,
    'jazzcash': jazzcash?.toMap(),
    'easypaisa': easypaisa?.toMap(),
    'bank': bank?.toMap(),
  };

  @override
  List<Object?> get props => [
    organizerId,
    organizerName,
    jazzcash,
    easypaisa,
    bank,
    updatedAt,
  ];
}
