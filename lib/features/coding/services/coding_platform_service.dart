import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/coding_stats.dart';

// ───────────────────────── pure parsers (unit-tested) ─────────────────────────

/// LeetCode `submissionCalendar`: a JSON *string* of {"epochSeconds": count}
/// where each epoch is a UTC midnight. Returns yyyy-MM-dd -> count.
Map<String, int> parseLeetCodeCalendar(String? raw) {
  final out = <String, int>{};
  if (raw == null || raw.isEmpty) return out;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      decoded.forEach((k, v) {
        final secs = int.tryParse(k.toString());
        final n = v is num ? v.toInt() : int.tryParse(v.toString());
        if (secs == null || n == null || n <= 0) return;
        final d = DateTime.fromMillisecondsSinceEpoch(secs * 1000, isUtc: true);
        final key = dayKey(DateTime(d.year, d.month, d.day));
        out[key] = (out[key] ?? 0) + n;
      });
    }
  } catch (_) {}
  return out;
}

/// GitHub's public contributions page. Each day is a `<td data-date id>` and
/// its count lives in a `<tool-tip for=id>` ("3 contributions on …").
Map<String, int> parseGithubContributions(String html) {
  final tips = <String, int>{};
  for (final m in RegExp(r'<tool-tip[^>]*\sfor="([^"]+)"[^>]*>\s*([^<]*?)\s*</tool-tip>').allMatches(html)) {
    final text = m.group(2) ?? '';
    final n = RegExp(r'^(\d+)\s+contribution').firstMatch(text);
    tips[m.group(1)!] = n == null ? 0 : int.parse(n.group(1)!);
  }
  final out = <String, int>{};
  for (final m in RegExp(r'<td\b[^>]*ContributionCalendar-day[^>]*>').allMatches(html)) {
    final tag = m.group(0)!;
    final date = RegExp(r'data-date="(\d{4}-\d{2}-\d{2})"').firstMatch(tag)?.group(1);
    if (date == null) continue;
    final id = RegExp(r'\sid="([^"]+)"').firstMatch(tag)?.group(1);
    final level = int.tryParse(RegExp(r'data-level="(\d)"').firstMatch(tag)?.group(1) ?? '') ?? 0;
    // Prefer the exact tooltip count; fall back to "at least 1" from the level.
    final n = (id != null && tips.containsKey(id)) ? tips[id]! : (level > 0 ? 1 : 0);
    if (n > 0) out[date] = n;
  }
  return out;
}

/// HackerRank `submission_histories`: {"2026-10-01": 3, ...}.
Map<String, int> parseHackerRankHistory(String body) {
  final out = <String, int>{};
  try {
    final decoded = jsonDecode(body);
    if (decoded is Map) {
      decoded.forEach((k, v) {
        final n = v is num ? v.toInt() : int.tryParse(v.toString());
        if (k is String && parseDayKey(k) != null && n != null && n > 0) out[k] = n;
      });
    }
  } catch (_) {}
  return out;
}

DateTime? latestDay(Map<String, int> calendar) {
  DateTime? best;
  for (final k in calendar.keys) {
    final d = parseDayKey(k);
    if (d != null && (best == null || d.isAfter(best))) best = d;
  }
  return best;
}

// ───────────────────────── network ─────────────────────────

class CodingPlatformService {
  static const _ua =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';

  static Future<({int status, String body})> _request(
    String method,
    String url, {
    Map<String, String> headers = const {},
    String? body,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = method == 'POST'
          ? await client.postUrl(Uri.parse(url))
          : await client.getUrl(Uri.parse(url));
      req.headers.set('User-Agent', _ua);
      headers.forEach(req.headers.set);
      if (body != null) req.add(utf8.encode(body));
      final res = await req.close().timeout(const Duration(seconds: 25));
      final text = await res.transform(utf8.decoder).join();
      return (status: res.statusCode, body: text);
    } finally {
      client.close(force: true);
    }
  }

  static Map<String, dynamic> _fail(String platform, Object e) {
    if (e is SocketException) {
      return {'success': false, 'error': 'No internet connection.'};
    }
    debugPrint('Error fetching $platform data: $e');
    return {'success': false, 'error': 'Failed to fetch $platform: $e'};
  }

