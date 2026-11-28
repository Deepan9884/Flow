import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:isar/isar.dart';
import 'package:uuid/uuid.dart';
import '../models/task.dart';
import '../models/subtask.dart';
import '../models/recurrence_rule.dart';
import '../utils/recurrence.dart';
import '../utils/task_order.dart';
import '../services/task_completion_writer.dart';
import '../models/completion_event.dart';
import '../../../core/db/app_database.dart';
import '../../../core/theme/theme_config.dart';
import '../../../services/notification_service.dart';

final taskListProvider = StateNotifierProvider<TaskNotifier, List<Task>>((ref) {
  return TaskNotifier(onFirstLoad: () => ref.read(taskInitialLoadingProvider.notifier).state = false);
});

/// True until the first database read finishes. Lets screens show a skeleton
/// instead of flashing the "no tasks" empty state on startup.
final taskInitialLoadingProvider = StateProvider<bool>((ref) => true);

class TaskNotifier extends StateNotifier<List<Task>> {
  final VoidCallback? _onFirstLoad;

  TaskNotifier({VoidCallback? onFirstLoad})
      : _onFirstLoad = onFirstLoad,
        super([]) {
    _loadTasks().whenComplete(() => _onFirstLoad?.call());
  }

  Isar? get _isar => AppDatabase.instanceOrNull;

  Future<void> reloadTasks() async => _loadTasks();

