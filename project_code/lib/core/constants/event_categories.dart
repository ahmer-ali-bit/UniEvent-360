import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Event category (stored as `events.category` = [id]).
class EventCategory {
  const EventCategory(this.id, this.label, this.icon, this.color);
  final String id;
  final String label;
  final IconData icon;
  final Color color;
}

abstract final class EventCategories {
  static const List<EventCategory> all = [
    EventCategory(
      'workshop',
      'Workshop',
      Icons.handyman_rounded,
      AppColors.primary,
    ),
    EventCategory(
      'seminar',
      'Seminar',
      Icons.co_present_rounded,
      AppColors.info,
    ),
    EventCategory(
      'conference',
      'Conference',
      Icons.groups_rounded,
      AppColors.roleSuperAdmin,
    ),
    EventCategory(
      'cultural',
      'Cultural',
      Icons.festival_rounded,
      AppColors.accent,
    ),
    EventCategory(
      'sports',
      'Sports',
      Icons.sports_cricket_rounded,
      AppColors.success,
    ),
    EventCategory(
      'hackathon',
      'Hackathon',
      Icons.terminal_rounded,
      AppColors.roleOrganizer,
    ),
    EventCategory('talk', 'Talk', Icons.mic_rounded, AppColors.warning),
    EventCategory(
      'competition',
      'Competition',
      Icons.emoji_events_rounded,
      AppColors.gold,
    ),
    EventCategory(
      'exhibition',
      'Exhibition',
      Icons.museum_rounded,
      AppColors.error,
    ),
    EventCategory(
      'other',
      'Other',
      Icons.category_rounded,
      AppColors.lightTextSecondary,
    ),
  ];

  static EventCategory byId(String? id) {
    for (final c in all) {
      if (c.id == id) return c;
    }
    return all.last;
  }
}
