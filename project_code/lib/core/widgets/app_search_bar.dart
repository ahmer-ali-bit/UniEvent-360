import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/debouncer.dart';
import '../utils/extensions.dart';

/// Rounded search field with debounce, clear button and optional filter button.
/// Set [readOnly] + [onTap] to use it as a tappable entry to a search screen.
class AppSearchBar extends StatefulWidget {
  const AppSearchBar({
    super.key,
    this.hint = 'Search events, speakers...',
    this.onChanged,
    this.onSubmitted,
    this.controller,
    this.autofocus = false,
    this.readOnly = false,
    this.onTap,
    this.onFilterTap,
    this.activeFilters = 0,
    this.debounce = const Duration(milliseconds: 400),
    this.glass = false,
  });

  final String hint;

  /// Called after the user stops typing for [debounce].
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextEditingController? controller;
  final bool autofocus;
  final bool readOnly;
  final VoidCallback? onTap;

  /// Shows a filter button with a badge when non-null.
  final VoidCallback? onFilterTap;
  final int activeFilters;
  final Duration debounce;

  /// Frosted-glass style for use on gradient / image headers (white text & icons).
  final bool glass;

  @override
  State<AppSearchBar> createState() => _AppSearchBarState();
}

class _AppSearchBarState extends State<AppSearchBar> {
  late final Debouncer _debouncer = Debouncer(duration: widget.debounce);
  TextEditingController? _own;
  TextEditingController get _c =>
      widget.controller ?? (_own ??= TextEditingController());

  @override
  void initState() {
    super.initState();
    _c.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    _c.removeListener(_rebuild);
    _debouncer.dispose();
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final glass = widget.glass;
    final field = TextField(
      controller: _c,
      autofocus: widget.autofocus,
      readOnly: widget.readOnly,
      onTap: widget.onTap,
      textInputAction: TextInputAction.search,
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      onChanged: (v) => _debouncer.run(() => widget.onChanged?.call(v.trim())),
      onSubmitted: (v) {
        _debouncer.cancel();
        widget.onSubmitted?.call(v.trim());
        widget.onChanged?.call(v.trim());
      },
      cursorColor: glass ? Colors.white : null,
      style: AppTextStyles.body.copyWith(
        color: glass ? Colors.white : p.textPrimary,
      ),
      decoration: InputDecoration(
        hintText: widget.hint,
        hintStyle: glass
            ? AppTextStyles.body.copyWith(
                color: Colors.white.withValues(alpha: 0.75),
              )
            : null,
        prefixIcon: Icon(
          Icons.search_rounded,
          size: 22,
          color: glass ? Colors.white : null,
        ),
        suffixIconColor: glass ? Colors.white : null,
        fillColor: glass
            ? Colors.white.withValues(alpha: 0.16)
            : p.surfaceVariant,
        border: OutlineInputBorder(
          borderRadius: AppRadius.brPill,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.brPill,
          borderSide: glass
              ? BorderSide(color: Colors.white.withValues(alpha: 0.22))
              : BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.brPill,
          borderSide: BorderSide(
            color: glass
                ? Colors.white.withValues(alpha: 0.7)
                : AppColors.primary,
            width: 1.2,
          ),
        ),
        suffixIcon: AnimatedSwitcher(
          duration: AppMotion.fast,
          child: _c.text.isEmpty || widget.readOnly
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.cancel_rounded, size: 20),
                  onPressed: () {
                    _c.clear();
                    _debouncer.cancel();
                    widget.onChanged?.call('');
                  },
                ),
        ),
      ),
    );

    if (widget.onFilterTap == null) return field;
    return Row(
      children: [
        Expanded(child: field),
        AppSpacing.h8,
        Badge(
          isLabelVisible: widget.activeFilters > 0,
          label: Text('${widget.activeFilters}'),
          backgroundColor: AppColors.accent,
          child: IconButton.filledTonal(
            tooltip: 'Filters',
            onPressed: widget.onFilterTap,
            icon: const Icon(Icons.tune_rounded),
          ),
        ),
      ],
    );
  }
}
