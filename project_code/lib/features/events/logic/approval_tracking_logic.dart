import 'package:material_ui/material_ui.dart' show Icons;

import '../../../core/constants/enums.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/timeline_stepper.dart';
import '../../../data/models/event_model.dart';

/// Which status card the organizer sees under the timeline.
enum TrackKind {
  draft,
  pending,
  live,
  rejected,
  changePending,
  postponed,
  cancelled,
  completed,
}

/// M19 — Event Approval Tracking: the timeline + status card are built
/// only from the event doc (`status`, `statusHistory`, `pendingChange`),
/// so no extra reads or writes are needed.
abstract final class ApprovalTracking {
  /// Promised review time shown while pending.
  static const Duration decisionWindow = Duration(hours: 24);

  static const String _notYet = 'Not reached yet';

  static TrackKind kind(EventModel e, DateTime now) {
    final s = e.effectiveStatusAt(now);
    final open = s == EventStatus.approved || s == EventStatus.postponed;
    if (open && e.pendingChange != null) return TrackKind.changePending;
    return switch (s) {
      EventStatus.draft => TrackKind.draft,
      EventStatus.pending => TrackKind.pending,
      EventStatus.approved => TrackKind.live,
      EventStatus.rejected => TrackKind.rejected,
      EventStatus.postponed => TrackKind.postponed,
      EventStatus.cancelled => TrackKind.cancelled,
      EventStatus.completed => TrackKind.completed,
    };
  }

  static int _lastSubmit(EventModel e) =>
      e.statusHistory.lastIndexWhere((h) => h.status == EventStatus.pending);

  /// When the latest submission was sent (falls back for old docs).
  static DateTime? submittedAt(EventModel e) {
    final i = _lastSubmit(e);
    return i < 0 ? e.updatedAt ?? e.createdAt : e.statusHistory[i].at;
  }

  static bool isResubmission(EventModel e) => e.statusHistory
      .take(_lastSubmit(e).clamp(0, e.statusHistory.length))
      .any((h) => h.status == EventStatus.pending);

  /// The admin's Approve / Reject on the latest submission.
  static StatusHistoryEntry? decision(EventModel e) {
    for (final h in e.statusHistory.skip(_lastSubmit(e) + 1)) {
      if (h.status == EventStatus.approved ||
          h.status == EventStatus.rejected) {
        return h;
      }
    }
    return null;
  }

  static String _at(DateTime d) => Formatters.dateTime(d);

  /// Approved at some point (old docs may lack `publishedAt`).
  static bool _isPublic(EventStatus s) =>
      s == EventStatus.approved ||
      s == EventStatus.postponed ||
      s == EventStatus.completed ||
      s == EventStatus.cancelled;

  static String _by(StatusHistoryEntry h) =>
      h.byName.isEmpty ? _at(h.at) : '${_at(h.at)} · ${h.byName}';

