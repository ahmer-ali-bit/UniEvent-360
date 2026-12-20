import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../providers/auth_provider.dart';
import '../logic/event_form_logic.dart';
import '../widgets/event_details_view.dart';

/// `extra` of the preview route. From the wizard: [canSubmit] = true and
/// the page pops [submit] when the organizer taps Submit.
class EventPreviewArgs {
  const EventPreviewArgs({
    required this.event,
    this.canSubmit = false,
    this.fromEditor = false,
    this.submitLabel = 'Submit for Approval',
  });

  static const String submit = 'submit';

  final EventModel event;
  final bool canSubmit;

  /// Opened from the wizard → "Edit" just goes back to it.
  final bool fromEditor;
  final String submitLabel;
}

/// M18 — `/o/event/:id/preview`: the event exactly as students will see it.
class EventPreviewScreen extends StatefulWidget {
  const EventPreviewScreen({super.key, required this.eventId, this.args});

  final String eventId;
  final EventPreviewArgs? args;

  @override
  State<EventPreviewScreen> createState() => _EventPreviewScreenState();
}

class _EventPreviewScreenState extends State<EventPreviewScreen> {
  Future<EventModel?>? _load;

  @override
  void initState() {
    super.initState();
    if (widget.args == null) {
      _load = context.read<EventRepository>().fetch(widget.eventId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    if (args != null) return _PreviewView(args: args);
    return FutureBuilder<EventModel?>(
      future: _load,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return const Scaffold(
            appBar: AppAppBar(title: 'Preview'),
            body: Padding(
              padding: AppSpacing.pageAll,
              child: ShimmerList(itemCount: 4, shrinkWrap: true),
            ),
          );
        }
        final e = s.data;
        final uid = context.read<AuthProvider>().user?.uid;
        if (s.hasError || e == null || e.organizerId != uid) {
          final err = s.error;
          return Scaffold(
            appBar: const AppAppBar(title: 'Preview'),
            body: Center(
              child: EmptyState(
                icon: Icons.event_busy_outlined,
                title: 'Event not found',
                message: err is AppException
                    ? err.message
                    : 'It may have been deleted or the link is wrong.',
                actionLabel: 'Back to dashboard',
                onAction: () => context.go(RouteNames.organizerDashboard),
              ),
            ),
          );
        }
        return _PreviewView(args: EventPreviewArgs(event: e));
      },
    );
  }
}

class _PreviewView extends StatelessWidget {
  const _PreviewView({required this.args});
  final EventPreviewArgs args;

  bool get _editable =>
      EventFormLogic.editMode(args.event, DateTime.now()) !=
      EventEditMode.locked;

  void _edit(BuildContext context) {
    if (args.fromEditor) {
      context.pop();
      return;
    }
    context.pushReplacement(
      RouteNames.organizerEditEvent(args.event.id),
      extra: args.event,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final showBar = args.fromEditor || _editable;
    return Scaffold(
      appBar: AppAppBar(
        title: 'Preview',
        centerTitle: true,
        actions: [
          if (showBar)
            TextButton(
              onPressed: () => _edit(context),
              child: const Text('Edit'),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: EventDetailsView(
          event: args.event,
          top: const InfoBanner(
            message: 'This is how students will see your event',
          ),
        ),
      ),
      bottomNavigationBar: !showBar
          ? null
          : Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.md,
                AppSpacing.page,
                AppSpacing.md,
              ),
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(top: BorderSide(color: p.border)),
              ),
              child: SafeArea(
                top: false,
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: AppButton(
                            label: 'Edit Event',
                            variant: AppButtonVariant.outline,
                            size: AppButtonSize.md,
                            onPressed: () => _edit(context),
                          ),
                        ),
                        if (args.canSubmit) ...[
                          AppSpacing.h12,
                          Expanded(
                            flex: 3,
                            child: AppButton(
                              label: args.submitLabel,
                              icon: Icons.send_rounded,
                              size: AppButtonSize.md,
                              onPressed: () =>
                                  context.pop(EventPreviewArgs.submit),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
