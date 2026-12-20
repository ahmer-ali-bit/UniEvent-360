import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/widgets.dart';
import '../../../providers/auth_provider.dart';
import '../logic/auth_error_text.dart';
import '../logic/email_action_link.dart';

/// "Link not working?" — the user pastes the link from the email and the
/// app finishes the step itself (verify the email, or set a new password).
///
/// Pops `true` when done; `false` when a verify link belonged to another
/// account.
class EmailLinkSheet extends StatefulWidget {
  const EmailLinkSheet({super.key, required this.mode});

  final EmailActionMode mode;

  static Future<bool?> show(BuildContext context, EmailActionMode mode) {
    return AppBottomSheet.show<bool>(
      context,
      title: mode == EmailActionMode.verifyEmail
          ? 'Verify with the link'
          : 'Reset with the link',
      child: EmailLinkSheet(mode: mode),
    );
  }

  @override
  State<EmailLinkSheet> createState() => _EmailLinkSheetState();
}

class _EmailLinkSheetState extends State<EmailLinkSheet> {
  final _form = GlobalKey<FormState>();
  final _link = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  bool get _reset => widget.mode == EmailActionMode.resetPassword;

  @override
  void dispose() {
    _link.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      context.showToast('Copy the link first', type: ToastType.info);
      return;
    }
    _link.text = text;
    _form.currentState?.validate();
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    final auth = context.read<AuthProvider>();
    try {
      final bool done;
      if (_reset) {
        await auth.resetPasswordWithLink(_link.text, _password.text);
        done = true;
      } else {
        done = await auth.verifyEmailWithLink(_link.text);
      }
      if (mounted) Navigator.of(context).pop(done);
    } catch (e, st) {
      if (mounted) {
        context.showToast(authErrorText(e, st), type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'In the email, long-press the button or link → Copy link. '
            'Then paste it here.',
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v16,
          AppTextField(
            controller: _link,
            label: 'Link from the email',
            hint: 'https://…',
            prefixIcon: Icons.link_rounded,
            keyboardType: TextInputType.url,
            maxLines: 3,
            minLines: 1,
            isRequired: true,
            validator: (v) => EmailActionLink.validate(v, widget.mode),
            suffix: IconButton(
              tooltip: 'Paste',
              icon: const Icon(
                Icons.content_paste_rounded,
                color: AppColors.primary,
              ),
              onPressed: _busy ? null : _paste,
            ),
          ),
          if (_reset) ...[
            AppSpacing.v12,
            AppPasswordField(
              controller: _password,
              label: 'New password',
              hint: 'Create a strong password',
              showChecklist: true,
              validator: Validators.password,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
            ),
            AppSpacing.v12,
            AppPasswordField(
              controller: _confirm,
              label: 'Confirm password',
              hint: 'Type it again',
              validator: Validators.confirmPassword(() => _password.text),
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
          ],
          AppSpacing.v24,
          AppButton(
            label: _reset ? 'Save New Password' : 'Verify My Email',
            icon: _reset ? Icons.lock_reset_rounded : Icons.verified_rounded,
            isLoading: _busy,
            fullWidth: true,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
