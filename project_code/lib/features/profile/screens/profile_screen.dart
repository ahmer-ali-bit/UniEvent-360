import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/constants/interest_tags.dart';
import '../../../core/router/role_tabs.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/profile_provider.dart';
import '../logic/account_logic.dart';
import '../logic/profile_logic.dart';
import '../widgets/account_web_kit.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/profile_info_card.dart';
import '../widgets/profile_menu.dart';
import '../widgets/profile_stats_row.dart';

/// M02 — Profile tab (every role) / pushed page (Super Admin).
///
/// * **Phone & tablet**: "My Profile." headline + settings button →
///   identity card (spinning-ring avatar, name, role pill, locked facts)
///   → stats → menu sections → Logout.
/// * **Wide (content ≥ 900 px, web)**: "Account center" — sticky sub-menu
///   on the left; on the right a cover card (animated aurora banner),
///   KPI tiles and dashboard cards (personal info, security, preferences,
///   interests). No mobile-style menu list on web.
///
/// ✨ Motion: cards rise in one after another, avatar pops + ring spins,
/// stats count up, menu rows stagger in; on web the
/// banner light drifts, tiles lift on hover, the sub-menu highlight slides.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.isTab = true});

  /// Tab inside a shell (no back button) vs pushed page (Super Admin).
  final bool isTab;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Future<void> _logout() async {
    final ok = await AppDialog.confirm(
      context,
      title: 'Log out?',
      message: 'You can sign back in any time with your email.',
      confirmLabel: 'Log out',
      icon: Icons.logout_rounded,
      color: AppColors.error,
    );
    if (!ok || !mounted) return;
    await context.read<AuthProvider>().signOut();
  }

  /// Menu sections for this role (same list on phone and web).
  List<(String, List<ProfileMenuItem>)> _sections(UserModel user) {
    final studentStuff = ProfileLogic.showsStudentStuff(user.role);
    final system = RoleTabs.systemLinksOf(user.role);
    void go(String path) => context.push(path);

    return [
      (
        'Account',
        [
          ProfileMenuItem(
            icon: Icons.edit_rounded,
            title: 'Edit Profile',
            subtitle: 'Name, phone number and photo',
            onTap: () => go(RouteNames.editProfile),
          ),
          if (studentStuff)
            ProfileMenuItem(
              icon: Icons.interests_rounded,
              title: 'Interest Tags',
              subtitle: user.interestTags.isEmpty
                  ? 'Pick topics to personalize your feed'
                  : '${user.interestTags.length} selected',
              onTap: () => go(RouteNames.interests),
            ),
          ProfileMenuItem(
            icon: Icons.lock_rounded,
            title: 'Change Password',
            subtitle: 'Keep your account secure',
            onTap: () => go(RouteNames.changePassword),
          ),
          ProfileMenuItem(
            icon: Icons.settings_rounded,
            title: 'Settings',
            subtitle: 'Notifications, appearance, privacy',
            onTap: () => go(RouteNames.settings),
          ),
        ],
      ),
      if (studentStuff)
        (
          'Activity',
          [
            ProfileMenuItem(
              icon: Icons.workspace_premium_rounded,
              title: 'My Certificates',
              subtitle: 'Certificates of events you attended',
              onTap: () => go(RouteNames.certificates),
            ),
          ],
        ),
      if (system.isNotEmpty)
        (
          'System',
          [
            for (final link in system)
              ProfileMenuItem(
                icon: link.activeIcon,
                title: link.label,
                subtitle: link.description,
                onTap: () => go(link.path),
              ),
          ],
        ),
      (
        'Support',
        [
          ProfileMenuItem(
            icon: Icons.support_agent_rounded,
            title: 'Help & Support',
            subtitle: 'FAQ, live chat and contact',
            onTap: () => go(RouteNames.help),
          ),
        ],
      ),
    ];
  }

  List<ProfileStat> _stats(UserModel user) => studentStats(
    attended: user.eventsAttended,
    certificates: user.certificatesCount,
    upcoming: context.select<ProfileProvider, int>((p) => p.upcomingEvents),
  );

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthProvider, UserModel?>((a) => a.user);
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final sections = _sections(user);
    final stats = ProfileLogic.showsStudentStuff(user.role)
        ? _stats(user)
        : null;

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, c) =>
            c.maxWidth >= 900 || WebFrameScope.active(context)
            ? _WebOverview(user: user, stats: stats)
            : _PhoneLayout(
                user: user,
                sections: sections,
                stats: stats,
                onLogout: _logout,
                showBack: !widget.isTab,
              ),
      ),
    );
  }
}

