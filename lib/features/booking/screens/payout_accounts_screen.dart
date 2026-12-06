import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/payment_models.dart';
import '../../../data/repositories/payout_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/payout_provider.dart';
import '../../event_details/widgets/details_widgets.dart';
import '../logic/booking_logic.dart';
import '../widgets/booking_widgets.dart';

/// M07 — Organizer payout accounts (`/o/payout-accounts`): where students
/// send money in Live mode. Shown to students only during checkout.
class PayoutAccountsScreen extends StatelessWidget {
  const PayoutAccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => PayoutProvider(
        auth: c.read<AuthProvider>(),
        repository: c.read<PayoutRepository?>(),
      )..load(),
      child: const _PayoutView(),
    );
  }
}

class _PayoutView extends StatefulWidget {
  const _PayoutView();

  @override
  State<_PayoutView> createState() => _PayoutViewState();
}

class _PayoutViewState extends State<_PayoutView> {
  final _form = GlobalKey<FormState>();
  final _jcTitle = TextEditingController();
  final _jcNumber = TextEditingController();
  final _epTitle = TextEditingController();
  final _epNumber = TextEditingController();
  final _bankName = TextEditingController();
  final _bankTitle = TextEditingController();
  final _iban = TextEditingController();
  bool _jc = false;
  bool _ep = false;
  bool _bank = false;
  bool _filled = false;

