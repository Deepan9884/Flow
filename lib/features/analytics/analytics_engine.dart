import '../projects/models/commit_event.dart';
import '../projects/models/focus_session.dart';
import '../tasks/models/completion_event.dart';
import '../tasks/models/task.dart';

enum AnalyticsRange {
  d7('7D', 7),
  d30('30D', 30),
  d90('90D', 90),
  m12('12M', 365);

  final String label;
  final int days;
  const AnalyticsRange(this.label, this.days);
}

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// Current counts of the task list. The single source for every
/// "open / done / overdue / due today" number in the app.
class TaskSnapshot {
  final int total, open, done, dueToday, overdue;
  const TaskSnapshot(this.total, this.open, this.done, this.dueToday, this.overdue);
  double get rate => total == 0 ? 0 : done / total;
}

TaskSnapshot snapshotOf(List<Task> tasks, DateTime now) {
  final today = dayOf(now);
  var done = 0, dueToday = 0, overdue = 0;
  for (final t in tasks) {
    if (t.isCompleted) {
      done++;
      continue;
    }
    final due = t.dueDate;
    if (due == null) continue;
    if (dayOf(due) == today) dueToday++;
    if (due.isBefore(now)) overdue++;
  }
  return TaskSnapshot(tasks.length, tasks.length - done, done, dueToday, overdue);
}

class Bucket {
  final DateTime start;
  final int completed, created, commits;
  const Bucket(this.start, this.completed, this.created, this.commits);
}

class AnalyticsReport {
  final AnalyticsRange range;
  final DateTime start, end;
  final List<Bucket> buckets;
  final bool monthly, weekly;

  final int completed, prevCompleted, created;
  final double? onTimeRate; // null when too few samples
  final int taskStreak, bestTaskStreak;

  final int commits, prevCommits;
  final int commitStreak, bestCommitStreak;
  final Map<String, int> commitsByProject;
  final int activeCommitDays;

  final int focusMinutes, prevFocusMinutes;

  final List<int> byWeekday; // Mon..Sun, completions in range
  final List<int> byHour; // 0..23

  final Map<String, int> categoryAssignments; // categoryId -> completions
  final int uncategorised;

  final List<int> openByPriority; // index = priority 0..3
  final List<int> overdueByPriority;
  final List<Task> overdueTasks;
  final List<Task> dueSoon;

  final Map<DateTime, int> completionsByDay; // all time, for the heatmap
  final Map<DateTime, int> commitsByDay;

  final List<String> insights;

  const AnalyticsReport({
    required this.range,
    required this.start,
    required this.end,
    required this.buckets,
    required this.monthly,
    required this.weekly,
    required this.completed,
    required this.prevCompleted,
    required this.created,
    required this.onTimeRate,
    required this.taskStreak,
    required this.bestTaskStreak,
    required this.commits,
    required this.prevCommits,
    required this.commitStreak,
    required this.bestCommitStreak,
    required this.commitsByProject,
    required this.activeCommitDays,
    required this.focusMinutes,
    required this.prevFocusMinutes,
    required this.byWeekday,
    required this.byHour,
    required this.categoryAssignments,
    required this.uncategorised,
    required this.openByPriority,
    required this.overdueByPriority,
    required this.overdueTasks,
    required this.dueSoon,
    required this.completionsByDay,
    required this.commitsByDay,
    required this.insights,
  });

  bool get hasAnyActivity => completed > 0 || commits > 0 || created > 0;

  /// Fractional change vs previous period, null when there is no baseline.
  static double? delta(int now, int prev) => prev == 0 ? null : (now - prev) / prev;
}

/// Longest and current run of consecutive days present in [days].
({int current, int best}) streaks(Set<DateTime> days, DateTime now) {
  if (days.isEmpty) return (current: 0, best: 0);
  final sorted = days.toList()..sort();
  var best = 1, run = 1;
  for (var i = 1; i < sorted.length; i++) {
    run = sorted[i].difference(sorted[i - 1]).inDays == 1 ? run + 1 : 1;
    if (run > best) best = run;
  }
  // Current streak counts back from today, or from yesterday if today is empty.
  var cursor = dayOf(now);
  if (!days.contains(cursor)) cursor = cursor.subtract(const Duration(days: 1));
  var current = 0;
  while (days.contains(cursor)) {
    current++;
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }
  return (current: current, best: best);
}

