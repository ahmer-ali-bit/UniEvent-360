import '../../core/constants/enums.dart';
import '../../core/utils/id_generator.dart';

/// Why a payment did not go through.
enum PaymentFailure {
  insufficientBalance(
    'INSUFFICIENT_BALANCE',
    'Insufficient balance. Please try again.',
  ),
  timeout('TIMEOUT', 'The payment timed out. No money was taken.');

  const PaymentFailure(this.code, this.message);
  final String code;
  final String message;

  static PaymentFailure? fromCode(String? code) {
    for (final f in values) {
      if (f.code == code) return f;
    }
    return null;
  }
}

class PaymentRequest {
  const PaymentRequest({
    required this.bookingId,
    required this.amount,
    required this.method,
    required this.account,
  });

  final String bookingId;
  final int amount;
  final PaymentMethod method;

  /// Wallet number or card number.
  final String account;
}

class PaymentResult {
  const PaymentResult({
    required this.transactionId,
    required this.at,
    this.failure,
  });

  final String transactionId;
  final DateTime at;
  final PaymentFailure? failure;

  bool get success => failure == null;
}

abstract interface class PaymentGateway {
  Future<PaymentResult> pay(PaymentRequest request);
}

/// Test checkout — no real money. Account ending `0000` → insufficient
/// balance, `1111` → timeout, anything else → success (after [delay]).
/// The booking is only confirmed if the rules see sandbox mode is ON.
class SandboxPaymentGateway implements PaymentGateway {
  const SandboxPaymentGateway({
    this.delay = const Duration(seconds: 2),
    this.clock = DateTime.now,
  });

  final Duration delay;
  final DateTime Function() clock;

  @override
  Future<PaymentResult> pay(PaymentRequest request) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final digits = request.account.replaceAll(RegExp('[^0-9]'), '');
    final at = clock();
    return PaymentResult(
      transactionId: IdGenerator.transactionId(now: at),
      at: at,
      failure: digits.endsWith('0000')
          ? PaymentFailure.insufficientBalance
          : digits.endsWith('1111')
          ? PaymentFailure.timeout
          : null,
    );
  }
}