  @override
  void dispose() {
    for (final c in [
      _jcTitle,
      _jcNumber,
      _epTitle,
      _epNumber,
      _bankName,
      _bankTitle,
      _iban,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(PayoutAccounts? a) {
    _filled = true;
    if (a == null) return;
    if (a.jazzcash case final w?) {
      _jc = true;
      _jcTitle.text = w.title;
      _jcNumber.text = w.number;
    }
    if (a.easypaisa case final w?) {
      _ep = true;
      _epTitle.text = w.title;
      _epNumber.text = w.number;
    }
    if (a.bank case final b?) {
      _bank = true;
      _bankName.text = b.bankName;
      _bankTitle.text = b.title;
      _iban.text = b.iban;
    }
  }

  Future<void> _save(PayoutProvider p) async {
    if (!_jc && !_ep && !_bank) {
      context.showToast(
        'Turn on at least one account',
        type: ToastType.warning,
      );
      return;
    }
    if (!(_form.currentState?.validate() ?? false)) return;
    WalletAccount wallet(TextEditingController t, TextEditingController n) =>
        WalletAccount(
          title: t.text.trim(),
          number: PaymentValidators.digits(n.text),
        );
    try {
      await p.save(
        jazzcash: _jc ? wallet(_jcTitle, _jcNumber) : null,
        easypaisa: _ep ? wallet(_epTitle, _epNumber) : null,
        bank: _bank
            ? BankAccount(
                bankName: _bankName.text.trim(),
                title: _bankTitle.text.trim(),
                iban: PaymentValidators.normalizeIban(_iban.text),
              )
            : null,
      );
      if (!mounted) return;
      context.showToast('Payout accounts saved', type: ToastType.success);
      if (context.canPop()) context.pop();
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PayoutProvider>();
    if (p.loaded && !_filled) _fill(p.accounts);
    final Widget body;
    if (p.error case final err? when !p.loaded) {
      body = ErrorState(message: err.message, onRetry: p.load);
    } else if (!p.loaded) {
      body = const AppLoader();
    } else {
      body = LayoutBuilder(
        builder: (context, c) => bookingWide(context, c) ? _web(p) : _phone(p),
      );
    }
    return Scaffold(
      appBar: const AppAppBar(title: 'Payout Accounts', centerTitle: true),
      body: body,
    );
  }

  // ───────────────────────── Sections ─────────────────────────

  Widget _note() => const InfoBanner(
    icon: Icons.verified_user_outlined,
    title: 'How Live payments work',
    message:
        'Students send money straight to these accounts, then enter the TID '
        'and upload the receipt. You check it in your wallet / bank app and '
        'approve — the ticket is issued instantly. UniEvent 360 never holds '
        'money.',
  );

  Widget _section({
    required PaymentMethod method,
    required String subtitle,
    required bool on,
    required ValueChanged<bool> onChanged,
    required List<Widget> fields,
  }) {
    final pal = context.palette;
    return DetailsCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PaymentBrand(method: method),
              AppSpacing.h12,
              Expanded(
                child: Text(
                  subtitle,
                  style: AppTextStyles.caption.copyWith(
                    color: pal.textSecondary,
                  ),
                ),
              ),
              Switch.adaptive(value: on, onChanged: onChanged),
            ],
          ),
          AnimatedSize(
            duration: AppMotion.normal,
            curve: AppMotion.enter,
            alignment: Alignment.topCenter,
            child: !on
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < fields.length; i++) ...[
                          if (i > 0) AppSpacing.v12,
                          fields[i],
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  List<Widget> _wallet(TextEditingController title, TextEditingController n) =>
      [
        AppTextField(
          label: 'Account title',
          hint: 'Name on the wallet',
          controller: title,
          isRequired: true,
          textCapitalization: TextCapitalization.words,
          prefixIcon: Icons.person_outline_rounded,
          validator: PaymentValidators.name,
        ),
        AppTextField(
          label: 'Wallet number',
          hint: '03XXXXXXXXX',
          controller: n,
          isRequired: true,
          keyboardType: TextInputType.phone,
          prefixIcon: Icons.phone_iphone_rounded,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(11),
          ],
          validator: PaymentValidators.wallet,
        ),
      ];

  List<Widget> _sections() => [
    _section(
      method: PaymentMethod.jazzcash,
      subtitle: 'Mobile wallet',
      on: _jc,
      onChanged: (v) => setState(() => _jc = v),
      fields: _wallet(_jcTitle, _jcNumber),
    ),
    _section(
      method: PaymentMethod.easypaisa,
      subtitle: 'Mobile wallet',
      on: _ep,
      onChanged: (v) => setState(() => _ep = v),
      fields: _wallet(_epTitle, _epNumber),
    ),
    _section(
      method: PaymentMethod.bank,
      subtitle: 'IBFT / Raast transfer',
      on: _bank,
      onChanged: (v) => setState(() => _bank = v),
      fields: [
        AppTextField(
          label: 'Bank name',
          hint: 'e.g. HBL, Meezan Bank',
          controller: _bankName,
          isRequired: true,
          textCapitalization: TextCapitalization.words,
          prefixIcon: Icons.account_balance_outlined,
          validator: (v) =>
              (v ?? '').trim().length < 2 ? 'Enter the bank name' : null,
        ),
        AppTextField(
          label: 'Account title',
          hint: 'Name on the account',
          controller: _bankTitle,
          isRequired: true,
          textCapitalization: TextCapitalization.words,
          prefixIcon: Icons.person_outline_rounded,
          validator: PaymentValidators.name,
        ),
        AppTextField(
          label: 'IBAN',
          hint: 'PK36SCBL0000001123456702',
          controller: _iban,
          isRequired: true,
          textCapitalization: TextCapitalization.characters,
          prefixIcon: Icons.numbers_rounded,
          inputFormatters: [LengthLimitingTextInputFormatter(34)],
          validator: PaymentValidators.iban,
        ),
      ],
    ),
  ];

  Widget _saveButton(PayoutProvider p) => AppButton(
    label: 'Save Accounts',
    icon: Icons.check_rounded,
    isLoading: p.saving,
    onPressed: p.saving ? null : () => _save(p),
  );

  Widget _phone(PayoutProvider p) {
    final items = [_note(), ..._sections()];
    return Form(
      key: _form,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: AppSpacing.pageAll,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) AppSpacing.v16,
                  items[i].staggered(i),
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.sm,
                AppSpacing.page,
                AppSpacing.md,
              ),
              child: _saveButton(p),
            ),
          ),
        ],
      ),
    );
  }

  Widget _web(PayoutProvider p) {
    final sections = _sections();
    return Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < sections.length; i++) ...[
                        if (i > 0) AppSpacing.v16,
                        sections[i].staggered(i),
                      ],
                    ],
                  ),
                ),
                AppSpacing.h24,
                SizedBox(
                  width: 340,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _note(),
                      AppSpacing.v16,
                      _saveButton(p),
                      AppSpacing.v8,
                      Text(
                        'Students see these details only at checkout, in '
                        'Live mode.',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.info,
                        ),
                      ),
                    ],
                  ).fadeInUp(delay: AppMotion.stagger * 2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
