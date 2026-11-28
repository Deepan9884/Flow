import 'package:isar/isar.dart';
import '../models/completion_event.dart';
import '../models/task.dart';
import '../models/recurrence_rule.dart';

/// Result of a completion state change.
class CompletionChange {
  final Task task;
  final CompletionEvent? put; // event to record (task became completed)
  final String? deleteEventId; // event to remove (task was reopened)
  const CompletionChange(this.task, {this.put, this.deleteEventId});
  bool get changed => put != null || deleteEventId != null;
}

bool _isRecurring(Task t) =>
    t.recurrence != null && t.recurrence!.frequency != RecurrenceFrequency.none;

/// Pure transition logic. Only a real false->true or true->false change
/// produces an event; repeating the same state is a no-op.
CompletionChange applyCompletion(Task task, bool done, DateTime now) {
  if (task.isCompleted == done) return CompletionChange(task);
  if (done) {
    final updated = task.copyWith(isCompleted: true, completedAt: now, updatedAt: now);
    final event = CompletionEvent(
      uuid: CompletionEvent.idFor(task.uuid, now),
      taskUuid: task.uuid,
      title: task.title,
      completedAt: now,
      dueDate: task.dueDate,
      priority: task.priority,
      categoryIds: task.categoryIds,
      projectId: task.projectId,
      wasRecurring: _isRecurring(task),
    );
    return CompletionChange(updated, put: event);
  }
  final prev = task.completedAt;
  return CompletionChange(
    task.copyWith(isCompleted: false, completedAt: null, updatedAt: now),
    deleteEventId: prev == null ? null : CompletionEvent.idFor(task.uuid, prev),
  );
}

/// Persists a [CompletionChange] inside an existing Isar write transaction.
Future<void> persistCompletion(Isar db, CompletionChange change) async {
  await db.tasks.put(change.task);
  final put = change.put;
  if (put != null) await db.completionEvents.put(put);
  final del = change.deleteEventId;
  if (del != null) {
    await db.completionEvents.delete(CompletionEvent(
      uuid: del,
      taskUuid: '',
      title: '',
      completedAt: DateTime.fromMicrosecondsSinceEpoch(0),
      categoryIds: const [],
    ).isarId);
  }
}

/// Idempotent backfill: completed tasks with no `completedAt` get one from
/// `updatedAt` plus a matching event. Safe to run on every start.
Future<int> backfillCompletions(Isar db) async {
  final pending = await db.tasks
      .filter()
      .isCompletedEqualTo(true)
      .and()
      .completedAtIsNull()
      .findAll();
  if (pending.isEmpty) return 0;
  await db.writeTxn(() async {
    for (final t in pending) {
      final at = t.updatedAt;
      await db.tasks.put(t.copyWith(completedAt: at));
      await db.completionEvents.put(CompletionEvent(
        uuid: CompletionEvent.idFor(t.uuid, at),
        taskUuid: t.uuid,
        title: t.title,
        completedAt: at,
        dueDate: t.dueDate,
        priority: t.priority,
        categoryIds: t.categoryIds,
        projectId: t.projectId,
        wasRecurring: _isRecurring(t),
        backfilled: true,
      ));
    }
  });
  return pending.length;
}
