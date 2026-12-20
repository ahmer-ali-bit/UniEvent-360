import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../data/models/user_model.dart';
import '../widgets/user_activity_view.dart';

/// M29 — `/system/user/:uid/activity` (phone page; web uses the side
/// panel of User Management, but deep links land here too).
class UserActivityScreen extends StatelessWidget {
  const UserActivityScreen({super.key, required this.uid, this.initial});

  final String uid;
  final UserModel? initial;

  @override
  Widget build(BuildContext context) {
    // Web: the page bar has the title.
    final web = WebFrameScope.active(context);
    return Scaffold(
      body: SafeArea(
        top: !web,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                if (!web)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      AppSpacing.md,
                      AppSpacing.page,
                      0,
                    ),
                    child: CleanHeader(main: 'User', soft: 'Activity'),
                  ),
                Expanded(
                  child: UserActivityView(uid: uid, initial: initial),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