AnalyticsReport buildReport({
  required List<Task> tasks,
  required List<CompletionEvent> completions,
  required List<CommitEvent> commits,
  List<FocusSession> focus = const [],
  required DateTime now,
  required AnalyticsRange range,
}) {
  final today = dayOf(now);
  final start = DateTime(today.year, today.month, today.day - (range.days - 1));
  final prevStart = DateTime(start.year, start.month, start.day - range.days);
  final endExclusive = DateTime(today.year, today.month, today.day + 1);

  bool inRange(DateTime d) => !d.isBefore(start) && d.isBefore(endExclusive);
  bool inPrev(DateTime d) => !d.isBefore(prevStart) && d.isBefore(start);

  final cur = completions.where((e) => inRange(e.completedAt)).toList();
  final prevCompleted = completions.where((e) => inPrev(e.completedAt)).length;
  final created = tasks.where((t) => inRange(t.createdAt)).length;

  final curCommits = commits.where((c) => inRange(c.committedAt)).toList();
  final prevCommits = commits.where((c) => inPrev(c.committedAt)).length;

  final weekly = range == AnalyticsRange.d90;
  final monthly = range == AnalyticsRange.m12;

  // Buckets
  DateTime bucketStart(DateTime d) {
    final day = dayOf(d);
    if (monthly) return DateTime(day.year, day.month);
    if (weekly) return day.subtract(Duration(days: day.weekday - 1));
    return day;
  }

  final bucketKeys = <DateTime>[];
  var cursor = bucketStart(start);
  final lastKey = bucketStart(today);
  while (!cursor.isAfter(lastKey)) {
    bucketKeys.add(cursor);
    cursor = monthly
        ? DateTime(cursor.year, cursor.month + 1)
        : DateTime(cursor.year, cursor.month, cursor.day + (weekly ? 7 : 1));
  }
  final done = {for (final k in bucketKeys) k: 0};
  final made = {for (final k in bucketKeys) k: 0};
  final comm = {for (final k in bucketKeys) k: 0};
  for (final e in cur) {
    final k = bucketStart(e.completedAt);
    if (done.containsKey(k)) done[k] = done[k]! + 1;
  }
  for (final t in tasks.where((t) => inRange(t.createdAt))) {
    final k = bucketStart(t.createdAt);
    if (made.containsKey(k)) made[k] = made[k]! + 1;
  }
  for (final c in curCommits) {
    final k = bucketStart(c.committedAt);
    if (comm.containsKey(k)) comm[k] = comm[k]! + 1;
  }
  final buckets = [for (final k in bucketKeys) Bucket(k, done[k]!, made[k]!, comm[k]!)];

  // On-time rate
  final withDue = cur.where((e) => e.dueDate != null).toList();
  final onTime = withDue.length < 3
      ? null
      : withDue.where((e) => !e.completedAt.isAfter(e.dueDate!)).length / withDue.length;

  // Streaks over all-time data
  final completionDays = {for (final e in completions) dayOf(e.completedAt)};
  final commitDays = {for (final c in commits) dayOf(c.committedAt)};
  final ts = streaks(completionDays, now);
  final cs = streaks(commitDays, now);

  // Rhythm
  final byWeekday = List<int>.filled(7, 0);
  final byHour = List<int>.filled(24, 0);
  for (final e in cur) {
    byWeekday[e.completedAt.weekday - 1]++;
    byHour[e.completedAt.hour]++;
  }

  // Categories: counted per assignment so shares sum to 100%.
  final cats = <String, int>{};
  var uncategorised = 0;
  for (final e in cur) {
    if (e.categoryIds.isEmpty) {
      uncategorised++;
    } else {
      for (final id in e.categoryIds) {
        cats[id] = (cats[id] ?? 0) + 1;
      }
    }
  }

  // Open work
  final open = tasks.where((t) => !t.isCompleted).toList();
  final openByPriority = List<int>.filled(4, 0);
  final overdueByPriority = List<int>.filled(4, 0);
  final overdue = <Task>[];
  final soon = <Task>[];
  final in48h = now.add(const Duration(hours: 48));
  for (final t in open) {
    final p = t.priority.clamp(0, 3);
    openByPriority[p]++;
    final due = t.dueDate;
    if (due == null) continue;
    if (due.isBefore(now)) {
      overdueByPriority[p]++;
      overdue.add(t);
    } else if (due.isBefore(in48h)) {
      soon.add(t);
    }
  }
  overdue.sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
  soon.sort((a, b) => a.dueDate!.compareTo(b.dueDate!));

  int focusMin(bool Function(DateTime) f) => focus
      .where((s) => f(s.startedAt))
      .fold<int>(0, (a, s) => a + ((s.durationSeconds ?? 0) ~/ 60));

  final byProject = <String, int>{};
  for (final c in curCommits) {
    byProject[c.projectId] = (byProject[c.projectId] ?? 0) + 1;
  }

  final completionsByDay = <DateTime, int>{};
  for (final e in completions) {
    final d = dayOf(e.completedAt);
    completionsByDay[d] = (completionsByDay[d] ?? 0) + 1;
  }
  final commitsByDay = <DateTime, int>{};
  for (final c in commits) {
    final d = dayOf(c.committedAt);
    commitsByDay[d] = (commitsByDay[d] ?? 0) + 1;
  }

  final report = AnalyticsReport(
    range: range,
    start: start,
    end: today,
    buckets: buckets,
    monthly: monthly,
    weekly: weekly,
    completed: cur.length,
    prevCompleted: prevCompleted,
    created: created,
    onTimeRate: onTime,
    taskStreak: ts.current,
    bestTaskStreak: ts.best,
    commits: curCommits.length,
    prevCommits: prevCommits,
    commitStreak: cs.current,
    bestCommitStreak: cs.best,
    commitsByProject: byProject,
    activeCommitDays: curCommits.map((c) => dayOf(c.committedAt)).toSet().length,
    focusMinutes: focusMin(inRange),
    prevFocusMinutes: focusMin(inPrev),
    byWeekday: byWeekday,
    byHour: byHour,
    categoryAssignments: cats,
    uncategorised: uncategorised,
    openByPriority: openByPriority,
    overdueByPriority: overdueByPriority,
    overdueTasks: overdue,
    dueSoon: soon,
    completionsByDay: completionsByDay,
    commitsByDay: commitsByDay,
    insights: const [],
  );
  return _withInsights(report);
}

