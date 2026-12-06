import 'package:material_ui/material_ui.dart';

import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import 'web_frame_scope.dart';

/// Clean app bar: round grey back button, bold title, optional subtitle.
///
/// Inside the web frame (sidebar + top bar, ≥ 1024 px) the frame's top bar
/// already shows the title and back button, so this bar shrinks to just
/// its [actions] (or disappears completely).
class AppAppBar extends StatelessWidget implements PreferredSizeWidget {
  const AppAppBar({
    super.key,
    this.title,
    this.subtitle,
    this.titleWidget,
    this.actions,
    this.showBack = true,
    this.onBack,
    this.centerTitle = false,
    this.bottom,
    this.backgroundColor,
    this.foregroundColor,
  });

  final String? title;
  final String? subtitle;

  /// Custom title (overrides [title]/[subtitle]).
  final Widget? titleWidget;
  final List<Widget>? actions;

  /// Shows a back button when the route can pop.
  final bool showBack;
  final VoidCallback? onBack;
  final bool centerTitle;
  final PreferredSizeWidget? bottom;
  final Color? backgroundColor;
  final Color? foregroundColor;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final frame = WebFrameScope.maybeOf(context);
    if (frame != null) return _webToolbar(context, frame);
    final p = context.palette;
    final canPop = Navigator.of(context).canPop();
    final fg = foregroundColor ?? p.textPrimary;
    final back = showBack && (canPop || onBack != null);
    return AppBar(
      backgroundColor: backgroundColor,
      foregroundColor: fg,
      centerTitle: centerTitle,
      automaticallyImplyLeading: false,
      titleSpacing: back ? 4 : 16,
      leadingWidth: 64,
      leading: back
          ? Center(
              child: Tooltip(
                message: 'Back',
                child: Material(
                  color: foregroundColor == null
                      ? p.surfaceVariant
                      : fg.withValues(alpha: 0.16),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onBack ?? () => Navigator.of(context).maybePop(),
                    child: SizedBox(
                      width: 42,
                      height: 42,
                      child: Icon(
                        Icons.arrow_back_rounded,
                        size: 21,
                        color: fg,
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
      title:
          titleWidget ??
          Column(
            crossAxisAlignment: centerTitle
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (title != null)
                Text(
                  title!,
                  style: AppTextStyles.h3.copyWith(color: fg),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: AppTextStyles.caption.copyWith(
                    color:
                        foregroundColor?.withValues(alpha: 0.8) ??
                        p.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
      actions: actions == null ? null : [...actions!, const SizedBox(width: 4)],
      bottom: bottom,
    );
  }

  /// Web: no title/back (the top bar has them). Actions move into the top
  /// bar when the frame offers a slot; otherwise a slim actions row.
  Widget _webToolbar(BuildContext context, WebFrameScope frame) {
    final hasActions = actions?.isNotEmpty ?? false;
    final slot = frame.actions;
    if (slot != null) {
      final list = hasActions ? actions : null;
      // After this frame (never set state during build).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) slot.value = list;
      });
    }
    final showRow = hasActions && slot == null;
    if (!showRow && bottom == null) return const SizedBox.shrink();
    return AppBar(
      automaticallyImplyLeading: false,
      primary: false,
      toolbarHeight: showRow ? 52 : 0,
      backgroundColor: backgroundColor ?? Colors.transparent,
      foregroundColor: foregroundColor,
      actions: showRow ? [...actions!, const SizedBox(width: 16)] : null,
      bottom: bottom,
    );
  }
}
