import 'package:flutter_test/flutter_test.dart';
import 'package:flow_todo/features/projects/models/commit_event.dart';
import 'package:flow_todo/features/projects/project_activity.dart';

final now = DateTime(2026, 11, 2, 12);

CommitEvent c(String sha, DateTime at) =>
    CommitEvent(uuid: 'p@$sha', projectId: 'p', sha: sha, message: 'm', committedAt: at);

void main() {
  test('no commits means level none and zero counts', () {
    final a = projectActivity(const [], now);
    expect(a.level, ActivityLevel.none);
    expect(a.total, 0);
    expect(a.paceRatio, isNull);
  });

  test('recent commit is active; 10 days is idle; 60 days is stale', () {
    expect(projectActivity([c('a', DateTime(2026, 11, 1))], now).level, ActivityLevel.active);
    expect(projectActivity([c('a', DateTime(2026, 10, 23))], now).level, ActivityLevel.idle);
    expect(projectActivity([c('a', DateTime(2026, 9, 1))], now).level, ActivityLevel.stale);
  });

  test('week and month windows, spark and streak', () {
    final a = projectActivity([
      c('1', DateTime(2026, 11, 2, 9)),
      c('2', DateTime(2026, 11, 1, 9)),
      c('3', DateTime(2026, 10, 20, 9)), // within 30 days, outside 7
    ], now);
    expect(a.total, 3);
    expect(a.week, 2);
    expect(a.month, 3);
    expect(a.streak, 2);
    expect(a.spark.last, 1); // today
    expect(a.spark[12], 1); // yesterday
    expect(a.weekly.last, 2);
  });

  test('pace ratio compares this week with the prior 8-week average', () {
    final prior = [
      for (var i = 0; i < 8; i++) c('p$i', DateTime(2026, 10, 20).subtract(Duration(days: i * 6))),
    ]; // 8 commits across the prior weeks => avg 1/week
    final thisWeek = [c('a', DateTime(2026, 11, 2, 9)), c('b', DateTime(2026, 11, 1, 9))];
    final a = projectActivity([...prior, ...thisWeek], now);
    expect(a.week, 2);
    expect(a.weeklyAverage, greaterThan(0));
    expect(a.paceRatio, isNotNull);
  });

  test('timeAgo formats ranges', () {
    expect(timeAgo(now.subtract(const Duration(seconds: 20)), now), 'just now');
    expect(timeAgo(now.subtract(const Duration(minutes: 5)), now), '5m ago');
    expect(timeAgo(now.subtract(const Duration(hours: 3)), now), '3h ago');
    expect(timeAgo(now.subtract(const Duration(days: 4)), now), '4d ago');
  });
}
