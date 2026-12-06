import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_config.dart';
import '../../core/constants/enums.dart';
import '../../core/router/role_tabs.dart';
import '../../core/router/route_names.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/extensions.dart';
import '../../core/widgets/widgets.dart';
import '../../providers/auth_provider.dart';
import 'brand_mark.dart';
import 'web_frame.dart';

/// Standard web page body: padded scroll column that ends with the site
/// footer (website layout only). [WebFrame] already centres the page.
class WebPage extends StatelessWidget {
  const WebPage({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.xxxl,
        AppSpacing.xxl,
        0,
      ),
      children: [...children, AppSpacing.v40, const WebFooter()],
    );
  }
}

/// Big web page heading: two-tone title + subtitle, actions on the right.
class WebPageHeader extends StatelessWidget {
  const WebPageHeader({
    super.key,
    required this.main,
    required this.soft,
    required this.subtitle,
    this.actions = const [],
  });

  final String main;
  final String soft;
  final String subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TwoToneTitle(main: main, soft: soft, size: 36),
              AppSpacing.v8,
              Text(
                subtitle,
                style: AppTextStyles.body.copyWith(color: p.textSecondary),
              ),
            ],
          ),
        ),
        for (final a in actions) ...[AppSpacing.h8, a],
      ],
    ).fadeInUp();
  }
}

/// Website footer (students + volunteers): brand, links, copyright.
class WebFooter extends StatelessWidget {
  const WebFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final role = context.select<AuthProvider, UserRole?>((a) => a.user?.role);
    if (role == null || !WebFrame.isSite(role)) return const SizedBox.shrink();
    final p = context.palette;
    final tabs = RoleTabs.of(role);
    final head = AppTextStyles.label.copyWith(
      color: p.textPrimary,
      letterSpacing: 1.2,
    );
    Widget column(String title, List<(String, VoidCallback)> links) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: head),
        AppSpacing.v12,
        for (final (label, onTap) in links) _FooterLink(label, onTap),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(
          top: AppSpacing.huge,
          bottom: AppSpacing.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 64,
              runSpacing: AppSpacing.xxl,
              children: [
                SizedBox(
                  width: 320,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const BrandMark(size: 36, showName: true),
                      AppSpacing.v12,
                      Text(
                        'Discover, book and attend campus events at '
                        'The Islamia University of Bahawalpur — with '
                        'secure QR tickets.',
                        style: AppTextStyles.body.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                column('NAVIGATE', [
                  for (final t in tabs)
                    if (!t.path.endsWith('/profile'))
                      (t.label, () => context.go(t.path)),
                ]),
                column('ACCOUNT', [
                  (
                    'Notifications',
                    () => context.push(RouteNames.notifications),
                  ),
                  ('Settings', () => context.push(RouteNames.settings)),
                  ('Help & Support', () => context.push(RouteNames.help)),
                ]),
              ],
            ),
            AppSpacing.v32,
            Divider(color: p.border),
            AppSpacing.v16,
            Row(
              children: [
                Expanded(
                  child: Text(
                    '© ${DateTime.now().year} ${AppConfig.appName} · '
                    'Developed by Ahmer Abid',
                    style: AppTextStyles.caption.copyWith(color: p.textHint),
                  ),
                ),
                Icon(
                  Icons.verified_user_outlined,
                  size: 16,
                  color: AppColors.success.withValues(alpha: 0.8),
                ),
                AppSpacing.h8,
                Text(
                  'Secure QR ticketing',
                  style: AppTextStyles.caption.copyWith(color: p.textHint),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FooterLink extends StatefulWidget {
  const _FooterLink(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  State<_FooterLink> createState() => _FooterLinkState();
}

class _FooterLinkState extends State<_FooterLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 150),
            style: AppTextStyles.body.copyWith(
              color: _hover ? AppColors.primary : p.textSecondary,
            ),
            child: Text(widget.label),
          ),
        ),
      ),
    );
  }
}
