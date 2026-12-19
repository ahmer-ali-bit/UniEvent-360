import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/enums.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../auth/logic/auth_error_text.dart';
import '../logic/account_logic.dart';
import '../widgets/account_web_kit.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/profile_menu.dart';
import '../widgets/settings_widgets.dart';
import 'profile_screen.dart' show RoleChip;

/// M02 — Settings.
///
/// * Notifications: 4 switches saved to `users/{uid}.notificationPrefs`
///   (M03 reads them before sending). Quick taps are grouped into ONE
///   write (600 ms debounce) → fewer Firestore writes on the free plan.
/// * Appearance: System / Light / Dark (saved on the device).
/// * Privacy: profile visibility (non-students) + Data & Privacy sheet.
/// * Account: Change password, Delete account (not for Super Admin).
/// * Footer: real app version (package_info_plus).
///
/// Phone: one column of cards. Wide (≥ 900, web): Account-center layout
/// with two-column setting rows (see [_web]).
/// ✨ Header card fades in, rows stagger, icons flip on toggle, theme pill
/// slides, "all off" warning grows in.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final ProfileProvider _profile;
  late final Future<String> _version;

  /// Local (optimistic) values shown until Firestore confirms them.
  NotificationPrefs? _prefs;
  bool? _showProfile;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _profile = context.read<ProfileProvider>();
    _version = AccountLogic.loadVersionLabel();
  }

  @override
  void dispose() {
    // Leaving within 600 ms of a tap → still save it.
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel();
      final pending = _prefs;
      if (pending != null) {
        unawaited(_profile.saveNotificationPrefs(pending).catchError((_) {}));
      }
    }
    super.dispose();
  }

  void _setPrefs(NotificationPrefs next) {
    setState(() => _prefs = next);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _savePrefs);
  }

  Future<void> _savePrefs() async {
    final next = _prefs;
    if (next == null) return;
    try {
      await _profile.saveNotificationPrefs(next);
      if (!mounted) return;
      if (_prefs == next && !(_debounce?.isActive ?? false)) {
        setState(() => _prefs = null); // live profile now has it
      }
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _prefs = null); // back to the saved values
      context.showToast(authErrorText(e, st), type: ToastType.error);
    }
  }

  Future<void> _setShowProfile(bool value) async {
    setState(() => _showProfile = value);
    try {
      await _profile.setShowProfile(value);
      if (!mounted) return;
      setState(() => _showProfile = null);
      context.showToast(
        value
            ? 'Others can now see your profile'
            : 'Your profile is now hidden from others',
        type: ToastType.success,
      );
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _showProfile = null);
      context.showToast(authErrorText(e, st), type: ToastType.error);
    }
  }

  void _openDataPrivacy(UserModel user) {
    final wide = context.screenWidth >= 900;
    if (wide) {
      showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          insetPadding: const EdgeInsets.all(AppSpacing.xxl),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: _DataPrivacyView(user: user),
            ),
          ),
        ),
      );
    } else {
      AppBottomSheet.show<void>(
        context,
        title: 'Data & Privacy',
        child: _DataPrivacyView(user: user, showTitle: false),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthProvider, UserModel?>((a) => a.user);
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final mode = context.select<ThemeProvider, ThemeMode>((t) => t.mode);
    final prefs = _prefs ?? user.notificationPrefs;
    final showProfile = _showProfile ?? user.showProfile;
    final canDelete = AccountLogic.canDeleteAccount(user.role);

    final header = _AccountHeader(user: user);

    final notifications = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsCard(
          title: 'Notifications',
          children: [
            SettingsSwitchTile(
              icon: Icons.notifications_active_rounded,
              offIcon: Icons.notifications_off_rounded,
              title: 'Event Reminders',
              subtitle: '1 day and 1 hour before your events',
              value: prefs.eventReminders,
              onChanged: (v) => _setPrefs(prefs.copyWith(eventReminders: v)),
            ),
            SettingsSwitchTile(
              icon: Icons.confirmation_number_rounded,
              offIcon: Icons.confirmation_number_outlined,
              title: 'Booking Updates',
              subtitle: 'Confirmations, refunds and event changes',
              value: prefs.bookingUpdates,
              onChanged: (v) => _setPrefs(prefs.copyWith(bookingUpdates: v)),
            ),
            SettingsSwitchTile(
              icon: Icons.campaign_rounded,
              offIcon: Icons.campaign_outlined,
              title: 'Promotional',
              subtitle: 'New events picked for your interests',
              value: prefs.promotional,
              onChanged: (v) => _setPrefs(prefs.copyWith(promotional: v)),
            ),
            SettingsSwitchTile(
              icon: Icons.directions_walk_rounded,
              offIcon: Icons.timer_off_outlined,
              title: 'Leave Now Alerts',
              subtitle: 'A nudge when it is time to walk to the venue',
              value: prefs.leaveNow,
              onChanged: (v) => _setPrefs(prefs.copyWith(leaveNow: v)),
            ),
          ],
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.emphasized,
          child: _allOff(prefs)
              ? const Padding(
                  padding: EdgeInsets.only(top: AppSpacing.md),
                  child: InfoBanner(
                    type: BannerType.warning,
                    message:
                        'All notifications are off — you may miss event '
                        'reminders and booking updates.',
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );

    final appearance = SettingsCard(
      title: 'Appearance',
      startIndex: 4,
      children: [
        ThemeModeSelector(
          mode: mode,
          onChanged: (m) => context.read<ThemeProvider>().setMode(m),
        ),
      ],
    );

    final privacy = SettingsCard(
      title: 'Privacy',
      startIndex: 5,
      children: [
        if (user.role != UserRole.student)
          SettingsSwitchTile(
            icon: Icons.visibility_rounded,
            offIcon: Icons.visibility_off_rounded,
            title: 'Show Profile to Others',
            subtitle: showProfile
                ? 'Organizers and attendees can see your name and photo'
                : 'Only you and admins can see your profile',
            value: showProfile,
            onChanged: _setShowProfile,
          ),
        ProfileMenuTile(
          item: ProfileMenuItem(
            icon: Icons.verified_user_rounded,
            title: 'Data & Privacy',
            subtitle: 'What we store and who can see it',
            onTap: () => _openDataPrivacy(user),
          ),
        ),
      ],
    );

    final account = SettingsCard(
      title: 'Account',
      startIndex: user.role == UserRole.student ? 6 : 7,
      children: [
        ProfileMenuTile(
          item: ProfileMenuItem(
            icon: Icons.lock_rounded,
            title: 'Change Password',
            subtitle: 'Keep your account secure',
            onTap: () => context.push(RouteNames.changePassword),
          ),
        ),
        if (canDelete)
          ProfileMenuTile(
            item: ProfileMenuItem(
              icon: Icons.delete_forever_rounded,
              danger: true,
              title: 'Delete Account',
              subtitle: 'Remove your account and all data',
              onTap: () => context.push(RouteNames.deleteAccount),
            ),
          )
        else
          const _ProtectedRow(),
      ],
    );

    final footer = _VersionFooter(version: _version);

    return Scaffold(
      appBar: const AppAppBar(title: 'Settings'),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, c) {
            // Inside the web frame → always the web layout.
            if (c.maxWidth < 900 && !WebFrameScope.active(context)) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.lg,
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
                          header,
                          AppSpacing.v24,
                          notifications,
                          AppSpacing.v24,
                          appearance,
                          AppSpacing.v24,
                          privacy,
                          AppSpacing.v24,
                          account,
                          AppSpacing.v24,
                          footer,
                        ],
                      ),
                    ),
                  ),
                ],
              );
            }
            return _web(
              user: user,
              prefs: prefs,
              mode: mode,
              showProfile: showProfile,
              canDelete: canDelete,
              footer: footer,
            );
          },
        ),
      ),
    );
  }

  /// ✨ WEB: "Account center" — sub-menu on the left, settings as
  /// two-column rows (title + help text | controls), theme previews,
  /// a live "Saving… / All changes saved" status and a red danger zone.
  Widget _web({
    required UserModel user,
    required NotificationPrefs prefs,
    required ThemeMode mode,
    required bool showProfile,
    required bool canDelete,
    required Widget footer,
  }) {
    Widget toggle(
      IconData icon,
      String title,
      String subtitle,
      bool value,
      ValueChanged<bool> onChanged,
    ) => WebRow(
      icon: icon,
      iconColor: value ? AppColors.primary : null,
      title: title,
      subtitle: subtitle,
      onTap: () => onChanged(!value),
      trailing: Switch(value: value, onChanged: onChanged),
    );

    return AccountWebLayout(
      current: AccountPage.settings,
      title: 'Preferences',
      description: 'Notifications, appearance and privacy for your account.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AccountSection(
            index: 0,
            title: 'Notifications',
            description:
                'Choose what UniEvent 360 tells you about. Changes save '
                'automatically.',
            footer: _SaveStatus(saving: _prefs != null),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WebPanel(
                  children: [
                    toggle(
                      Icons.notifications_active_outlined,
                      'Event Reminders',
                      '1 day and 1 hour before your events',
                      prefs.eventReminders,
                      (v) => _setPrefs(prefs.copyWith(eventReminders: v)),
                    ),
                    toggle(
                      Icons.confirmation_number_outlined,
                      'Booking Updates',
                      'Confirmations, refunds and event changes',
                      prefs.bookingUpdates,
                      (v) => _setPrefs(prefs.copyWith(bookingUpdates: v)),
                    ),
                    toggle(
                      Icons.campaign_outlined,
                      'Promotional',
                      'New events picked for your interests',
                      prefs.promotional,
                      (v) => _setPrefs(prefs.copyWith(promotional: v)),
                    ),
                    toggle(
                      Icons.directions_walk_rounded,
                      'Leave Now Alerts',
                      'A nudge when it is time to walk to the venue',
                      prefs.leaveNow,
                      (v) => _setPrefs(prefs.copyWith(leaveNow: v)),
                    ),
                  ],
                ),
                AnimatedSize(
                  duration: AppMotion.of(context, AppMotion.normal),
                  curve: AppMotion.emphasized,
                  child: _allOff(prefs)
                      ? const Padding(
                          padding: EdgeInsets.only(top: AppSpacing.md),
                          child: InfoBanner(
                            type: BannerType.warning,
                            message:
                                'All notifications are off — you may miss '
                                'event reminders and booking updates.',
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
          AccountSection.divider(context),
          AccountSection(
            index: 1,
            title: 'Appearance',
            description:
                'How UniEvent 360 looks on this device. System follows '
                'your computer setting.',
            child: ThemePreviewPicker(
              mode: mode,
              onChanged: (m) => context.read<ThemeProvider>().setMode(m),
            ),
          ),
          AccountSection.divider(context),
          AccountSection(
            index: 2,
            title: 'Privacy',
            description: 'Who can see you, and what we store about you.',
            child: WebPanel(
              children: [
                if (user.role != UserRole.student)
                  toggle(
                    Icons.visibility_outlined,
                    'Show Profile to Others',
                    showProfile
                        ? 'Organizers and attendees can see your name and photo'
                        : 'Only you and admins can see your profile',
                    showProfile,
                    _setShowProfile,
                  ),
                WebRow(
                  icon: Icons.verified_user_outlined,
                  title: 'Data & Privacy',
                  subtitle: 'What we store and who can see it',
                  onTap: () => _openDataPrivacy(user),
                ),
              ],
            ),
          ),
          AccountSection.divider(context),
          AccountSection(
            index: 3,
            title: 'Security',
            description: 'Keep your account safe.',
            child: WebPanel(
              children: [
                WebRow(
                  icon: Icons.password_rounded,
                  title: 'Password',
                  subtitle: 'Other devices are signed out when you change it',
                  trailing: AppButton.outline(
                    label: 'Change password',
                    size: AppButtonSize.sm,
                    fullWidth: false,
                    onPressed: () => context.push(RouteNames.changePassword),
                  ),
                ),
              ],
            ),
          ),
          AccountSection.divider(context),
          if (canDelete)
            AccountSection(
              index: 4,
              title: 'Danger zone',
              description: 'Permanent actions. Please be careful.',
              child: WebPanel(
                danger: true,
                children: [
                  WebRow(
                    icon: Icons.delete_forever_outlined,
                    danger: true,
                    title: 'Delete Account',
                    subtitle: 'Remove your account and all data',
                    trailing: AppButton.danger(
                      label: 'Delete',
                      size: AppButtonSize.sm,
                      fullWidth: false,
                      onPressed: () => context.push(RouteNames.deleteAccount),
                    ),
                  ),
                ],
              ),
            )
          else
            const AccountSection(
              index: 4,
              title: 'Account protection',
              description: 'Extra safety for the main admin account.',
              child: WebPanel(children: [_ProtectedRow()]),
            ),
          AppSpacing.v40,
          footer,
        ],
      ),
    );
  }

  static bool _allOff(NotificationPrefs p) =>
      !p.eventReminders && !p.bookingUpdates && !p.promotional && !p.leaveNow;
}

