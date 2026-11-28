import 'package:flutter_test/flutter_test.dart';
import 'package:flow_todo/features/analytics/analytics_engine.dart';
import 'package:flow_todo/features/projects/models/commit_event.dart';
import 'package:flow_todo/features/tasks/models/completion_event.dart';
import 'package:flow_todo/features/tasks/models/task.dart';

final now = DateTime(2026, 11, 2, 12);

Task task(String id,
        {bool done = false, DateTime? due, int priority = 0, DateTime? created}) =>
    Task(
      uuid: id,
      title: id,
      priority: priority,
      isCompleted: done,
      dueDate: due,
      categoryIds: const [],
      subtasks: const [],
      createdAt: created ?? DateTime(2026, 10, 1),
      updatedAt: DateTime(2026, 10, 1),
    );

CompletionEvent comp(String id, DateTime at,
        {DateTime? due, List<String> cats = const []}) =>
    CompletionEvent(
      uuid: '$id@${at.microsecondsSinceEpoch}',
      taskUuid: id,
      title: id,
      completedAt: at,
      dueDate: due,
      categoryIds: cats,
    );

CommitEvent commit(String sha, DateTime at, {String project = 'p1'}) => CommitEvent(
    uuid: '$project@$sha', projectId: project, sha: sha, message: 'm', committedAt: at);

AnalyticsReport report(
        {List<Task> tasks = const [],
        List<CompletionEvent> comps = const [],
        List<CommitEvent> commits = const [],
        AnalyticsRange range = AnalyticsRange.d7}) =>
    buildReport(tasks: tasks, completions: comps, commits: commits, now: now, range: range);

void main() {
  test('empty data gives no activity and no insights', () {
    final r = report();
    expect(r.hasAnyActivity, isFalse);
    expect(r.insights, isEmpty);
    expect(r.onTimeRate, isNull);
    expect(r.taskStreak, 0);
  });

  test('snapshot overdue is time-aware and ignores completed tasks', () {
    final s = snapshotOf([
      task('a', due: now.subtract(const Duration(hours: 1))), // overdue
      task('b', due: now.add(const Duration(hours: 2))), // due today, not overdue
      task('c', done: true, due: now.subtract(const Duration(days: 3))),
      task('d'),
    ], now);
    expect(s.total, 4);
    expect(s.done, 1);
    expect(s.open, 3);
    expect(s.overdue, 1);
    expect(s.dueToday, 2);
  });

  test('streak counts back from today, or from yesterday if today is empty', () {
    final days = {DateTime(2026, 11, 1), DateTime(2026, 10, 31), DateTime(2026, 10, 30)};
    final s = streaks(days, now);
    expect(s.current, 3);
    expect(s.best, 3);
    final broken = streaks({DateTime(2026, 10, 20), DateTime(2026, 10, 21)}, now);
    expect(broken.current, 0);
    expect(broken.best, 2);
  });

  test('period comparison uses an equal-length previous window', () {
    final r = report(comps: [
      comp('a', DateTime(2026, 11, 1, 9)),
      comp('b', DateTime(2026, 11, 2, 9)),
      comp('c', DateTime(2026, 10, 26, 9)), // previous 7 days
    ]);
    expect(r.completed, 2);
    expect(r.prevCompleted, 1);
    expect(AnalyticsReport.delta(r.completed, r.prevCompleted), 1.0);
  });

  test('on-time rate needs at least 3 dated completions', () {
    final due = DateTime(2026, 11, 1, 18);
    final few = report(comps: [
      comp('a', DateTime(2026, 11, 1, 9), due: due),
      comp('b', DateTime(2026, 11, 1, 10), due: due),
    ]);
    expect(few.onTimeRate, isNull);
    final enough = report(comps: [
      comp('a', DateTime(2026, 11, 1, 9), due: due),
      comp('b', DateTime(2026, 11, 1, 10), due: due),
      comp('c', DateTime(2026, 11, 2, 9), due: due), // late
    ]);
    expect(enough.onTimeRate, closeTo(2 / 3, 1e-9));
  });

  test('category assignments sum to one per assignment, uncategorised once', () {
    final r = report(comps: [
      comp('a', DateTime(2026, 11, 1, 9), cats: ['x', 'y']),
      comp('b', DateTime(2026, 11, 1, 10)),
    ]);
    expect(r.categoryAssignments, {'x': 1, 'y': 1});
    expect(r.uncategorised, 1);
  });

  test('commits are bucketed per day and per project, with a streak', () {
    final r = report(commits: [
      commit('1', DateTime(2026, 11, 2, 9)),
      commit('2', DateTime(2026, 11, 2, 15)),
      commit('3', DateTime(2026, 11, 1, 9), project: 'p2'),
    ]);
    expect(r.commits, 3);
    expect(r.commitsByProject, {'p1': 2, 'p2': 1});
    expect(r.commitStreak, 2);
    expect(r.buckets.length, 7);
    expect(r.buckets.last.commits, 2);
    expect(r.activeCommitDays, 2);
  });

  test('history survives: events count even if the task no longer exists', () {
    final r = report(comps: [comp('deleted-task', DateTime(2026, 11, 2, 8))], tasks: const []);
    expect(r.completed, 1);
  });

  test('buckets: 90D weekly and 12M monthly', () {
    expect(report(range: AnalyticsRange.d90).weekly, isTrue);
    final y = report(range: AnalyticsRange.m12);
    expect(y.monthly, isTrue);
    expect(y.buckets.length, inInclusiveRange(12, 13));
  });

  test('peak-day insight only fires with enough data', () {
    final comps = [
      for (var i = 0; i < 6; i++) comp('t$i', DateTime(2026, 11, 2, 9 + i % 2)), // Mondays
    ];
    final r = report(comps: comps);
    expect(r.insights.any((s) => s.contains('Mondays')), isTrue);
  });
}