// ───────────────────────────── Phone / tablet ─────────────────────────────

class _PhoneLayout extends StatelessWidget {
  const _PhoneLayout({
    required this.user,
    required this.sections,
    required this.stats,
    required this.onLogout,
    required this.showBack,
  });

  final UserModel user;
  final List<(String, List<ProfileMenuItem>)> sections;
  final List<ProfileStat>? stats;
  final VoidCallback onLogout;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    var index = 0;
    final menus = <Widget>[];
    for (final (title, items) in sections) {
      menus
        ..add(AppSpacing.v24)
        ..add(
          ProfileMenuSection(title: title, items: items, startIndex: index),
        );
      index += items.length;
    }
    final children = <Widget>[
      Row(
        children: [
          if (showBack) ...[
            CleanIconButton(
              icon: Icons.arrow_back_ios_new_rounded,
              tooltip: 'Back',
              onPressed: () => context.canPop()
                  ? context.pop()
                  : context.go(RouteNames.homeFor(user.role)),
            ),
            AppSpacing.h12,
          ],
          const Expanded(
            child: TwoToneTitle(main: 'My', soft: 'Profile.'),
          ),
          CleanIconButton(
            icon: Icons.settings_outlined,
            tooltip: 'Settings',
            onPressed: () => context.push(RouteNames.settings),
          ),
        ],
      ).fadeInUp(),
      AppSpacing.v20,
      _IdentityCard(user: user).staggered(1),
      if (stats != null) ...[
        AppSpacing.v16,
        ProfileStatsRow(stats: stats!).staggered(2),
      ],
      ...menus,
      AppSpacing.v24,
      ProfileMenuSection(
        startIndex: index,
        items: [
          ProfileMenuItem(
            icon: Icons.logout_rounded,
            title: 'Logout',
            danger: true,
            showChevron: false,
            onTap: onLogout,
          ),
        ],
      ),
      AppSpacing.v32,
    ];

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.md,
              AppSpacing.page,
              AppSpacing.huge + AppSpacing.huge,
            ),
            children: children,
          ),
        ),
      ),
    );
  }
}

/// White card: spinning-ring avatar, name, email, role pill and the
/// locked facts (roll number / department) in a grey box.
class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: accountCardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ProfileAvatar(
                name: user.name,
                imageUrl: user.photoUrl,
                size: 68,
                onTap: () => context.push(RouteNames.editProfile),
              ).animate().scale(
                begin: const Offset(0.6, 0.6),
                end: const Offset(1, 1),
                duration: 700.ms,
                curve: Curves.elasticOut,
              ),
              AppSpacing.h16,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      user.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.h3.copyWith(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                    AppSpacing.v8,
                    RoleChip(role: user.role),
                  ],
                ),
              ),
            ],
          ),
          AppSpacing.v16,
          ProfileInfoCard(user: user),
        ],
      ),
    );
  }
}

/// Soft pill with the role icon + label ("🎓 Student").
class RoleChip extends StatelessWidget {
  const RoleChip({super.key, required this.role});
  final UserRole role;