  /// LeetCode via its public GraphQL API: solved counts, contest rating and the
  /// real submission calendar.
  static Future<Map<String, dynamic>> fetchLeetCode(String username) async {
    final handle = username.trim();
    if (handle.isEmpty) return {'success': false, 'error': 'LeetCode username cannot be empty'};
    try {
      const query = r'''
        query getUserData($username: String!) {
          matchedUser(username: $username) {
            profile { ranking }
            submitStatsGlobal { acSubmissionNum { difficulty count } }
            userCalendar { submissionCalendar }
          }
          userContestRanking(username: $username) { rating badge { name } }
          recentAcSubmissionList(username: $username, limit: 8) { title timestamp }
        }
      ''';
      final res = await _request(
        'POST',
        'https://leetcode.com/graphql',
        headers: {'Content-Type': 'application/json', 'Referer': 'https://leetcode.com'},
        body: jsonEncode({'query': query, 'variables': {'username': handle}}),
      );
      if (res.status != 200) {
        return {'success': false, 'error': 'LeetCode returned status ${res.status}'};
      }
      final data = (jsonDecode(res.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>?;
      final user = data?['matchedUser'] as Map<String, dynamic>?;
      if (user == null) return {'success': false, 'error': 'LeetCode user "$handle" not found'};

      int total = 0, easy = 0, medium = 0, hard = 0;
      final ac = (user['submitStatsGlobal'] as Map<String, dynamic>?)?['acSubmissionNum'] as List<dynamic>?;
      for (final item in ac ?? const []) {
        if (item is! Map<String, dynamic>) continue;
        final count = (item['count'] as num?)?.toInt() ?? 0;
        switch ((item['difficulty'] as String? ?? '').toLowerCase()) {
          case 'all':
            total = count;
          case 'easy':
            easy = count;
          case 'medium':
            medium = count;
          case 'hard':
            hard = count;
        }
      }

      final ranking = ((user['profile'] as Map<String, dynamic>?)?['ranking'] as num?)?.toInt();
      final contest = data?['userContestRanking'] as Map<String, dynamic>?;
      final rating = (contest?['rating'] as num?)?.round();
      final contestBadge = (contest?['badge'] as Map<String, dynamic>?)?['name'] as String?;
      final badge = rating != null && contestBadge != null
          ? '$contestBadge · Rating $rating'
          : rating != null
              ? 'Contest rating $rating'
              : (ranking != null && ranking > 0 ? 'Global rank #$ranking' : '');

      final calendar = parseLeetCodeCalendar(
          (user['userCalendar'] as Map<String, dynamic>?)?['submissionCalendar'] as String?);

      final recent = <String>[];
      DateTime? lastActive;
      for (final r in (data?['recentAcSubmissionList'] as List<dynamic>?) ?? const []) {
        if (r is! Map<String, dynamic>) continue;
        final title = r['title'] as String?;
        if (title != null && title.isNotEmpty) recent.add(title);
        final secs = int.tryParse('${r['timestamp']}');
        if (secs != null) {
          final t = DateTime.fromMillisecondsSinceEpoch(secs * 1000);
          if (lastActive == null || t.isAfter(lastActive)) lastActive = t;
        }
      }
      lastActive ??= latestDay(calendar);

      return {
        'success': true,
        'stats': PlatformStats(
          platformId: 'leetcode',
          platformName: 'LeetCode',
          handle: handle,
          totalSolved: total,
          easySolved: easy,
          mediumSolved: medium,
          hardSolved: hard,
          rating: rating, // contest rating only; never the global ranking
          badgeOrRank: badge,
          lastActiveDate: lastActive,
          lastSyncedAt: DateTime.now(),
          recentProblems: recent,
          activityCalendar: calendar,
        ),
      };
    } catch (e) {
      return _fail('LeetCode', e);
    }
  }

  /// CodeChef has no public API, so this scrapes the profile page. Only what
  /// is really on the page is returned; there is no difficulty split or
  /// activity calendar.
  static Future<Map<String, dynamic>> fetchCodeChef(String username) async {
    final handle = username.trim();
    if (handle.isEmpty) return {'success': false, 'error': 'CodeChef username cannot be empty'};
    try {
      final res = await _request('GET', 'https://www.codechef.com/users/$handle');
      if (res.status != 200) {
        return {'success': false, 'error': 'CodeChef profile not found (HTTP ${res.status})'};
      }
      final html = res.body;
      if (html.contains('Could not find user') || html.contains('User does not exist')) {
        return {'success': false, 'error': 'CodeChef user "$handle" does not exist'};
      }

      var total = 0;
      final t = RegExp(r'Total Problems Solved:\s*([0-9]+)', caseSensitive: false).firstMatch(html) ??
          RegExp(r'Fully Solved\s*\(([0-9]+)\)').firstMatch(html);
      if (t != null) total = int.tryParse(t.group(1)!) ?? 0;

      int? rating;
      final recent = <String>[];
      final script = RegExp(r'var\s+all_rating\s*=\s*(\[[^;]+\]);').firstMatch(html);
      if (script != null) {
        try {
          final list = jsonDecode(script.group(1)!);
          if (list is List && list.isNotEmpty) {
            final latest = list.last as Map<String, dynamic>;
            rating = int.tryParse('${latest['rating']}');
            final name = latest['name'] as String?;
            if (name != null) recent.add(latest['rank'] != null ? '$name (Rank #${latest['rank']})' : name);
          }
        } catch (_) {}
      }
      rating ??= int.tryParse(RegExp(r'class="rating-number">([0-9]+)<').firstMatch(html)?.group(1) ?? '');
      if (rating == 0) rating = null;

      String badge = '';
      if (rating != null) {
        final r = rating;
        final stars = r >= 2500 ? '7★' : r >= 2200 ? '6★' : r >= 2000 ? '5★' : r >= 1800 ? '4★' : r >= 1600 ? '3★' : r >= 1400 ? '2★' : '1★';
        badge = '$stars · Rating $r';
      }

      return {
        'success': true,
        'stats': PlatformStats(
          platformId: 'codechef',
          platformName: 'CodeChef',
          handle: handle,
          totalSolved: total,
          rating: rating,
          badgeOrRank: badge,
          lastSyncedAt: DateTime.now(),
          recentProblems: recent,
        ),
      };
    } catch (e) {
      return _fail('CodeChef', e);
    }
  }

  /// HackerRank via its public REST endpoints (submission calendar + badges).
  static Future<Map<String, dynamic>> fetchHackerRank(String username) async {
    final handle = username.trim();
    if (handle.isEmpty) return {'success': false, 'error': 'HackerRank username cannot be empty'};
    try {
      final hist = await _request('GET', 'https://www.hackerrank.com/rest/hackers/$handle/submission_histories');
      if (hist.status == 404) {
        return {'success': false, 'error': 'HackerRank user "$handle" not found'};
      }
      if (hist.status != 200) {
        return {'success': false, 'error': 'HackerRank returned status ${hist.status}'};
      }
      final calendar = parseHackerRankHistory(hist.body);

      var solved = 0;
      final badges = <String>[];
      try {
        final b = await _request('GET', 'https://www.hackerrank.com/rest/hackers/$handle/badges');
        if (b.status == 200) {
          final models = (jsonDecode(b.body) as Map<String, dynamic>)['models'] as List<dynamic>? ?? const [];
          for (final m in models) {
            if (m is! Map<String, dynamic>) continue;
            solved += (m['solved'] as num?)?.toInt() ?? 0;
            final name = m['badge_name'] as String?;
            final stars = (m['stars'] as num?)?.toInt() ?? 0;
            if (name != null && stars > 0) badges.add('$name $stars★');
          }
        }
      } catch (_) {}

      return {
        'success': true,
        'stats': PlatformStats(
          platformId: 'hackerrank',
          platformName: 'HackerRank',
          handle: handle,
          totalSolved: solved,
          badgeOrRank: badges.take(2).join(' · '),
          lastActiveDate: latestDay(calendar),
          lastSyncedAt: DateTime.now(),
          activityCalendar: calendar,
        ),
      };
    } catch (e) {
      return _fail('HackerRank', e);
    }
  }

  /// GitHub's public contribution graph (last ~12 months).
  static Future<Map<String, dynamic>> fetchGithubContributions(String username) async {
    final handle = username.trim();
    if (handle.isEmpty) return {'success': false, 'error': 'GitHub username cannot be empty'};
    try {
      final res = await _request('GET', 'https://github.com/users/${Uri.encodeComponent(handle)}/contributions');
      if (res.status == 404) return {'success': false, 'error': 'GitHub user "$handle" not found'};
      if (res.status != 200) return {'success': false, 'error': 'GitHub returned status ${res.status}'};
      final cal = parseGithubContributions(res.body);
      return {
        'success': true,
        'github': GithubActivity(handle: handle, calendar: cal, lastSyncedAt: DateTime.now()),
      };
    } catch (e) {
      return _fail('GitHub', e);
    }
  }
}
