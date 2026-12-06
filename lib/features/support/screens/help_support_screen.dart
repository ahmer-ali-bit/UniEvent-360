import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/support_models.dart';
import '../../../data/models/user_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/support_provider.dart';
import '../../profile/widgets/account_web_kit.dart';
import '../logic/support_logic.dart';
import '../widgets/support_actions.dart';
import '../widgets/support_widgets.dart';

/// M02 — Help & Support (design: column 4, top).
///
/// * Greeting + live desk status, FAQ search, role-specific FAQs that
///   unfold in place, and "Still need help?" contact options.
/// * Live Chat shows an unread badge when support has replied.
/// * Staff (Admin / Super Admin) see "Support Inbox" instead of Live Chat.
///
/// Phone: one column like the design. Wide (web): Account-center page with
/// a gradient search hero, a FAQ panel and a 2×2 contact grid.
class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  String _query = '';
  late final SupportProvider _support = context.read<SupportProvider>();
  Stream<SupportChat?>? _chat;

  @override
  void initState() {
    super.initState();
    final id = _support.myChatId;
    if (id != null && !(_support.me?.isStaff ?? false)) {
      _chat = _support.watchChat(id);
    }
  }

  void _contact() => context.push(RouteNames.helpContact);

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthProvider, UserModel?>((a) => a.user);
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final staff = _support.me?.isStaff ?? false;
    final faqs = SupportLogic.searchFaqs(
      SupportLogic.faqsFor(user.role),
      _query,
    );
    final availability = SupportLogic.availability(DateTime.now());

    return StreamBuilder<SupportChat?>(
      stream: _chat,
      builder: (context, snap) {
        final unread = snap.data?.unreadForUser ?? 0;
        final options = SupportActions.options(
          context,
          staff: staff,
          unread: unread,
        );
        return Scaffold(
          appBar: AppAppBar(
            title: 'Help & Support',
            centerTitle: true,
            // Web page header has its own "Contact support" button.
            actions: WebFrameScope.active(context)
                ? null
                : [
                    IconButton(
                      tooltip: 'Contact support',
                      onPressed: _contact,
                      icon: const Icon(Icons.headset_mic_outlined),
                    ),
                  ],
          ),
          body: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, c) {
                if (c.maxWidth < 900 && !WebFrameScope.active(context)) {
                  return _phone(user, faqs, options, availability);
                }
                return _web(user, faqs, options, availability);
              },
            ),
          ),
        );
      },
    );
  }

  // ───────────────────────── Phone ─────────────────────────

  Widget _phone(
    UserModel user,
    List<Faq> faqs,
    List<SupportContactOption> options,
    SupportAvailability availability,
  ) {
    final p = context.palette;
    var i = 0;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        AppSpacing.xxxl,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Greeting(name: user.name, availability: availability),
                AppSpacing.v16,
                AppSearchBar(
                  hint: 'Search questions…',
                  debounce: const Duration(milliseconds: 200),
                  onChanged: (q) => setState(() => _query = q),
                ).staggered(i++),
                AppSpacing.v20,
                _Heading('Frequently Asked Questions').staggered(i++),
                AppSpacing.v12,
                AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.normal),
                  child: faqs.isEmpty
                      ? _NoFaqResult(
                          key: const ValueKey('none'),
                          query: _query,
                          onAsk: () => SupportActions.chat(context),
                        )
                      : Column(
                          key: ValueKey(faqs.length),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final f in faqs)
                              Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.sm,
                                ),
                                child: FaqTile(
                                  faq: f,
                                  onContact: _contact,
                                ).staggered(i++),
                              ),
                          ],
                        ),
                ),
                AppSpacing.v16,
                _Heading('Still need help?').staggered(i++),
                AppSpacing.v12,
                for (final o in options)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: SupportOptionTile(
                      icon: o.icon,
                      color: o.color,
                      title: o.title,
                      subtitle: o.subtitle,
                      badge: o.badge,
                      onTap: o.onTap,
                    ).staggered(i++),
                  ),
                AppSpacing.v8,
                Text(
                  'We typically reply within a few hours',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.caption.copyWith(color: p.textHint),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _web(
    UserModel user,
    List<Faq> faqs,
    List<SupportContactOption> options,
    SupportAvailability availability,
  ) {
    return AccountWebLayout(
      current: AccountPage.help,
      title: 'Help & Support',
      description:
          'Answers to common questions, and every way to reach the '
          'support team.',
      actions: [
        IntrinsicWidth(
          child: AppButton(
            label: 'Contact support',
            icon: Icons.headset_mic_outlined,
            variant: AppButtonVariant.outline,
            size: AppButtonSize.md,
            fullWidth: false,
            onPressed: _contact,
          ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _WebHero(
            name: user.name,
            availability: availability,
            onSearch: (q) => setState(() => _query = q),
          ),
          AppSpacing.v32,
          AccountSection(
            index: 0,
            title: 'Frequently asked',
            description:
                'Quick answers picked for your role. Click a question to '
                'expand it.',
            child: AnimatedSwitcher(
              duration: AppMotion.of(context, AppMotion.normal),
              child: faqs.isEmpty
                  ? _NoFaqResult(
                      key: const ValueKey('none'),
                      query: _query,
                      onAsk: () => SupportActions.chat(context),
                    )
                  : WebPanel(
                      key: ValueKey(faqs.length),
                      children: [
                        for (final f in faqs)
                          FaqTile(faq: f, flat: true, onContact: _contact),
                      ],
                    ),
            ),
          ),
          AccountSection.divider(context),
          AccountSection(
            index: 1,
            title: 'Contact support',
            description: 'We typically reply within a few hours.',
            footer: _DeskStatus(availability: availability),
            child: _ContactGrid(options: options),
          ),
        ],
      ),
    );
  }
}

/// "Hi Ahmer! 👋" + desk status pill. ✨ The wave emoji waves.
class _Greeting extends StatelessWidget {
  const _Greeting({required this.name, required this.availability});
  final String name;
  final SupportAvailability availability;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduced = AppMotion.reduced(context);
    Widget wave = const Text('👋', style: TextStyle(fontSize: 24));
    if (!reduced) {
      wave = wave
          .animate(delay: 400.ms)
          .rotate(
            begin: 0,
            end: 0.06,
            duration: 180.ms,
            alignment: Alignment.bottomRight,
          )
          .then()
          .rotate(begin: 0.06, end: -0.06, duration: 220.ms)
          .then()
          .rotate(begin: -0.06, end: 0, duration: 180.ms);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      'Hi ${SupportLogic.firstName(name)}! ',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                    ),
                  ),
                  wave,
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'How can we help you today?',
                style: AppTextStyles.body.copyWith(color: p.textSecondary),
              ),
            ],
          ),
        ),
        AppSpacing.h8,
        _StatusPill(availability: availability),
      ],
    ).fadeInUp();
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.availability, this.onDark = false});
  final SupportAvailability availability;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final color = availability.online ? AppColors.success : AppColors.warning;
    final reduced = AppMotion.reduced(context);
    Widget dot = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    if (availability.online && !reduced) {
      dot = dot
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .fade(begin: 1, end: 0.35, duration: 900.ms);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: onDark
            ? Colors.white.withValues(alpha: 0.16)
            : color.withValues(alpha: 0.12),
        borderRadius: AppRadius.brPill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          dot,
          const SizedBox(width: 6),
          Text(
            availability.online ? 'Online' : 'Away',
            style: AppTextStyles.micro.copyWith(
              color: onDark ? Colors.white : color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: AppTextStyles.title.copyWith(color: context.palette.textPrimary),
  );
}

class _NoFaqResult extends StatelessWidget {
  const _NoFaqResult({super.key, required this.query, required this.onAsk});
  final String query;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) => EmptyState(
    compact: true,
    icon: Icons.search_off_rounded,
    title: 'No answers for "$query"',
    message: 'Ask the support team — a real person will reply.',
    actionLabel: 'Ask support',
    onAction: onAsk,
  );
}

