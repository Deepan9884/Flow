import 'package:flutter_test/flutter_test.dart';
import 'package:flow_todo/features/tasks/models/recurrence_rule.dart';
import 'package:flow_todo/features/tasks/models/task.dart';
import 'package:flow_todo/features/tasks/services/task_completion_writer.dart';
import 'package:flow_todo/features/tasks/utils/recurrence.dart';

Task _task({bool done = false, DateTime? completedAt, RecurrenceRule? rule}) => Task(
      uuid: 't1',
      title: 'Write report',
      priority: 2,
      isCompleted: done,
      completedAt: completedAt,
      categoryIds: const ['c1'],
      subtasks: const [],
      recurrence: rule,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

void main() {
  final now = DateTime(2026, 11, 2, 10, 30);

  test('completing records an event and sets completedAt', () {
    final c = applyCompletion(_task(), true, now);
    expect(c.task.isCompleted, isTrue);
    expect(c.task.completedAt, now);
    expect(c.put, isNotNull);
    expect(c.put!.priority, 2);
    expect(c.put!.categoryIds, ['c1']);
    expect(c.deleteEventId, isNull);
  });

  test('completing an already completed task is a no-op', () {
    final done = _task(done: true, completedAt: DateTime(2026, 11, 1));
    final c = applyCompletion(done, true, now);
    expect(c.changed, isFalse);
    expect(c.task.completedAt, DateTime(2026, 11, 1));
  });

  test('reopening clears completedAt and targets this cycle event', () {
    final at = DateTime(2026, 11, 1, 9);
    final c = applyCompletion(_task(done: true, completedAt: at), false, now);
    expect(c.task.isCompleted, isFalse);
    expect(c.task.completedAt, isNull);
    expect(c.deleteEventId, 't1@${at.microsecondsSinceEpoch}');
    expect(c.put, isNull);
  });

  test('recurring tasks are flagged on the event', () {
    final rule = RecurrenceRule(frequency: RecurrenceFrequency.daily, interval: 1);
    final c = applyCompletion(_task(rule: rule), true, now);
    expect(c.put!.wasRecurring, isTrue);
  });

  test('rollover uses completedAt, not updatedAt', () {
    final rule = RecurrenceRule(frequency: RecurrenceFrequency.daily, interval: 1);
    // Completed yesterday, but edited today: must still roll over.
    final t = _task(done: true, completedAt: DateTime(2026, 11, 1, 9), rule: rule)
        .copyWith(
      updatedAt: now,
      dueDate: DateTime(2026, 11, 1, 18),
    );
    expect(shouldRecurrenceRollover(task: t, now: now), isTrue);
  });
}
