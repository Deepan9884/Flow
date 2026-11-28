import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:isar/isar.dart';
import '../../core/db/app_database.dart';
import '../projects/providers/focus_provider.dart';
import '../projects/providers/project_provider.dart';
import '../tasks/models/completion_event.dart';
import '../tasks/providers/task_provider.dart';
import 'analytics_engine.dart';

/// Single source for open/done/overdue/due-today counts across the app.
final taskSnapshotProvider = Provider<TaskSnapshot>((ref) {
  return snapshotOf(ref.watch(taskListProvider), DateTime.now());
});

final analyticsRangeProvider = StateProvider<AnalyticsRange>((ref) => AnalyticsRange.d30);

/// Completion history. Re-reads whenever the task list changes.
final completionLogProvider = FutureProvider<List<CompletionEvent>>((ref) async {
  ref.watch(taskListProvider);
  final db = AppDatabase.instanceOrNull;
  if (db == null) return const [];
  return db.completionEvents.where().findAll();
});

final analyticsReportProvider = Provider<AnalyticsReport>((ref) {
  final range = ref.watch(analyticsRangeProvider);
  return buildReport(
    tasks: ref.watch(taskListProvider),
    completions: ref.watch(completionLogProvider).valueOrNull ?? const [],
    commits: ref.watch(commitLogProvider),
    focus: ref.watch(focusSessionsProvider).valueOrNull ?? const [],
    now: DateTime.now(),
    range: range,
  );
});