const _weekdayNames = ['Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', 'Fridays', 'Saturdays', 'Sundays'];

/// Rule-based insights. Each rule only fires with enough data; nothing is
/// invented when there is little to say.
AnalyticsReport _withInsights(AnalyticsReport r) {
  final out = <String>[];

  if (r.completed >= 5) {
    final maxDay = r.byWeekday.reduce((a, b) => a > b ? a : b);
    if (maxDay >= 3 && maxDay / r.completed >= 0.25) {
      out.add('You finish the most tasks on ${_weekdayNames[r.byWeekday.indexOf(maxDay)]}.');
    }
    final maxHour = r.byHour.reduce((a, b) => a > b ? a : b);
    if (maxHour >= 3) {
      final h = r.byHour.indexOf(maxHour);
      out.add('Your peak hour for finishing tasks is around ${_hourLabel(h)}.');
    }
  }

  final d = AnalyticsReport.delta(r.completed, r.prevCompleted);
  if (d != null && r.prevCompleted >= 3 && d.abs() >= 0.15) {
    out.add(d > 0
        ? 'You completed ${(d * 100).round()}% more tasks than the previous ${r.range.label}.'
        : 'Completions are down ${(-d * 100).round()}% versus the previous ${r.range.label}.');
  }

  if (r.onTimeRate != null) {
    final pct = (r.onTimeRate! * 100).round();
    if (pct >= 85) out.add('$pct% of your dated tasks were finished on time.');
    if (pct < 60) out.add('Only $pct% of dated tasks were finished by their due date.');
  }

  if (r.taskStreak >= 3) out.add('${r.taskStreak}-day task streak. Keep it going!');
  if (r.commitStreak >= 3) out.add('${r.commitStreak}-day commit streak.');

  final cd = AnalyticsReport.delta(r.commits, r.prevCommits);
  if (cd != null && r.prevCommits >= 3 && cd.abs() >= 0.25) {
    out.add(cd > 0
        ? 'Commits are up ${(cd * 100).round()}% versus the previous ${r.range.label}.'
        : 'Commits are down ${(-cd * 100).round()}% versus the previous ${r.range.label}.');
  }

  if (r.overdueTasks.length >= 3) {
    out.add('${r.overdueTasks.length} tasks are overdue. Worth a quick triage.');
  }

  return AnalyticsReport(
    range: r.range,
    start: r.start,
    end: r.end,
    buckets: r.buckets,
    monthly: r.monthly,
    weekly: r.weekly,
    completed: r.completed,
    prevCompleted: r.prevCompleted,
    created: r.created,
    onTimeRate: r.onTimeRate,
    taskStreak: r.taskStreak,
    bestTaskStreak: r.bestTaskStreak,
    commits: r.commits,
    prevCommits: r.prevCommits,
    commitStreak: r.commitStreak,
    bestCommitStreak: r.bestCommitStreak,
    commitsByProject: r.commitsByProject,
    activeCommitDays: r.activeCommitDays,
    focusMinutes: r.focusMinutes,
    prevFocusMinutes: r.prevFocusMinutes,
    byWeekday: r.byWeekday,
    byHour: r.byHour,
    categoryAssignments: r.categoryAssignments,
    uncategorised: r.uncategorised,
    openByPriority: r.openByPriority,
    overdueByPriority: r.overdueByPriority,
    overdueTasks: r.overdueTasks,
    dueSoon: r.dueSoon,
    completionsByDay: r.completionsByDay,
    commitsByDay: r.commitsByDay,
    insights: out,
  );
}

String _hourLabel(int h) {
  final suffix = h >= 12 ? 'pm' : 'am';
  final hh = h % 12 == 0 ? 12 : h % 12;
  return '$hh$suffix';
}