  static IconData iconOf(UserRole r) => switch (r) {
    UserRole.student => Icons.school_rounded,
    UserRole.volunteer => Icons.volunteer_activism_rounded,
    UserRole.organizer => Icons.campaign_rounded,
    UserRole.admin => Icons.admin_panel_settings_rounded,
    UserRole.superAdmin => Icons.shield_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final color = RoleTabs.colorOf(role);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: context.isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(40),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconOf(role), size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            role.label,
            style: AppTextStyles.label.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────── Web ─────────────────────────────

/// Web "Account overview": cover card → KPI tiles → dashboard cards.
class _WebOverview extends StatelessWidget {
  const _WebOverview({required this.user, required this.stats});

  final UserModel user;

  /// Student / volunteer numbers (null for staff).
  final List<ProfileStat>? stats;

  @override
  Widget build(BuildContext context) {
    final mode = context.watch<ThemeProvider?>()?.mode ?? ThemeMode.system;
    final prefs = user.notificationPrefs;
    final on = [
      prefs.eventReminders,
      prefs.bookingUpdates,
      prefs.promotional,
      prefs.leaveNow,
    ].where((v) => v).length;
    final s = stats;

    final tiles = s != null
        ? [
            for (final st in s)
              WebStatTile(icon: st.icon, value: st.value, label: st.label),
            WebStatTile(
              icon: Icons.interests_rounded,
              value: user.interestTags.length,
              label: 'Interests',
            ),
          ]
        : [
            const WebStatTile(
              icon: Icons.verified_user_rounded,
              text: 'Active',
              label: 'Account status',
            ),
            WebStatTile(
              icon: Icons.notifications_active_rounded,
              text: '$on of 4',
              label: 'Alerts on',
            ),
            WebStatTile(
              icon: user.showProfile
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded,
              text: user.showProfile ? 'Public' : 'Hidden',
              label: 'Profile visibility',
            ),
            WebStatTile(
              icon: Icons.palette_rounded,
              text: _modeLabel(mode),
              label: 'Appearance',
            ),
          ];

    final personal = _PersonalCard(user: user);
    final security = _SecurityCard(user: user);
    final preferences = _PreferencesCard(user: user, mode: mode);
    final interests = ProfileLogic.showsStudentStuff(user.role)
        ? _InterestsCard(user: user)
        : null;

    return AccountWebLayout(
      current: AccountPage.overview,
      title: 'Account overview',
      description: 'Manage your account, preferences and security',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CoverCard(user: user).staggered(0),
          AppSpacing.v20,
          WebGrid(minItemWidth: 180, children: tiles).staggered(1),
          AppSpacing.v20,
          LayoutBuilder(
            builder: (context, c) {
              if (c.maxWidth < 820) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    personal.staggered(2),
                    AppSpacing.v20,
                    security.staggered(3),
                    AppSpacing.v20,
                    preferences.staggered(4),
                    if (interests != null) ...[
                      AppSpacing.v20,
                      interests.staggered(5),
                    ],
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        personal.staggered(2),
                        if (interests != null) ...[
                          AppSpacing.v20,
                          interests.staggered(4),
                        ],
                      ],
                    ),
                  ),
                  AppSpacing.h24,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        security.staggered(3),
                        AppSpacing.v20,
                        preferences.staggered(5),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

String _modeLabel(ThemeMode m) => switch (m) {
  ThemeMode.system => 'System',
  ThemeMode.light => 'Light',
  ThemeMode.dark => 'Dark',
};

/// Cover banner + avatar + name + role + quick actions.
class _CoverCard extends StatelessWidget {
  const _CoverCard({required this.user});
  final UserModel user;

  static const double _banner = 124;
  static const double _avatar = 96; // ring adds 12 → 108

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final buttons = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        AppButton(
          label: 'Edit profile',
          icon: Icons.edit_rounded,
          size: AppButtonSize.sm,
          fullWidth: false,
          onPressed: () => context.push(RouteNames.editProfile),
        ),
        AppButton.outline(
          label: 'Preferences',
          icon: Icons.tune_rounded,
          size: AppButtonSize.sm,
          fullWidth: false,
          onPressed: () => context.push(RouteNames.settings),
        ),
      ],
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              user.name,
              style: AppTextStyles.h2.copyWith(color: p.textPrimary),
            ),
            RoleChip(role: user.role),
          ],
        ),
        const SizedBox(height: AppSpacing.xs + 2),
        Wrap(
          spacing: AppSpacing.lg,
          runSpacing: AppSpacing.xs,
          children: [
            _Meta(icon: Icons.mail_outline_rounded, text: user.email),
            _Meta(
              icon: Icons.calendar_today_outlined,
              text: ProfileLogic.memberSince(user.createdAt),
            ),
            if (user.departmentCode != null)
              _Meta(
                icon: Icons.account_balance_outlined,
                text: user.departmentCode!,
              ),
          ],
        ),
      ],
    );
    return Container(
      decoration: accountCardDecoration(context),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: _banner, child: _AuroraBanner()),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xxl + _avatar + 12 + AppSpacing.xl,
                  AppSpacing.md + 2,
                  AppSpacing.xxl,
                  AppSpacing.xl,
                ),
                child: LayoutBuilder(
                  builder: (context, c) => c.maxWidth >= 520
                      ? Row(
                          children: [
                            Expanded(child: info),
                            AppSpacing.h16,
                            buttons,
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [info, AppSpacing.v12, buttons],
                        ),
                ),
              ),
            ],
          ),
          Positioned(
            left: AppSpacing.xxl,
            top: _banner - (_avatar + 12) / 2,
            child: ProfileAvatar(
              name: user.name,
              imageUrl: user.photoUrl,
              size: _avatar,
              onTap: () => context.push(RouteNames.editProfile),
            ),
          ),
        ],
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: p.textHint),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ),
      ],
    );
  }
}

