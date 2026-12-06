import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/widgets/app_toast.dart';
import 'package:unievent_360/core/widgets/timeline_stepper.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/features/events/logic/approval_tracking_logic.dart';

import '../../helpers/event_fakes.dart';

void main() {
  final sent = eventNow.subtract(const Duration(hours: 4));
  final decided = eventNow.subtract(const Duration(hours: 1));

  StatusHistoryEntry h(EventStatus s, DateTime at, [String? note]) =>
      StatusHistoryEntry(
        status: s,
        at: at,
        byUid: s == EventStatus.pending ? 'org' : 'adm',
        byName: s == EventStatus.pending ? 'Ali Organizer' : 'Sara Admin',
        note: note,
      );

  EventModel ev(
    EventStatus s, {
    List<StatusHistoryEntry>? history,
    String? reason,
    String? feedback,
    PendingChange? change,
    DateTime? published,
  }) => testEvent('e1', status: s).copyWith(
    statusHistory: history ?? [h(EventStatus.pending, sent)],
    rejectionReason: reason,
    adminFeedback: feedback,
    pendingChange: change,
    publishedAt: published,
  );

  List<(String, TimelineStepState)> shape(List<TimelineStep> s) => [
    for (final x in s) (x.title, x.state),
  ];

  group('timeline', () {
    test('pending = design: 2 done, decision pending, published grey', () {
      final steps = ApprovalTracking.steps(ev(EventStatus.pending), eventNow);
      expect(shape(steps), [
        ('Submitted', TimelineStepState.done),
        ('Under Review', TimelineStepState.done),
        ('Admin Decision', TimelineStepState.current),
        ('Published', TimelineStepState.upcoming),
      ]);
      expect(steps[2].subtitle, 'Pending');
      expect(steps[3].subtitle, 'Not reached yet');
    });

    test('rejected → failed decision with admin name', () {
      final e = ev(
        EventStatus.rejected,
        history: [
          h(EventStatus.pending, sent),
          h(EventStatus.rejected, decided, 'Venue too small'),
        ],
        reason: 'Venue too small',
      );
      final steps = ApprovalTracking.steps(e, eventNow);
      expect(steps[2].title, 'Rejected');
      expect(steps[2].state, TimelineStepState.failed);
      expect(steps[2].subtitle, contains('Sara Admin'));
      expect(steps[3].state, TimelineStepState.upcoming);
    });

    test('resubmitted: latest round only, title changes', () {
      final again = eventNow.subtract(const Duration(minutes: 30));
      final e = ev(
        EventStatus.pending,
        history: [
          h(EventStatus.pending, sent),
          h(EventStatus.rejected, decided, 'Fix poster'),
          h(EventStatus.pending, again, 'Resubmitted after changes'),
        ],
      );
      final steps = ApprovalTracking.steps(e, eventNow);
      expect(steps.first.title, 'Resubmitted');
      expect(steps[2].state, TimelineStepState.current);
      expect(ApprovalTracking.submittedAt(e), again);
      expect(ApprovalTracking.decision(e), isNull);
    });

    test('approved + upcoming → published, then "Completed" ahead', () {
      final e = ev(
        EventStatus.approved,
        history: [
          h(EventStatus.pending, sent),
          h(EventStatus.approved, decided),
        ],
        published: decided,
      );
      expect(shape(ApprovalTracking.steps(e, eventNow)), [
        ('Submitted', TimelineStepState.done),
        ('Under Review', TimelineStepState.done),
        ('Approved', TimelineStepState.done),
        ('Published', TimelineStepState.done),
        ('Completed', TimelineStepState.upcoming),
      ]);
    });

    test('live now + pending postpone request → current steps', () {
      final e = ev(
        EventStatus.approved,
        history: [
          h(EventStatus.pending, sent),
          h(EventStatus.approved, decided),
        ],
        published: decided,
        change: PendingChange(
          type: PendingChangeType.postpone,
          reason: 'Guest delayed',
          requestedAt: decided,
          requestedBy: 'org',
        ),
      );
      final steps = ApprovalTracking.steps(e, nov5(11));
      expect(
        steps.where((s) => s.state == TimelineStepState.current).map((s) {
          return s.title;
        }),
        ['Postpone requested', 'Happening now'],
      );
    });

    test('ended → completed; cancelled → failed last step', () {
      final base = [
        h(EventStatus.pending, sent),
        h(EventStatus.approved, decided),
      ];
      final done = ApprovalTracking.steps(
        ev(EventStatus.approved, history: base, published: decided),
        nov5(14),
      );
      expect(done.last.title, 'Completed');
      expect(done.last.state, TimelineStepState.done);

      final cancelled = ApprovalTracking.steps(
        ev(
          EventStatus.cancelled,
          history: [...base, h(EventStatus.cancelled, eventNow, 'Rain')],
          published: decided,
        ),
        eventNow,
      );
      expect(cancelled.last.title, 'Cancelled');
      expect(cancelled.last.state, TimelineStepState.failed);
    });

    test('old doc without history still works', () {
      final steps = ApprovalTracking.steps(
        ev(EventStatus.pending, history: const []),
        eventNow,
      );
      expect(steps, hasLength(4));
      expect(steps.first.state, TimelineStepState.done);
    });
  });

  group('status card', () {
    test('kind for every state', () {
      expect(
        ApprovalTracking.kind(ev(EventStatus.pending), eventNow),
        TrackKind.pending,
      );
      expect(
        ApprovalTracking.kind(ev(EventStatus.approved), eventNow),
        TrackKind.live,
      );
      expect(
        ApprovalTracking.kind(ev(EventStatus.approved), nov5(14)),
        TrackKind.completed,
      );
      expect(
        ApprovalTracking.kind(ev(EventStatus.rejected), eventNow),
        TrackKind.rejected,
      );
      expect(
        ApprovalTracking.kind(
          ev(
            EventStatus.approved,
            change: PendingChange(
              type: PendingChangeType.cancel,
              reason: 'x',
              requestedAt: eventNow,
              requestedBy: 'org',
            ),
          ),
          eventNow,
        ),
        TrackKind.changePending,
      );
      expect(
        ApprovalTracking.kind(ev(EventStatus.cancelled), eventNow),
        TrackKind.cancelled,
      );
    });

    test('wait text counts down from the submit', () {
      final e = ev(EventStatus.pending);
      expect(
        ApprovalTracking.waitText(e, sent),
        'Expected decision within 24 hours',
      );
      expect(
        ApprovalTracking.waitText(e, eventNow),
        'Expected decision within 20 hours',
      );
      expect(
        ApprovalTracking.waitText(e, sent.add(const Duration(hours: 30))),
        contains('longer than usual'),
      );
    });

    test('labels, reason and feedback', () {
      expect(
        ApprovalTracking.actionLabel(TrackKind.rejected),
        'Edit & Resubmit',
      );
      expect(ApprovalTracking.actionLabel(TrackKind.live), 'View as Student');
      expect(ApprovalTracking.actionLabel(TrackKind.pending), isNull);
      final e = ev(
        EventStatus.rejected,
        history: [
          h(EventStatus.pending, sent),
          h(EventStatus.rejected, decided),
        ],
        reason: '  Venue too small ',
        feedback: ' ',
      );
      expect(ApprovalTracking.reason(e), 'Venue too small');
      expect(ApprovalTracking.feedback(e), isNull);
      expect(ApprovalTracking.feedbackAt(e), decided);
    });
  });

  group('live changes', () {
    test('status change → toast with type', () {
      final pending = ev(EventStatus.pending);
      expect(ApprovalTracking.changeNote(pending, ev(EventStatus.approved)), (
        'Approved! Your event is now live 🎉',
        ToastType.success,
      ));
      expect(
        ApprovalTracking.changeNote(pending, ev(EventStatus.rejected))?.$2,
        ToastType.error,
      );
      expect(
        ApprovalTracking.changeNote(ev(EventStatus.rejected), pending)?.$1,
        'Resubmitted for approval',
      );
      expect(ApprovalTracking.changeNote(pending, pending), isNull);
    });

    test('declined request → warning', () {
      final change = PendingChange(
        type: PendingChangeType.postpone,
        reason: 'x',
        requestedAt: eventNow,
        requestedBy: 'org',
      );
      final open = ev(EventStatus.approved, change: change);
      final closed = testEvent('e1', status: EventStatus.approved);
      expect(ApprovalTracking.changeNote(open, closed), (
        'Postpone request declined',
        ToastType.warning,
      ));
    });

    test('activity titles', () {
      expect(
        ApprovalTracking.entryTitle(
          h(EventStatus.pending, sent, 'Resubmitted after changes'),
        ),
        'Resubmitted after changes',
      );
      expect(
        ApprovalTracking.entryNote(h(EventStatus.rejected, sent, 'Too late')),
        'Too late',
      );
      expect(
        ApprovalTracking.entryNote(h(EventStatus.pending, sent, 'Again')),
        isNull,
      );
    });
  });
}
