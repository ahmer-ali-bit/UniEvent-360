import 'package:material_ui/material_ui.dart';

/// One interest tag (used for user interests and event tags).
class InterestTag {
  const InterestTag(this.id, this.label, this.icon);
  final String id;
  final String label;
  final IconData icon;
}

abstract final class InterestTags {
  static const List<InterestTag> all = [
    InterestTag('technology', 'Technology', Icons.memory_rounded),
    InterestTag('sports', 'Sports', Icons.sports_cricket_rounded),
    InterestTag('arts', 'Arts', Icons.palette_rounded),
    InterestTag('music', 'Music', Icons.music_note_rounded),
    InterestTag('coding', 'Coding', Icons.code_rounded),
    InterestTag('ai_ml', 'AI / ML', Icons.psychology_rounded),
    InterestTag(
      'entrepreneurship',
      'Entrepreneurship',
      Icons.rocket_launch_rounded,
    ),
    InterestTag('design', 'Design', Icons.brush_rounded),
    InterestTag('photography', 'Photography', Icons.photo_camera_rounded),
    InterestTag('debate', 'Debate', Icons.record_voice_over_rounded),
    InterestTag('gaming', 'Gaming', Icons.sports_esports_rounded),
    InterestTag('cultural', 'Cultural', Icons.festival_rounded),
    InterestTag('academic', 'Academic', Icons.school_rounded),
    InterestTag('workshop', 'Workshop', Icons.handyman_rounded),
    InterestTag('seminar', 'Seminar', Icons.co_present_rounded),
    InterestTag('hackathon', 'Hackathon', Icons.terminal_rounded),
    InterestTag('reading', 'Reading', Icons.menu_book_rounded),
    InterestTag(
      'volunteering',
      'Volunteering',
      Icons.volunteer_activism_rounded,
    ),
  ];

  static InterestTag? byId(String id) {
    for (final t in all) {
      if (t.id == id) return t;
    }
    return null;
  }

  static String labelOf(String id) => byId(id)?.label ?? id;
}