  static List<TimelineStep> steps(EventModel e, DateTime now) {
    final draft = e.status == EventStatus.draft;
    final sent = submittedAt(e);
    final sentText = draft || sent == null ? _notYet : _at(sent);
    final d = decision(e);
    final published =
        e.publishedAt ?? (d?.status == EventStatus.approved ? d?.at : null);
    final isPublished = published != null || _isPublic(e.status);
    final steps = [
      TimelineStep(
        title: isResubmission(e) ? 'Resubmitted' : 'Submitted',
        subtitle: draft ? 'Finish and submit your event' : sentText,
        icon: draft ? Icons.edit_note_rounded : null,
        state: draft ? TimelineStepState.current : TimelineStepState.done,
      ),
      TimelineStep(
        title: 'Under Review',
        subtitle: sentText,
        state: draft ? TimelineStepState.upcoming : TimelineStepState.done,
      ),
      _decisionStep(e, d, published),
      TimelineStep(
        title: 'Published',
        subtitle: published != null
            ? _at(published)
            : (isPublished ? null : _notYet),
        state: isPublished
            ? TimelineStepState.done
            : TimelineStepState.upcoming,
      ),
    ];
    if (!isPublished) return steps;

    for (final h in e.statusHistory) {
      if (h.status == EventStatus.postponed &&
          (published == null || h.at.isAfter(published))) {
        steps.add(
          TimelineStep(
            title: 'Postponed',
            subtitle: _by(h),
            icon: Icons.update_rounded,
            state: TimelineStepState.done,
          ),
        );
      }
    }
    if (e.status == EventStatus.cancelled) {
      final c = e.statusHistory
          .where((h) => h.status == EventStatus.cancelled)
          .lastOrNull;
      final at = c?.at ?? e.updatedAt;
      steps.add(
        TimelineStep(
          title: 'Cancelled',
          subtitle: c != null ? _by(c) : (at == null ? null : _at(at)),
          state: TimelineStepState.failed,
        ),
      );
      return steps;
    }
    if (e.effectiveStatusAt(now) == EventStatus.completed) {
      steps.add(
        TimelineStep(
          title: 'Completed',
          subtitle: _at(e.completedAt ?? e.endAt),
          icon: Icons.flag_rounded,
          state: TimelineStepState.done,
        ),
      );
      return steps;
    }
    final change = e.pendingChange;
    if (change != null) {
      steps.add(
        TimelineStep(
          title: change.type == PendingChangeType.cancel
              ? 'Cancellation requested'
              : 'Postpone requested',
          subtitle: 'Waiting for admin re-approval',
          state: TimelineStepState.current,
        ),
      );
    }
    if (e.isLiveAt(now)) {
      steps.add(
        TimelineStep(
          title: 'Happening now',
          subtitle: 'Ends at ${Formatters.time(e.endAt)}',
          icon: Icons.sensors_rounded,
          state: TimelineStepState.current,
        ),
      );
    }
    steps.add(
      TimelineStep(
        title: 'Completed',
        subtitle: 'After ${_at(e.endAt)}',
        icon: Icons.flag_outlined,
      ),
    );
    return steps;
  }

  static TimelineStep _decisionStep(
    EventModel e,
    StatusHistoryEntry? d,
    DateTime? published,
  ) {
    switch (e.status) {
      case EventStatus.draft:
        return const TimelineStep(title: 'Admin Decision', subtitle: _notYet);
      case EventStatus.pending:
        return const TimelineStep(
          title: 'Admin Decision',
          subtitle: 'Pending',
          state: TimelineStepState.current,
        );
      case EventStatus.rejected:
        return TimelineStep(
          title: 'Rejected',
          subtitle: d == null ? null : _by(d),
          state: TimelineStepState.failed,
        );
      default:
        return TimelineStep(
          title: 'Approved',
          subtitle: d != null
              ? _by(d)
              : (published == null ? null : _at(published)),
          state: TimelineStepState.done,
        );
    }
  }

  // ───────────────────────── Status card ─────────────────────────

  static String title(TrackKind k, EventModel e) => switch (k) {
    TrackKind.draft => 'Not submitted yet',
    TrackKind.pending => 'Status: Pending Approval',
    TrackKind.live => 'Your event is live',
    TrackKind.rejected => 'Rejected',
    TrackKind.changePending =>
      e.pendingChange?.type == PendingChangeType.cancel
          ? 'Cancellation request pending'
          : 'Postpone request pending',
    TrackKind.postponed => 'Event postponed',
    TrackKind.cancelled => 'Event cancelled',
    TrackKind.completed => 'Event completed',
  };

  static String message(TrackKind k, EventModel e, DateTime now) => switch (k) {
    TrackKind.draft => 'Finish the details and submit it for approval.',
    TrackKind.pending => waitText(e, now),
    TrackKind.live =>
      e.isLiveAt(now)
          ? 'Happening right now — ends at ${Formatters.time(e.endAt)}.'
          : 'Students can now find and book it.',
    TrackKind.rejected => 'Update your event and submit it again.',
    TrackKind.changePending => switch (e.pendingChange?.newStartAt) {
      final d? => 'Waiting for admin re-approval. New date: ${_at(d)}.',
      null => 'Waiting for admin re-approval.',
    },
    TrackKind.postponed => 'New date: ${_at(e.startAt)}.',
    TrackKind.cancelled => 'Students can no longer book this event.',
    TrackKind.completed =>
      'Ended ${Formatters.date(e.endAt)}. See how it went in the report.',
  };

