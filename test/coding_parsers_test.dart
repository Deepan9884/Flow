import 'package:flutter_test/flutter_test.dart';
import 'package:flow_todo/features/coding/models/coding_stats.dart';
import 'package:flow_todo/features/coding/services/coding_platform_service.dart';

void main() {
  test('LeetCode calendar: epoch UTC days become yyyy-MM-dd', () {
    // 1767398400 = 2026-01-03T00:00:00Z, 1767484800 = 2026-01-04
    final cal = parseLeetCodeCalendar('{"1767398400": 3, "1767484800": 2, "1769299200": 0}');
    expect(cal['2026-01-03'], 3);
    expect(cal['2026-01-04'], 2);
    expect(cal.length, 2); // zero counts dropped
  });

  test('LeetCode calendar tolerates junk', () {
    expect(parseLeetCodeCalendar(null), isEmpty);
    expect(parseLeetCodeCalendar('not json'), isEmpty);
  });

  test('GitHub contributions: counts come from tooltips, level is the fallback', () {
    const html = '''
<td tabindex="0" data-ix="0" data-date="2025-11-02" id="contribution-day-component-0-0" data-level="1" class="ContributionCalendar-day"></td>
<td tabindex="0" data-ix="1" data-date="2025-11-09" id="contribution-day-component-0-1" data-level="2" class="ContributionCalendar-day"></td>
<td tabindex="0" data-ix="2" data-date="2025-11-10" id="contribution-day-component-0-2" data-level="0" class="ContributionCalendar-day"></td>
<td tabindex="0" data-ix="3" data-date="2025-11-11" id="contribution-day-component-0-3" data-level="3" class="ContributionCalendar-day"></td>
<tool-tip id="t1" for="contribution-day-component-0-0" class="sr-only">1 contribution on November 2nd.</tool-tip>
<tool-tip id="t2" for="contribution-day-component-0-1" class="sr-only">3 contributions on November 9th.</tool-tip>
<tool-tip id="t3" for="contribution-day-component-0-2" class="sr-only">No contributions on November 10th.</tool-tip>
''';
    final cal = parseGithubContributions(html);
    expect(cal['2025-11-02'], 1);
    expect(cal['2025-11-09'], 3);
    expect(cal.containsKey('2025-11-10'), isFalse); // "No contributions"
    expect(cal['2025-11-11'], 1); // no tooltip: level>0 means at least one
  });

  test('HackerRank history parses {date: count}', () {
    final cal = parseHackerRankHistory('{"2026-10-01": 3, "2026-10-02": 1, "bad": 5}');
    expect(cal, {'2026-10-01': 3, '2026-10-02': 1});
    expect(parseHackerRankHistory('[]'), isEmpty);
  });

  test('legacy file: fabricated values are dropped, real ones kept', () {
    final data = CodingProfileData.fromJson({
      'leetCode': {
        'platformId': 'leetcode', 'platformName': 'LeetCode', 'handle': 'me',
        'totalSolved': 120, 'easySolved': 60, 'mediumSolved': 50, 'hardSolved': 10,
        'rating': 350000, // global ranking stored as rating
        'streakDays': 7, 'badgeOrRank': 'Ready to sync',
      },
      'hackerRank': {
        'platformId': 'hackerrank', 'platformName': 'HackerRank', 'handle': 'me',
        'totalSolved': 10, 'easySolved': 6, 'mediumSolved': 3, 'hardSolved': 1,
        'rating': 1500, 'lastActiveDate': '2026-11-02T00:00:00.000',
      },
      'codeChef': {
        'platformId': 'codechef', 'platformName': 'CodeChef', 'handle': 'me',
        'totalSolved': 50, 'easySolved': 28, 'mediumSolved': 17, 'hardSolved': 5, 'rating': 1650,
      },
    });
    expect(data.leetCode.totalSolved, 120);
    expect(data.leetCode.hasDifficultySplit, isTrue); // LeetCode split is real
    expect(data.leetCode.rating, isNull); // was the global ranking
    expect(data.leetCode.badgeOrRank, isEmpty);
    expect(data.hackerRank.rating, isNull); // was a fixed 1500
    expect(data.hackerRank.lastActiveDate, isNull); // was always "now"
    expect(data.hackerRank.hasDifficultySplit, isFalse); // invented split
    expect(data.codeChef.rating, 1650); // real rating survives
    expect(data.codeChef.hasDifficultySplit, isFalse);
    expect(data.leetCode.handle, 'me'); // handles are kept
  });

  test('new files round-trip, including calendars, history and practice log', () {
    final original = CodingProfileData(
      leetCode: const PlatformStats(
          platformId: 'leetcode', platformName: 'LeetCode', handle: 'me', totalSolved: 5,
          activityCalendar: {'2026-11-01': 2}),
      github: const GithubActivity(handle: 'me', calendar: {'2026-11-02': 4}),
      practiceLog: [
        PracticeEntry(platformId: 'leetcode', title: 'Two Sum', difficulty: 'easy', at: DateTime(2026, 11, 2)),
      ],
      history: const {'2026-11-01': {'leetcode': 5}},
    );
    final back = CodingProfileData.fromJson(original.toJson());
    expect(back.leetCode.activityCalendar['2026-11-01'], 2);
    expect(back.github.calendar['2026-11-02'], 4);
    expect(back.practiceLog.single.title, 'Two Sum');
    expect(back.history['2026-11-01']!['leetcode'], 5);
  });

  test('combined calendar and streak use real days only', () {
    final data = CodingProfileData(
      leetCode: const PlatformStats(
          platformId: 'leetcode', platformName: 'LeetCode',
          activityCalendar: {'2026-11-01': 1, '2026-10-31': 2}),
      github: const GithubActivity(calendar: {'2026-11-02': 3}),
    );
    final now = DateTime(2026, 11, 2, 12);
    expect(data.calendar().length, 3);
    expect(data.streakAt(now).current, 3);
    expect(const CodingProfileData().streakAt(now).current, 0); // nothing invented
    expect(const CodingProfileData().isOverallActiveAt(now), isFalse);
  });

  test('solvedSince uses snapshots and is null before tracking began', () {
    final data = CodingProfileData(
      history: const {
        '2026-10-01': {'leetcode': 100, 'codechef': 40},
        '2026-11-01': {'leetcode': 110},
      },
    );
    final now = DateTime(2026, 11, 2);
    // 30 days ago = Oct 3 -> 140 (100+40); now -> 150 (110+40)
    expect(data.solvedSince(DateTime(2026, 10, 3), now), 10);
    expect(data.solvedSince(DateTime(2026, 9, 1), now), isNull);
  });
}