/// White card at the top: who is signed in → tap to edit the profile.
class _AccountHeader extends StatelessWidget {
  const _AccountHeader({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      semanticLabel: 'Edit profile',
      onTap: () => context.push(RouteNames.editProfile),
      child: Row(
        children: [
          ProfileAvatar(name: user.name, imageUrl: user.photoUrl, size: 52),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.title.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  user.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                AppSpacing.v8,
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: RoleChip(role: user.role),
                ),
              ],
            ),
          ),
          AppSpacing.h8,
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: p.primarySoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.edit_rounded,
              color: AppColors.primary,
              size: 18,
            ),
          ),
        ],
      ),
    ).fadeInUp();
  }
}

/// Super Admin: delete is blocked (rules + repository), so show why.
class _ProtectedRow extends StatelessWidget {
  const _ProtectedRow();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.roleSuperAdmin.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: const Icon(
              Icons.shield_rounded,
              size: 20,
              color: AppColors.roleSuperAdmin,
            ),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Protected account',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'The Super Admin account cannot be deleted.',
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VersionFooter extends StatelessWidget {
  const _VersionFooter({required this.version});
  final Future<String> version;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        Icon(Icons.event_available_rounded, color: p.textHint, size: 22),
        AppSpacing.v4,
        Text(
          AppConfig.appName,
          style: AppTextStyles.label.copyWith(
            color: p.textSecondary,
            fontWeight: FontWeight.w700,
          ),
        ),
        FutureBuilder<String>(
          future: version,
          builder: (context, snap) => AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.normal),
            child: Text(
              snap.data ?? ' ',
              key: ValueKey(snap.data),
              style: AppTextStyles.caption.copyWith(color: p.textHint),
            ),
          ),
        ),
        AppSpacing.v4,
        Text(
          'Developed by Ahmer Abid',
          style: AppTextStyles.micro.copyWith(color: p.textHint),
        ),
      ],
    );
  }
}