  /// "Expected decision within 24 hours" → counts down from the submit.
  static String waitText(EventModel e, DateTime now) {
    final sent = submittedAt(e);
    if (sent == null) return 'Expected decision within 24 hours';
    final left = decisionWindow - now.difference(sent);
    if (left <= Duration.zero) {
      return 'Taking a little longer than usual — a decision is on its way.';
    }
    final hours = (left.inMinutes / 60).ceil();
    return hours <= 1
        ? 'Expected decision within the hour'
        : 'Expected decision within $hours hours';
  }

  /// Button on the status card (null = none).
  static String? actionLabel(TrackKind k) => switch (k) {
    TrackKind.draft => 'Continue Editing',
    TrackKind.rejected => 'Edit & Resubmit',
    TrackKind.live ||
    TrackKind.postponed ||
    TrackKind.changePending => 'View as Student',
    TrackKind.completed => 'View Report',
    TrackKind.pending || TrackKind.cancelled => null,
  };

  static String? reason(EventModel e) => _clean(e.rejectionReason);

  static String? feedback(EventModel e) => _clean(e.adminFeedback);

  /// Time of the feedback: the Reject entry, else the last update
  /// (a declined Postpone / Cancel request has no history entry).
  static DateTime? feedbackAt(EventModel e) =>
      (e.status == EventStatus.rejected ? decision(e)?.at : null) ??
      e.updatedAt;

  static String? _clean(String? s) {
    final t = s?.trim();
    return t == null || t.isEmpty ? null : t;
  }

  // ───────────────────────── Live changes ─────────────────────────

  /// Toast when the doc changes while the screen is open (null = nothing
  /// the organizer needs to know).
  static (String, ToastType)? changeNote(EventModel old, EventModel next) {
    if (old.status != next.status) {
      return switch (next.status) {
        EventStatus.approved => (
          'Approved! Your event is now live 🎉',
          ToastType.success,
        ),
        EventStatus.rejected => (
          'Your event was not approved — see why below',
          ToastType.error,
        ),
        EventStatus.pending => (
          old.status == EventStatus.rejected
              ? 'Resubmitted for approval'
              : 'Submitted for approval',
          ToastType.info,
        ),
        EventStatus.postponed => (
          'Postponement approved — new date saved',
          ToastType.success,
        ),
        EventStatus.cancelled => ('Your event was cancelled', ToastType.error),
        EventStatus.completed => ('Your event is completed', ToastType.success),
        EventStatus.draft => ('Moved back to drafts', ToastType.info),
      };
    }
    final was = old.pendingChange;
    final now = next.pendingChange;
    if (was != null && now == null) {
      return ('${was.type.label} request declined', ToastType.warning);
    }
    if (was == null && now != null) {
      return ('${now.type.label} request sent for approval', ToastType.info);
    }
    return null;
  }

  // ───────────────────────── Activity log ─────────────────────────

  static String entryTitle(StatusHistoryEntry h) => switch (h.status) {
    EventStatus.pending => h.note ?? 'Submitted for approval',
    EventStatus.approved => 'Approved & published',
    EventStatus.rejected => 'Rejected',
    EventStatus.postponed => 'Postponed',
    EventStatus.cancelled => 'Cancelled',
    EventStatus.completed => 'Completed',
    EventStatus.draft => 'Saved as draft',
  };

  /// Extra line under an entry (the reason), null when the note is
  /// already the title.
  static String? entryNote(StatusHistoryEntry h) =>
      h.status == EventStatus.pending ? null : _clean(h.note);
}