/// ✨ Navy → Indigo banner with soft lights slowly drifting + a dot grid.
/// Stops when "reduce motion" is on.
class _AuroraBanner extends StatefulWidget {
  const _AuroraBanner();

  @override
  State<_AuroraBanner> createState() => _AuroraBannerState();
}

class _AuroraBannerState extends State<_AuroraBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _AuroraPainter(_c),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.anim) : super(repaint: anim);
  final Animation<double> anim;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.clipRect(rect); // the soft lights must not spill outside
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF1E1B4B), Color(0xFF312E81), Color(0xFF4F46E5)],
        ).createShader(rect),
    );
    final t = anim.value * 2 * math.pi;
    void blob(double x, double y, double r, Color color) {
      final c = Offset(x * size.width, y * size.height);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    blob(
      0.18 + 0.08 * math.sin(t),
      0.3 + 0.25 * math.cos(t),
      150,
      const Color(0x55818CF8),
    );
    blob(
      0.62 + 0.1 * math.cos(t),
      0.8 + 0.2 * math.sin(t),
      180,
      const Color(0x44A5B4FC),
    );
    blob(
      0.9 + 0.06 * math.sin(t + 1.5),
      0.2 + 0.2 * math.cos(t + 1.5),
      130,
      const Color(0x40FFFFFF),
    );

    final dot = Paint()..color = Colors.white.withValues(alpha: 0.1);
    for (double x = 12; x < size.width; x += 22) {
      for (double y = 12; y < size.height; y += 22) {
        canvas.drawCircle(Offset(x, y), 1.1, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_AuroraPainter old) => old.anim != anim;
}

class _PersonalCard extends StatelessWidget {
  const _PersonalCard({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final student = user.isIubStudent;
    return WebCard(
      title: 'Personal information',
      icon: Icons.badge_outlined,
      action: AppButton.text(
        label: 'Edit',
        icon: Icons.edit_outlined,
        size: AppButtonSize.sm,
        onPressed: () => context.push(RouteNames.editProfile),
      ),
      child: Column(
        children: [
          WebInfoRow(label: 'Full name', value: user.name),
          WebInfoRow(label: 'Email', value: user.email, locked: student),
          WebInfoRow(label: 'Phone', value: user.phone),
          if (student) ...[
            WebInfoRow(
              label: 'Roll number',
              value: user.rollNumber,
              locked: true,
            ),
            WebInfoRow(
              label: 'Batch',
              value: user.batch,
              locked: true,
              placeholder: 'Not detected',
            ),
            WebInfoRow(
              label: 'Department',
              value: user.departmentName,
              locked: true,
              placeholder: 'Not detected',
            ),
            if (user.facultyName != null)
              WebInfoRow(
                label: 'Faculty',
                value: user.facultyName,
                locked: true,
              ),
          ],
          WebInfoRow(label: 'Account type', value: user.role.label),
          WebInfoRow(
            label: 'Membership',
            value: ProfileLogic.memberSince(user.createdAt),
          ),
        ],
      ),
    );
  }
}

class _SecurityCard extends StatelessWidget {
  const _SecurityCard({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final line = Divider(height: 1, color: p.border.withValues(alpha: 0.5));
    return WebCard(
      title: 'Security',
      icon: Icons.shield_outlined,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WebRow(
            icon: Icons.password_rounded,
            title: 'Password',
            subtitle: 'Use a strong one and never share it',
            trailing: AppButton.outline(
              label: 'Change',
              size: AppButtonSize.sm,
              fullWidth: false,
              onPressed: () => context.push(RouteNames.changePassword),
            ),
          ),
          line,
          WebRow(
            icon: Icons.computer_rounded,
            title: 'This browser',
            subtitle: 'You are signed in here',
            trailing: AppButton.outline(
              label: 'Log out',
              size: AppButtonSize.sm,
              fullWidth: false,
              color: AppColors.error,
              onPressed: () => AccountWebLayout.confirmLogout(context),
            ),
          ),
          line,
          if (AccountLogic.canDeleteAccount(user.role))
            WebRow(
              icon: Icons.delete_outline_rounded,
              title: 'Delete account',
              subtitle: 'Permanently remove your account and data',
              danger: true,
              onTap: () => context.push(RouteNames.deleteAccount),
            )
          else
            const WebRow(
              icon: Icons.shield_rounded,
              iconColor: AppColors.roleSuperAdmin,
              title: 'Protected account',
              subtitle: 'The Super Admin account cannot be deleted.',
            ),
        ],
      ),
    );
  }
}

class _PreferencesCard extends StatelessWidget {
  const _PreferencesCard({required this.user, required this.mode});
  final UserModel user;
  final ThemeMode mode;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final prefs = user.notificationPrefs;
    final on = [
      if (prefs.eventReminders) 'Event reminders',
      if (prefs.bookingUpdates) 'Booking updates',
      if (prefs.promotional) 'Promotional',
      if (prefs.leaveNow) 'Leave-now alerts',
    ];
    Widget chip(String text, Color fg, Color bg) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(40),
      ),
      child: Text(
        text,
        style: AppTextStyles.micro.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    return WebCard(
      title: 'Preferences',
      icon: Icons.tune_rounded,
      action: AppButton.text(
        label: 'Manage',
        trailingIcon: Icons.arrow_forward_rounded,
        size: AppButtonSize.sm,
        onPressed: () => context.push(RouteNames.settings),
      ),
      child: Column(
        children: [
          _PrefLine(
            label: 'Notifications',
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: on.isEmpty
                  ? [chip('All off', AppColors.warning, p.warningSoft)]
                  : [
                      for (final t in on)
                        chip(t, AppColors.primary, p.primarySoft),
                    ],
            ),
          ),
          _PrefLine(label: 'Appearance', text: _modeLabel(mode)),
          _PrefLine(
            label: 'Profile',
            text: user.showProfile
                ? 'Visible to organizers and attendees'
                : 'Hidden from others',
          ),
        ],
      ),
    );
  }
}

