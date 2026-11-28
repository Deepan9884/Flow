import '../analytics/analytics_engine.dart';
import 'models/commit_event.dart';

enum ActivityLevel {
  active('Active'), // committed in the last 7 days
  idle('Idle'), // 8-30 days
  stale('Stale'), // over 30 days
  none('No commits');

  final String label;
  const ActivityLevel(this.label);
}

/// Commit-driven progress of one project.
class ProjectActivity {
  final int total, week, month;
  final double weeklyAverage; // average commits/week over the last 8 weeks
  final DateTime? lastCommit;
  final int streak, bestStreak;
  final List<int> spark; // last 14 days, oldest first
  final List<int> weekly; // last 12 weeks, oldest first
  final ActivityLevel level;

  const ProjectActivity({
    required this.total,
    required this.week,
    required this.month,
    required this.weeklyAverage,
    required this.lastCommit,
    required this.streak,
    required this.bestStreak,
    required this.spark,
    required this.weekly,
    required this.level,
  });

  /// How this week compares with the project's own recent pace.
  /// > 1 means busier than usual.
  double? get paceRatio => weeklyAverage <= 0 ? null : week / weeklyAverage;
}

ProjectActivity projectActivity(Iterable<CommitEvent> commits, DateTime now) {
  final today = dayOf(now);
  final list = commits.toList();
  DateTime daysAgo(int n) => DateTime(today.year, today.month, today.day - n);

  int countSince(DateTime from) => list.where((c) => !c.committedAt.isBefore(from)).length;

  final spark = List<int>.filled(14, 0);
  for (final c in list) {
    final diff = today.difference(dayOf(c.committedAt)).inDays;
    if (diff >= 0 && diff < 14) spark[13 - diff]++;
  }

  // 12 week buckets ending today, oldest first.
  final weekly = List<int>.filled(12, 0);
  for (final c in list) {
    final diff = today.difference(dayOf(c.committedAt)).inDays;
    if (diff >= 0 && diff < 84) weekly[11 - diff ~/ 7]++;
  }

  DateTime? last;
  for (final c in list) {
    if (last == null || c.committedAt.isAfter(last)) last = c.committedAt;
  }

  final days = {for (final c in list) dayOf(c.committedAt)};
  final s = streaks(days, now);

  final ActivityLevel level;
  if (last == null) {
    level = ActivityLevel.none;
  } else {
    final age = today.difference(dayOf(last)).inDays;
    level = age <= 6
        ? ActivityLevel.active
        : age <= 30
            ? ActivityLevel.idle
            : ActivityLevel.stale;
  }

  return ProjectActivity(
    total: list.length,
    week: countSince(daysAgo(6)),
    month: countSince(daysAgo(29)),
    // Prior 8 weeks, excluding the current one so "this week" isn't compared to itself.
    weeklyAverage: list
            .where((c) =>
                !c.committedAt.isBefore(daysAgo(7 * 8 + 6)) && c.committedAt.isBefore(daysAgo(6)))
            .length /
        8,
    lastCommit: last,
    streak: s.current,
    bestStreak: s.best,
    spark: spark,
    weekly: weekly,
    level: level,
  );
}

String timeAgo(DateTime d, DateTime now) {
  final diff = now.difference(d);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 30) return '${diff.inDays}d ago';
  if (diff.inDays < 365) return '${diff.inDays ~/ 30}mo ago';
  return '${diff.inDays ~/ 365}y ago';
}