/// What data we keep, where, and who sees it — plus "Copy my data".
class _DataPrivacyView extends StatelessWidget {
  const _DataPrivacyView({required this.user, this.showTitle = true});
  final UserModel user;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final student = user.isIubStudent;
    final rows = <(IconData, String, String)>[
      (Icons.person_rounded, 'Profile', 'Name, email, phone number and photo.'),
      if (student)
        (
          Icons.badge_rounded,
          'University',
          'Roll number and department — read from your IUB email.',
        ),
      (
        Icons.confirmation_number_rounded,
        'Activity',
        'Bookings, tickets, attendance and certificates.',
      ),
      (
        Icons.tune_rounded,
        'Preferences',
        'Interest tags and notification settings.',
      ),
      (
        Icons.cloud_done_rounded,
        'Where it lives',
        'Google Firebase (Asia region). Photos are stored on Cloudinary. '
            'We never store card numbers.',
      ),
      (
        Icons.groups_rounded,
        'Who can see it',
        'You and university admins. Organizers see attendee details only '
            'for their own events.',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showTitle) ...[
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: p.primarySoft,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: const Icon(
                  Icons.verified_user_rounded,
                  color: AppColors.primary,
                ),
              ),
              AppSpacing.h12,
              Expanded(
                child: Text(
                  'Data & Privacy',
                  style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          AppSpacing.v16,
        ],
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: p.primarySoft,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(rows[i].$1, size: 20, color: AppColors.primary),
                ),
                AppSpacing.h12,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rows[i].$2,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        rows[i].$3,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ).staggered(i),
        AppSpacing.v8,
        AppButton(
          label: 'Copy my data',
          icon: Icons.copy_all_rounded,
          variant: AppButtonVariant.outline,
          onPressed: () async {
            await Clipboard.setData(
              ClipboardData(text: AccountLogic.exportJson(user)),
            );
            if (!context.mounted) return;
            HapticFeedback.lightImpact();
            context.showToast(
              'Your data was copied as JSON',
              type: ToastType.success,
            );
          },
        ),
        AppSpacing.v8,
        Text(
          'Want everything removed? Use Settings → Delete Account.',
          textAlign: TextAlign.center,
          style: AppTextStyles.caption.copyWith(color: p.textHint),
        ),
      ],
    ).animate().fadeIn(duration: AppMotion.of(context, AppMotion.normal));
  }
}

/// ✨ "Saving…" (spinner) ↔ "All changes saved" (green tick), cross-fades.
class _SaveStatus extends StatelessWidget {
  const _SaveStatus({required this.saving});
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.normal),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: a, child: child),
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, ?current],
      ),
      child: Row(
        key: ValueKey(saving),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (saving)
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            const Icon(
              Icons.check_circle_rounded,
              size: 15,
              color: AppColors.success,
            ),
          const SizedBox(width: 6),
          Text(
            saving ? 'Saving…' : 'All changes saved',
            style: AppTextStyles.caption.copyWith(
              color: saving ? p.textSecondary : AppColors.success,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