class _PrefLine extends StatelessWidget {
  const _PrefLine({required this.label, this.text, this.child});
  final String label;
  final String? text;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md - 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 128,
            child: Text(
              label,
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          ),
          AppSpacing.h12,
          Expanded(
            child:
                child ??
                Text(
                  text ?? '',
                  style: AppTextStyles.body.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
          ),
        ],
      ),
    );
  }
}

class _InterestsCard extends StatelessWidget {
  const _InterestsCard({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tags = [for (final id in user.interestTags) ?InterestTags.byId(id)];
    return WebCard(
      title: 'Interests',
      icon: Icons.interests_outlined,
      action: AppButton.text(
        label: tags.isEmpty ? 'Pick' : 'Edit',
        icon: Icons.edit_outlined,
        size: AppButtonSize.sm,
        onPressed: () => context.push(RouteNames.interests),
      ),
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: tags.isEmpty
          ? Text(
              'No interests yet — pick a few so your feed shows events '
              'you will love.',
              style: AppTextStyles.body.copyWith(color: p.textSecondary),
            )
          : Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final t in tags)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius: BorderRadius.circular(40),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(t.icon, size: 15, color: AppColors.primary),
                        const SizedBox(width: 6),
                        Text(
                          t.label,
                          style: AppTextStyles.label.copyWith(
                            color: p.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