  Future<void> _loadTasks() async {
    try {
      final db = _isar;
      if (db == null) return;
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      await backfillCompletions(db);
      final tasks = await db.tasks.where().findAll();

      // 1. Self-healing: Repair any legacy tasks where due date was erroneously before start time
      for (final t in tasks) {
        if (t.reminderAt != null && t.dueDate != null && t.dueDate!.isBefore(t.reminderAt!)) {
          final repaired = t.copyWith(
            dueDate: t.reminderAt!.add(const Duration(minutes: 30)),
            updatedAt: DateTime.now(),
          );
          await db.writeTxn(() async {
            await db.tasks.put(repaired);
          });
        }
      }

      // 3. Auto-rollover recurring tasks when their next occurrence day arrives:
      // When tomorrow/next scheduled day comes, completed recurring tasks reset to uncompleted!
      final currentTasks = await db.tasks.where().findAll();
      for (final t in currentTasks) {
        if (shouldRecurrenceRollover(task: t, now: now)) {
          final rule = t.recurrence!;
          DateTime? nextDue = t.dueDate;
          if (nextDue != null) {
            while (nextDue!.isBefore(today)) {
              nextDue = shiftRecurrence(nextDue, rule);
            }
          }
          DateTime? nextReminder = t.reminderAt;
          if (nextReminder != null) {
            while (nextReminder!.isBefore(now)) {
              nextReminder = shiftRecurrence(nextReminder, rule);
            }
          }

          final rolledOver = t.copyWith(
            isCompleted: false,
            completedAt: null,
            dueDate: nextDue,
            reminderAt: nextReminder,
            subtasks: t.subtasks.map((s) => s.copyWith(isDone: false)).toList(),
            updatedAt: now,
          );

          await db.writeTxn(() async {
            await db.tasks.put(rolledOver);
          });
          await _scheduleIfEnabled(rolledOver);
        }
      }

      final freshTasks = await db.tasks.where().findAll();
      // Sort tasks: uncompleted first, then by priority (descending), then by due date
      _sortAndSetState(freshTasks);

      // Self-healing: Re-schedule reminders for all uncompleted future tasks (e.g. after reboot or update)
      if (await _notificationsEnabled()) {
        for (final t in freshTasks) {
          if (!t.isCompleted) {
            final hasFutureReminder = t.reminderAt != null && t.reminderAt!.isAfter(now);
            final hasFutureDue = t.dueDate != null && t.dueDate!.isAfter(now);
            if (hasFutureReminder || hasFutureDue) {
              await NotificationService.scheduleTaskReminder(t);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Flow TaskNotifier load failed: $e');
    }
  }

  /// Runs [op] inside a write transaction. Storage failures are logged and
  /// swallowed so a full/corrupt disk degrades instead of crashing the app.
  Future<void> _guardedWrite(Future<void> Function(Isar db) op) async {
    try {
      final db = _isar;
      if (db == null) return;
      await db.writeTxn(() async {
        await op(db);
      });
    } catch (e) {
      debugPrint('Flow TaskNotifier write failed: $e');
    }
  }

  /// Reads the user-facing notifications kill-switch (defaults to on).
  Future<bool> _notificationsEnabled() async {
    final db = _isar;
    if (db == null) return true;
    final cfg = await db.themeConfigs.where().findFirst();
    return cfg?.notificationsEnabled ?? true;
  }

  /// Schedules [task]'s reminder when the user has notifications enabled.
  /// Never throws: scheduling is always best-effort.
  Future<void> _scheduleIfEnabled(Task task) async {
    if (task.isCompleted || (task.reminderAt == null && task.dueDate == null)) return;
    try {
      if (await _notificationsEnabled()) {
        await NotificationService.scheduleTaskReminder(task);
      }
    } catch (_) {
      // Reminder persisted; scheduling is best-effort.
    }
  }

  void _sortAndSetState(List<Task> tasks) {
    tasks.sort(compareTasks);
    if (listEquals(state, tasks)) return;
    state = List.from(tasks);
  }

  Future<void> addTask({
    required String title,
    String? notes,
    DateTime? dueDate,
    DateTime? reminderAt,
    int priority = 0,
    List<String> categoryIds = const [],
    String? wallpaperPath,
    double wallpaperOffsetY = 0.0,
    String? soundPath,
    RecurrenceRule? recurrence,
    String? projectId,
  }) async {
    final now = DateTime.now();
    DateTime? effectiveDueDate = dueDate;
    if (effectiveDueDate != null && reminderAt != null && effectiveDueDate.isBefore(reminderAt)) {
      effectiveDueDate = reminderAt.add(const Duration(minutes: 30));
    }

    final task = Task(
      uuid: const Uuid().v4(),
      title: title,
      notes: notes,
      dueDate: effectiveDueDate,
      reminderAt: reminderAt,
      priority: priority,
      categoryIds: categoryIds,
      subtasks: const [],
      recurrence: recurrence,
      createdAt: now,
      updatedAt: now,
      wallpaperPath: wallpaperPath,
      wallpaperOffsetY: wallpaperOffsetY,
      soundPath: soundPath,
      projectId: projectId,
    );

    await _guardedWrite((db) async {
      await db.tasks.put(task);
    });

    // Refresh the list first so the new task always appears, even if
    // notification scheduling fails on the device.
    await _loadTasks();
    await _scheduleIfEnabled(task);
  }

  Future<void> toggleTask(String taskId) async {
    final taskIndex = state.indexWhere((t) => t.uuid == taskId);
    if (taskIndex == -1) return;
    await setTaskCompleted(taskId, !state[taskIndex].isCompleted);
  }

  /// Sets completion explicitly (idempotent). Records/removes the
  /// [CompletionEvent] so analytics history survives rollover and deletion.
  Future<void> setTaskCompleted(String taskId, bool done, {int? priority}) async {
    final taskIndex = state.indexWhere((t) => t.uuid == taskId);
    if (taskIndex == -1) return;

    final change = applyCompletion(state[taskIndex], done, DateTime.now());
    var updatedTask = change.task;
    if (priority != null && priority != updatedTask.priority) {
      updatedTask = updatedTask.copyWith(priority: priority);
    }
    if (!change.changed && updatedTask.priority == state[taskIndex].priority) return;

    await _guardedWrite((db) async {
      await persistCompletion(db, CompletionChange(
        updatedTask,
        put: change.put,
        deleteEventId: change.deleteEventId,
      ));
    });

    // A completed task must not keep firing its old reminder.
    if (updatedTask.isCompleted) {
      await NotificationService.cancelTaskReminder(taskId);
    } else {
      await _scheduleIfEnabled(updatedTask);
    }

    await _loadTasks();
  }

  /// Links a task to a project (or clears the link when [projectId] is null).
  Future<void> updateTaskProject(String taskId, String? projectId) async {
    final taskIndex = state.indexWhere((t) => t.uuid == taskId);
    if (taskIndex == -1) return;
    final updated = state[taskIndex].copyWith(projectId: projectId, updatedAt: DateTime.now());
    await _guardedWrite((db) async {
      await db.tasks.put(updated);
    });
    await _loadTasks();
  }

  Future<void> deleteTask(String taskId) async {
    final hashId = taskId.hashCode;
    await _guardedWrite((db) async {
      await db.tasks.delete(hashId);
    });
    await NotificationService.cancelTaskReminder(taskId);
    await _loadTasks();
  }

  /// Generic task updater used by AI to modify any combination of task fields.
  Future<void> updateTask(String taskId, {
    String? title,
    String? notes,
    DateTime? dueDate,
    int? priority,
  }) async {
    final taskIndex = state.indexWhere((t) => t.uuid == taskId);
    if (taskIndex == -1) return;

    final task = state[taskIndex];
    DateTime? effectiveDueDate = dueDate ?? task.dueDate;
    if (effectiveDueDate != null && task.reminderAt != null && effectiveDueDate.isBefore(task.reminderAt!)) {
      effectiveDueDate = task.reminderAt!.add(const Duration(minutes: 30));
    }

    final updatedTask = task.copyWith(
      title: title ?? task.title,
      notes: notes ?? task.notes,
      dueDate: effectiveDueDate,
      priority: priority ?? task.priority,
      updatedAt: DateTime.now(),
    );

    await _guardedWrite((db) async {
      await db.tasks.put(updatedTask);
    });

    await NotificationService.cancelTaskReminder(taskId);
    await _scheduleIfEnabled(updatedTask);
    await _loadTasks();
  }

  Future<void> addSubtask(String taskId, String subtaskTitle) async {
    final taskIndex = state.indexWhere((t) => t.uuid == taskId);
    if (taskIndex == -1) return;

    final task = state[taskIndex];
    final subtasks = List<Subtask>.from(task.subtasks);
    subtasks.add(Subtask(
      uuid: const Uuid().v4(),
      title: subtaskTitle,
      isDone: false,
    ));

    final updatedTask = task.copyWith(
      subtasks: subtasks,
      updatedAt: DateTime.now(),
    );

    await _guardedWrite((db) async {
      await db.tasks.put(updatedTask);
    });

    await _loadTasks();
  }

  Future<void> toggleSubtask(String taskId, String subtaskId) async {
    final taskIndex = state.indexWhere((t) => t.uuid == taskId);
    if (taskIndex == -1) return;

    final task = state[taskIndex];
    final subtasks = task.subtasks.map((s) {
      if (s.uuid == subtaskId) {
        return s.copyWith(isDone: !s.isDone);
      }
      return s;
    }).toList();

    final updatedTask = task.copyWith(
      subtasks: subtasks,
      updatedAt: DateTime.now(),
    );

    await _guardedWrite((db) async {
      await db.tasks.put(updatedTask);
    });

    await _loadTasks();
  }

  Future<void> updateTaskStatusAndPriority(String taskId, bool isCompleted, int priority) async {
    await setTaskCompleted(taskId, isCompleted, priority: priority);
  }

  /// Updates (or clears, when null) a task's reminder, rescheduling accordingly.
  Future<void> updateTaskReminder(String taskId, DateTime? reminderAt) async {
    final taskIndex = state.indexWhere((t) => t.uuid == taskId);
    if (taskIndex == -1) return;

    final task = state[taskIndex];
    DateTime? updatedDueDate = task.dueDate;
    // If start time is moved past due date, slide due date forward to preserve logic
    if (reminderAt != null && updatedDueDate != null && reminderAt.isAfter(updatedDueDate)) {
      updatedDueDate = reminderAt.add(const Duration(minutes: 30));
    }

    final updatedTask = task.copyWith(
      reminderAt: reminderAt,
      dueDate: updatedDueDate,
      updatedAt: DateTime.now(),
    );

    await _guardedWrite((db) async {
      await db.tasks.put(updatedTask);
    });

    await NotificationService.cancelTaskReminder(taskId);
    await _scheduleIfEnabled(updatedTask);

    await _loadTasks();
  }

  /// Updates (or clears) a task's due date / completion deadline, rescheduling accordingly.
  Future<void> updateTaskDueDate(String taskId, DateTime? dueDate) async {
    final taskIndex = state.indexWhere((t) => t.uuid == taskId);
    if (taskIndex == -1) return;

    final task = state[taskIndex];
    DateTime? clampedDueDate = dueDate;
    // Completion target cannot precede start time
    if (clampedDueDate != null && task.reminderAt != null && clampedDueDate.isBefore(task.reminderAt!)) {
      clampedDueDate = task.reminderAt!.add(const Duration(minutes: 30));
    }

    final updatedTask = task.copyWith(
      dueDate: clampedDueDate,
      updatedAt: DateTime.now(),
    );

    await _guardedWrite((db) async {
      await db.tasks.put(updatedTask);
    });

    await NotificationService.cancelTaskReminder(taskId);
    await _scheduleIfEnabled(updatedTask);

    await _loadTasks();
  }

  /// Updates both start time (reminderAt) and completion deadline (dueDate).
  Future<void> updateTaskTiming(
    String taskId, {
    DateTime? startTime,
    DateTime? dueDate,
  }) async {
    final taskIndex = state.indexWhere((t) => t.uuid == taskId);
    if (taskIndex == -1) return;

    final task = state[taskIndex];
    DateTime? finalDue = dueDate;
    if (startTime != null && finalDue != null && finalDue.isBefore(startTime)) {
      finalDue = startTime.add(const Duration(minutes: 30));
    }

    final updatedTask = task.copyWith(
      reminderAt: startTime,
      dueDate: finalDue,
      updatedAt: DateTime.now(),
    );

    await _guardedWrite((db) async {
      await db.tasks.put(updatedTask);
    });

    await NotificationService.cancelTaskReminder(taskId);
    await _scheduleIfEnabled(updatedTask);

    await _loadTasks();
  }

  /// Updates a task's recurrence pattern (none, daily, weekly with days, monthly).
  Future<void> updateTaskRecurrence(String taskId, RecurrenceRule? recurrence) async {
    final taskIndex = state.indexWhere((t) => t.uuid == taskId);
    if (taskIndex == -1) return;

    final task = state[taskIndex];
    final updatedTask = task.copyWith(
      recurrence: recurrence,
      updatedAt: DateTime.now(),
    );

    await _guardedWrite((db) async {
      await db.tasks.put(updatedTask);
    });

    await _loadTasks();
  }

  Future<void> updateTaskWallpaper(String taskId, String path) async {
    final taskIndex = state.indexWhere((t) => t.uuid == taskId);
    if (taskIndex == -1) return;

    final task = state[taskIndex];
    final updatedTask = task.copyWith(
      wallpaperPath: path,
      updatedAt: DateTime.now(),
    );

    await _guardedWrite((db) async {
      await db.tasks.put(updatedTask);
    });

    await _loadTasks();
  }

  Future<void> updateTaskSound(String taskId, String? path) async {
    final taskIndex = state.indexWhere((t) => t.uuid == taskId);
    if (taskIndex == -1) return;

    final task = state[taskIndex];
    final updatedTask = task.copyWith(
      soundPath: path,
      updatedAt: DateTime.now(),
    );

    await _guardedWrite((db) async {
      await db.tasks.put(updatedTask);
    });

    await _scheduleIfEnabled(updatedTask);
    await _loadTasks();
  }

  Future<void> updateTaskWallpaperOffset(String taskId, double offsetY) async {
    final taskIndex = state.indexWhere((t) => t.uuid == taskId);
    if (taskIndex == -1) return;

    final task = state[taskIndex];
    final updatedTask = task.copyWith(
      wallpaperOffsetY: offsetY.clamp(-1.0, 1.0),
      updatedAt: DateTime.now(),
    );

    await _guardedWrite((db) async {
      await db.tasks.put(updatedTask);
    });

    await _loadTasks();
  }
}
