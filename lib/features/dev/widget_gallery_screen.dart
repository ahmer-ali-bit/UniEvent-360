import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/utils/extensions.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/widgets.dart';

/// DEV ONLY — shows every shared widget so we can check light/dark,
/// big text (1.3x) and keyboard behaviour on a real phone/tablet.
/// Removed from the router in the FINAL session.
class WidgetGalleryScreen extends StatefulWidget {
  const WidgetGalleryScreen({super.key});

  @override
  State<WidgetGalleryScreen> createState() => _WidgetGalleryScreenState();
}

class _WidgetGalleryScreenState extends State<WidgetGalleryScreen> {
  bool _bigText = false;
  int _tab = 0;
  int _nav = 0;
  int _qty = 1;
  int _rating = 4;
  String? _dept;
  Set<String> _cats = {'Tech'};
  bool _loading = false;
  final _bookmarked = <int>{};
  final _images = <String>[];

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(textScaler: TextScaler.linear(_bigText ? 1.3 : 1.0)),
      child: Scaffold(
        appBar: AppAppBar(
          title: 'Widget Gallery',
          subtitle: 'Foundation A check',
          showBack: false,
          actions: [
            IconButton(
              tooltip: 'Text 1.3x',
              icon: Icon(
                _bigText
                    ? Icons.text_decrease_rounded
                    : Icons.text_increase_rounded,
              ),
              onPressed: () => setState(() => _bigText = !_bigText),
            ),
            IconButton(
              tooltip: 'Light / Dark',
              icon: Icon(
                context.isDark
                    ? Icons.light_mode_rounded
                    : Icons.dark_mode_rounded,
              ),
              onPressed: () => context.read<ThemeProvider>().toggle(
                Theme.of(context).brightness,
              ),
            ),
            NotificationBell(
              count: 3,
              onTap: () => AppToast.info(context, '3 new notifications'),
            ),
          ],
        ),
        bottomNavigationBar: AppBottomNav(
          currentIndex: _nav,
          onTap: (i) => setState(() => _nav = i),
          items: const [
            AppNavItem(
              icon: Icons.home_outlined,
              activeIcon: Icons.home_rounded,
              label: 'Home',
            ),
            AppNavItem(
              icon: Icons.explore_outlined,
              activeIcon: Icons.explore_rounded,
              label: 'Explore',
            ),
            AppNavItem(
              icon: Icons.confirmation_number_outlined,
              activeIcon: Icons.confirmation_number_rounded,
              label: 'Tickets',
              badgeCount: 2,
            ),
            AppNavItem(
              icon: Icons.person_outline_rounded,
              activeIcon: Icons.person_rounded,
              label: 'Profile',
            ),
          ],
        ),
        body: LoadingOverlay(
          isLoading: _loading,
          message: 'Please wait...',
          child: ListView(
            padding: const EdgeInsets.only(bottom: AppSpacing.huge),
            children: [
              const ConnectivityBanner(isOnline: false),
              GradientHeader.greeting(
                title: 'Hello, Ahmer 👋',
                subtitle: 'Discover events happening at IUB',
                trailing: const AppAvatar(
                  name: 'Ahmer Ali',
                  size: 44,
                  borderColor: Colors.white,
                ),
                bottom: const AppSearchBar(readOnly: true, glass: true),
              ),
              _section('Config', [
                if (AppConfig.missingKeys.isEmpty)
                  const InfoBanner(
                    type: BannerType.success,
                    message: 'All env keys found (env.json).',
                  )
                else
                  InfoBanner(
                    type: BannerType.warning,
                    title: 'Missing keys in env.json',
                    message: AppConfig.missingKeys.join(', '),
                  ),
              ]),
              _section('Buttons', [
                AppButton(
                  label: 'Primary',
                  icon: Icons.bolt_rounded,
                  onPressed: () => AppToast.success(context, 'Saved!'),
                ),
                AppSpacing.v8,
                AppButton.secondary(
                  label: 'Secondary',
                  onPressed: () => AppToast.warning(context, 'Careful'),
                ),
                AppSpacing.v8,
                AppButton.outline(
                  label: 'Outline',
                  onPressed: () => AppToast.error(context, 'Something failed'),
                ),
                AppSpacing.v8,
                AppButton(label: 'Loading', isLoading: true, onPressed: () {}),
                AppSpacing.v8,
                AppButton(
                  label: 'Show loading overlay (2s)',
                  variant: AppButtonVariant.danger,
                  onPressed: () async {
                    setState(() => _loading = true);
                    await Future<void>.delayed(const Duration(seconds: 2));
                    if (mounted) setState(() => _loading = false);
                  },
                ),
              ]),
              _section('Stats (animated)', [
                LayoutBuilder(
                  builder: (context, c) {
                    final cols = c.maxWidth > 560 ? 4 : 2;
                    return GridView.count(
                      crossAxisCount: cols,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: _bigText ? 1.05 : 1.35,
                      children:
                          [
                                const StatCard(
                                  label: 'Total Events',
                                  value: 128,
                                  icon: Icons.event_rounded,
                                  trend: 12,
                                ),
                                const StatCard(
                                  label: 'Bookings',
                                  value: 2450,
                                  icon: Icons.confirmation_number_rounded,
                                  color: AppColors.accent,
                                  trend: -4,
                                ),
                                const StatCard(
                                  label: 'Revenue',
                                  valueText: 'Rs. 1.2M',
                                  icon: Icons.payments_rounded,
                                  color: AppColors.success,
                                ),
                                const StatCard(
                                  label: 'Volunteers',
                                  value: 46,
                                  icon: Icons.groups_rounded,
                                  color: AppColors.info,
                                ),
                              ]
                              .asMap()
                              .entries
                              .map((e) => e.value.staggered(e.key))
                              .toList(),
                    );
                  },
                ),
              ]),
              const SectionHeader(
                title: 'Trending Events',
                subtitle: 'Most booked this week',
              ),
              AppSpacing.v12,
              SizedBox(
                height: 230,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.page,
                  ),
                  itemCount: 3,
                  separatorBuilder: (_, _) => AppSpacing.h12,
                  itemBuilder: (_, i) => EventCardLarge(
                    width: 280,
                    title: [
                      'AI & Future Tech Summit 2026',
                      'Cultural Night',
                      'Career Fair',
                    ][i],
                    imageUrl: '',
                    startAt: DateTime.now().add(Duration(days: i + 2)),
                    venueName: 'Main Auditorium, IUB',
                    priceLabel: i == 1 ? 'Free' : 'Rs. 500',
                    badge: i == 0 ? 'Trending' : null,
                    interestedCount: 1200 + i * 300,
                    isBookmarked: _bookmarked.contains(i),
                    onBookmarkChanged: (v) => setState(
                      () => v ? _bookmarked.add(i) : _bookmarked.remove(i),
                    ),
                    onTap: () {},
                  ).staggered(i, axis: Axis.horizontal),
                ),
              ),
              _section('Event list tiles', [
                for (var i = 0; i < 2; i++) ...[
                  EventListTile(
                    title: i == 0
                        ? 'Flutter Workshop: Build beautiful apps with a very long title'
                        : 'Sports Gala',
                    imageUrl: '',
                    startAt: DateTime.now().add(const Duration(days: 5)),
                    venueName: 'CS Lab 3',
                    priceLabel: i == 0 ? 'Rs. 300' : 'Free',
                    tags: const ['Workshop', 'Tech'],
                    interestedCount: 340,
                    onTap: () {},
                  ),
                  AppSpacing.v12,
                ],
              ]),
              _section('Chips, badges, tabs', [
                ChipGroup<String>(
                  options: const [
                    'Tech',
                    'Sports',
                    'Cultural',
                    'Seminar',
                    'Workshop',
                  ],
                  selected: _cats,
                  multiSelect: true,
                  labelOf: (s) => s,
                  onChanged: (s) => setState(() => _cats = s),
                ),
                AppSpacing.v12,
                const Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    StatusBadge(status: 'confirmed'),
                    StatusBadge(status: 'pending'),
                    StatusBadge(status: 'cancelled'),
                    StatusBadge(status: 'live', showDot: true),
                    RoleBadge(role: 'organizer'),
                    RoleBadge(role: 'superAdmin'),
                    PriceChip(label: 'Free'),
                    PriceChip(label: 'Rs. 500'),
                  ],
                ),
                AppSpacing.v12,
                SegmentedTabs(
                  tabs: const ['Upcoming', 'Past', 'Cancelled'],
                  counts: const [3, 12, null],
                  selectedIndex: _tab,
                  onChanged: (i) => setState(() => _tab = i),
                ),
                AppSpacing.v12,
                FadeSwitcher(
                  child: Text(
                    [
                      'Upcoming tab content',
                      'Past tab content',
                      'Cancelled tab content',
                    ][_tab],
                    key: ValueKey(_tab),
                    style: AppTextStyles.body,
                  ),
                ),
                AppSpacing.v12,
                const TagWrap(
                  tags: ['#AI', '#Flutter', '#Firebase', '#IUB', '#FYP'],
                  max: 3,
                ),
              ]),
              _section('Form (open keyboard here)', [
                AppTextField(
                  label: 'Full Name',
                  hint: 'Ahmer Ali',
                  prefixIcon: Icons.person_outline,
                  isRequired: true,
                  textInputAction: TextInputAction.next,
                  validator: Validators.requiredField('Full name'),
                ),
                AppSpacing.v12,
                AppTextField(
                  label: 'Email',
                  hint: 'you@iub.edu.pk',
                  prefixIcon: Icons.mail_outline,
                  keyboardType: TextInputType.emailAddress,
                  validator: Validators.email,
                ),
                AppSpacing.v12,
                AppPasswordField(
                  controller: _pass,
                  showStrength: true,
                  showChecklist: true,
                ),
                AppSpacing.v12,
                AppDropdown<String>(
                  label: 'Department',
                  items: const [
                    'Information Technology',
                    'Computer Science',
                    'Software Engineering',
                  ],
                  itemLabel: (s) => s,
                  value: _dept,
                  onChanged: (v) => setState(() => _dept = v),
                ),
                AppSpacing.v12,
                DateTimeField(label: 'Event Start', onChanged: (_) {}),
                AppSpacing.v12,
                const AppTextField(
                  label: 'Description',
                  hint: 'Tell people about the event...',
                  maxLines: 4,
                  maxLength: 500,
                ),
                AppSpacing.v12,
                ImagePickerGrid(
                  label: 'Event Images',
                  images: _images,
                  onAdd: () => setState(() => _images.add('')),
                  onRemove: (i) => setState(() => _images.removeAt(i)),
                ),
              ]),
              _section('Quantity, rating, countdown, progress', [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    QuantitySelector(
                      value: _qty,
                      onChanged: (v) => setState(() => _qty = v),
                      max: 5,
                    ),
                    RatingStars(
                      rating: _rating.toDouble(),
                      onChanged: (v) => setState(() => _rating = v),
                      size: 26,
                    ),
                  ],
                ),
                AppSpacing.v16,
                Row(
                  children: [
                    Expanded(
                      child: CountdownTimer(
                        target: DateTime.now().add(
                          const Duration(minutes: 9, seconds: 59),
                        ),
                        prefix: 'Seat held: ',
                      ),
                    ),
                    AppSpacing.h12,
                    ProgressRing(
                      value: 0.72,
                      size: 72,
                      strokeWidth: 8,
                      center: Text('72%', style: AppTextStyles.title),
                    ),
                  ],
                ),
                AppSpacing.v16,
                const LabeledProgressBar(
                  label: 'VIP seats sold',
                  value: 38,
                  max: 50,
                ),
              ]),
              _section('Charts', [
                const LineChartCard(
                  title: 'Bookings',
                  subtitle: 'Last 7 days',
                  values: [12, 18, 9, 25, 30, 22, 40],
                  labels: ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
                ),
                AppSpacing.v12,
                const BarChartCard(
                  title: 'Revenue by tier',
                  points: [
                    ChartPoint('Regular', 42000),
                    ChartPoint('VIP', 65000, color: AppColors.accent),
                    ChartPoint('Student', 18000, color: AppColors.success),
                  ],
                ),
                AppSpacing.v12,
                const DonutChartCard(
                  title: 'Attendees',
                  centerValue: '320',
                  centerLabel: 'Total',
                  points: [
                    ChartPoint('Students', 240),
                    ChartPoint('Outsiders', 60),
                    ChartPoint('Faculty', 20),
                  ],
                ),
              ]),
              _section('Ticket bits', [
                const QrDisplay(data: 'UE360-DEMO-TICKET-123456', maxSize: 200),
                AppSpacing.v12,
                const QrDisplay(
                  data: 'used',
                  maxSize: 140,
                  dimmed: true,
                  overlayLabel: 'Used',
                ),
                AppSpacing.v12,
                const AppCard(
                  child: Column(
                    children: [
                      KeyValueRow(
                        label: 'Booking ID',
                        value: 'BK-7F3A21',
                        copyable: true,
                      ),
                      KeyValueRow(label: 'Tier', value: 'VIP × 2'),
                      KeyValueRow(label: 'Total', value: 'Rs. 1,000'),
                    ],
                  ),
                ),
                AppSpacing.v12,
                const OtpLikeCodeBox(code: '372914', highlightIndex: 2),
                AppSpacing.v12,
                const TimelineStepper(
                  steps: [
                    TimelineStep(
                      title: 'Submitted',
                      trailing: 'May 20',
                      state: TimelineStepState.done,
                    ),
                    TimelineStep(
                      title: 'Under review',
                      subtitle: 'Admin is checking your event',
                      state: TimelineStepState.current,
                    ),
                    TimelineStep(title: 'Published'),
                  ],
                ),
              ]),
              _section('Dialogs & sheets', [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppButton.outline(
                      label: 'Confirm',
                      fullWidth: false,
                      size: AppButtonSize.sm,
                      onPressed: () => AppDialog.confirm(
                        context,
                        title: 'Publish event?',
                        message: 'Students will see it right away.',
                      ),
                    ),
                    AppButton.outline(
                      label: 'Destructive',
                      fullWidth: false,
                      size: AppButtonSize.sm,
                      onPressed: () => AppDialog.destructive(
                        context,
                        title: 'Delete event?',
                        message: 'This cannot be undone.',
                        confirmText: 'DELETE',
                      ),
                    ),
                    AppButton.outline(
                      label: 'Filter sheet',
                      fullWidth: false,
                      size: AppButtonSize.sm,
                      onPressed: _openFilters,
                    ),
                    AppButton.outline(
                      label: 'Success',
                      fullWidth: false,
                      size: AppButtonSize.sm,
                      onPressed: _openSuccess,
                    ),
                  ],
                ),
              ]),
              _section('States', [
                const ShimmerList(
                  itemCount: 2,
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                ),
                AppSpacing.v12,
                const EmptyState(
                  title: 'No tickets yet',
                  message: 'Book an event and your tickets will show here.',
                  icon: Icons.confirmation_number_outlined,
                  compact: true,
                ),
                ErrorState(onRetry: () {}, compact: true),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  final _pass = TextEditingController();

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  Widget _section(String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.xxl,
        AppSpacing.page,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: AppTextStyles.h3.copyWith(
              color: context.palette.textPrimary,
            ),
          ),
          AppSpacing.v12,
          ...children,
        ],
      ),
    );
  }

  void _openFilters() {
    var sel = <String>{};
    AppBottomSheet.show<void>(
      context,
      child: StatefulBuilder(
        builder: (context, setSheet) => FilterSheetScaffold(
          onReset: () => setSheet(() => sel = {}),
          onApply: () => Navigator.pop(context),
          sections: [
            FilterSection(
              title: 'Category',
              child: ChipGroup<String>(
                options: const ['Tech', 'Sports', 'Cultural', 'Seminar'],
                selected: sel,
                multiSelect: true,
                labelOf: (s) => s,
                onChanged: (s) => setSheet(() => sel = s),
              ),
            ),
            const FilterSection(
              title: 'Search inside sheet',
              child: AppTextField(hint: 'Type to test keyboard'),
            ),
          ],
        ),
      ),
    );
  }

  void _openSuccess() {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: SuccessCelebration(
            title: 'Booking Confirmed!',
            message: 'Your ticket is ready in My Tickets.',
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.lg),
              child: AppButton(
                label: 'View Ticket',
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