/// WEB: gradient hero with the greeting and a big search box.
/// ✨ Floating chat bubbles drift on the right.
class _WebHero extends StatelessWidget {
  const _WebHero({
    required this.name,
    required this.availability,
    required this.onSearch,
  });
  final String name;
  final SupportAvailability availability;
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    Widget bubble(IconData icon, double size, int i) {
      Widget b = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.48),
      );
      if (!reduced) {
        b = b
            .animate(onPlay: (c) => c.repeat(reverse: true))
            .moveY(
              begin: -5,
              end: 5,
              delay: (i * 300).ms,
              duration: (1800 + i * 300).ms,
              curve: Curves.easeInOut,
            );
      }
      return b;
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: AppRadius.brXl,
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final art = c.maxWidth >= 620;
          return Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _StatusPill(availability: availability, onDark: true),
                    AppSpacing.v12,
                    Text(
                      'Hi ${SupportLogic.firstName(name)}! 👋',
                      style: AppTextStyles.h1.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'How can we help you today?',
                      style: AppTextStyles.body.copyWith(
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                    AppSpacing.v20,
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: AppSearchBar(
                        hint: 'Search questions, e.g. "refund"',
                        debounce: const Duration(milliseconds: 200),
                        onChanged: onSearch,
                      ),
                    ),
                  ],
                ),
              ),
              if (art) ...[
                AppSpacing.h24,
                SizedBox(
                  width: 150,
                  height: 130,
                  child: Stack(
                    children: [
                      Positioned(
                        left: 0,
                        top: 10,
                        child: bubble(Icons.forum_rounded, 64, 0),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: bubble(Icons.support_agent_rounded, 52, 1),
                      ),
                      Positioned(
                        right: 24,
                        bottom: 0,
                        child: bubble(Icons.lightbulb_outline_rounded, 44, 2),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.06, end: 0);
  }
}

/// WEB: 2×2 (or 1-column when narrow) grid of contact cards.
class _ContactGrid extends StatelessWidget {
  const _ContactGrid({required this.options});
  final List<SupportContactOption> options;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 480 ? 2 : 1;
        final w = (c.maxWidth - AppSpacing.md * (cols - 1)) / cols;
        return Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            for (var i = 0; i < options.length; i++)
              SizedBox(
                width: w,
                child: SupportOptionTile(
                  icon: options[i].icon,
                  color: options[i].color,
                  title: options[i].title,
                  subtitle: options[i].subtitle,
                  badge: options[i].badge,
                  onTap: options[i].onTap,
                  large: true,
                ).staggered(i),
              ),
          ],
        );
      },
    );
  }
}

/// WEB footer: desk status + hours in the left column.
class _DeskStatus extends StatelessWidget {
  const _DeskStatus({required this.availability});
  final SupportAvailability availability;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StatusPill(availability: availability),
        AppSpacing.v8,
        Text(
          'Mon – Sat · 9 AM – 5 PM (PKT)',
          style: AppTextStyles.caption.copyWith(
            color: p.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          availability.subtitle,
          style: AppTextStyles.caption.copyWith(color: p.textHint),
        ),
      ],
    );
  }
}
