import '../../analytics/analytics_engine.dart';

/// Schema 2 stops inventing numbers: anything a platform does not report is
/// null ("—" in the UI) instead of a made-up value.
const int codingSchemaVersion = 2;

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? parseDayKey(String s) {
  final p = s.split('-');
  if (p.length != 3) return null;
  final y = int.tryParse(p[0]), m = int.tryParse(p[1]), d = int.tryParse(p[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

int? _int(dynamic v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);

Map<String, int> _calendar(dynamic v) {
  final out = <String, int>{};
  if (v is Map) {
    v.forEach((k, val) {
      final n = _int(val);
      if (k is String && n != null && n > 0) out[k] = n;
    });
  }
  return out;
}

class PlatformStats {
  final String platformId; // 'leetcode', 'codechef', 'hackerrank'
  final String platformName;
  final String handle;
  final int totalSolved;
  final int? easySolved, mediumSolved, hardSolved;
  final int? rating;
  final String badgeOrRank;
  final DateTime? lastActiveDate;
  final DateTime? lastSyncedAt;
  final List<String> recentProblems;
  final Map<String, int> activityCalendar; // yyyy-MM-dd -> submissions

  const PlatformStats({
    required this.platformId,
    required this.platformName,
    this.handle = '',
    this.totalSolved = 0,
    this.easySolved,
    this.mediumSolved,
    this.hardSolved,
    this.rating,
    this.badgeOrRank = '',
    this.lastActiveDate,
    this.lastSyncedAt,
    this.recentProblems = const [],
    this.activityCalendar = const {},
  });

  bool get hasHandle => handle.trim().isNotEmpty;
  bool get hasDifficultySplit => easySolved != null && mediumSolved != null && hardSolved != null;
  bool get hasData => lastSyncedAt != null;

  /// Active = a real submission in the last 7 days (never "now" by default).
  bool isActiveAt(DateTime now) =>
      lastActiveDate != null && now.difference(lastActiveDate!).inDays <= 7;
  bool get isActive => isActiveAt(DateTime.now());

  /// Streak computed from the real calendar; null when the platform gives none.
  int? streakAt(DateTime now) {
    if (activityCalendar.isEmpty) return null;
    final days = {for (final k in activityCalendar.keys) if (parseDayKey(k) != null) parseDayKey(k)!};
    return streaks(days, now).current;
  }

  Map<String, dynamic> toJson() => {
        'platformId': platformId,
        'platformName': platformName,
        'handle': handle,
        'totalSolved': totalSolved,
        'easySolved': easySolved,
        'mediumSolved': mediumSolved,
        'hardSolved': hardSolved,
        'rating': rating,
        'badgeOrRank': badgeOrRank,
        'lastActiveDate': lastActiveDate?.toIso8601String(),
        'lastSyncedAt': lastSyncedAt?.toIso8601String(),
        'recentProblems': recentProblems,
        'activityCalendar': activityCalendar,
      };

  /// [legacy] = file written before schema 2: drop the values older versions
  /// fabricated (fixed streaks, 1500 rating, invented difficulty splits).
  factory PlatformStats.fromJson(Map<String, dynamic> json, {bool legacy = false}) {
    final id = json['platformId'] as String? ?? 'leetcode';
    var rating = _int(json['rating']);
    int? easy = _int(json['easySolved']), med = _int(json['mediumSolved']), hard = _int(json['hardSolved']);
    DateTime? lastActive = json['lastActiveDate'] != null ? DateTime.tryParse(json['lastActiveDate'] as String) : null;
    if (legacy) {
      if (id == 'hackerrank') {
        rating = null; // was a fixed 1500
        lastActive = null; // was always "now"
      }
      if (id == 'leetcode' && rating != null && rating > 4000) rating = null; // was global ranking
      if (id != 'leetcode') {
        easy = med = hard = null; // were invented splits
      }
      if ((rating ?? 0) == 0) rating = null;
    }
    return PlatformStats(
      platformId: id,
      platformName: json['platformName'] as String? ?? 'LeetCode',
      handle: json['handle'] as String? ?? '',
      totalSolved: _int(json['totalSolved']) ?? 0,
      easySolved: easy,
      mediumSolved: med,
      hardSolved: hard,
      rating: rating,
      badgeOrRank: legacy && (json['badgeOrRank'] as String? ?? '') == 'Ready to sync'
          ? ''
          : json['badgeOrRank'] as String? ?? '',
      lastActiveDate: lastActive,
      lastSyncedAt: json['lastSyncedAt'] != null ? DateTime.tryParse(json['lastSyncedAt'] as String) : null,
      recentProblems: (json['recentProblems'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
      activityCalendar: _calendar(json['activityCalendar']),
    );
  }

  PlatformStats copyWith({
    String? handle,
    int? totalSolved,
    int? easySolved,
    int? mediumSolved,
    int? hardSolved,
    int? rating,
    String? badgeOrRank,
    DateTime? lastActiveDate,
    DateTime? lastSyncedAt,
    List<String>? recentProblems,
    Map<String, int>? activityCalendar,
  }) =>
      PlatformStats(
        platformId: platformId,
        platformName: platformName,
        handle: handle ?? this.handle,
        totalSolved: totalSolved ?? this.totalSolved,
        easySolved: easySolved ?? this.easySolved,
        mediumSolved: mediumSolved ?? this.mediumSolved,
        hardSolved: hardSolved ?? this.hardSolved,
        rating: rating ?? this.rating,
        badgeOrRank: badgeOrRank ?? this.badgeOrRank,
        lastActiveDate: lastActiveDate ?? this.lastActiveDate,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
        recentProblems: recentProblems ?? this.recentProblems,
        activityCalendar: activityCalendar ?? this.activityCalendar,
      );
}

/// GitHub's public contribution graph for a user.
class GithubActivity {
  final String handle;
  final Map<String, int> calendar; // yyyy-MM-dd -> contributions
  final DateTime? lastSyncedAt;

  const GithubActivity({this.handle = '', this.calendar = const {}, this.lastSyncedAt});

  int get totalLastYear => calendar.values.fold(0, (a, b) => a + b);
  bool get hasHandle => handle.trim().isNotEmpty;

  int? streakAt(DateTime now) {
    if (calendar.isEmpty) return null;
    final days = {for (final k in calendar.keys) if (parseDayKey(k) != null) parseDayKey(k)!};
    return streaks(days, now).current;
  }

  Map<String, dynamic> toJson() => {
        'handle': handle,
        'calendar': calendar,
        'lastSyncedAt': lastSyncedAt?.toIso8601String(),
      };

  factory GithubActivity.fromJson(Map<String, dynamic> json) => GithubActivity(
        handle: json['handle'] as String? ?? '',
        calendar: _calendar(json['calendar']),
        lastSyncedAt: json['lastSyncedAt'] != null ? DateTime.tryParse(json['lastSyncedAt'] as String) : null,
      );

  GithubActivity copyWith({String? handle, Map<String, int>? calendar, DateTime? lastSyncedAt}) =>
      GithubActivity(
        handle: handle ?? this.handle,
        calendar: calendar ?? this.calendar,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      );
}

/// A problem the user logged by hand. Kept separate so a live fetch can never
/// overwrite it.
class PracticeEntry {
  final String platformId;
  final String title;
  final String difficulty; // easy | medium | hard
  final DateTime at;
  const PracticeEntry({
    required this.platformId,
    required this.title,
    required this.difficulty,
    required this.at,
  });

  Map<String, dynamic> toJson() => {
        'platformId': platformId,
        'title': title,
        'difficulty': difficulty,
        'at': at.toIso8601String(),
      };

  factory PracticeEntry.fromJson(Map<String, dynamic> json) => PracticeEntry(
        platformId: json['platformId'] as String? ?? 'leetcode',
        title: json['title'] as String? ?? '',
        difficulty: json['difficulty'] as String? ?? 'easy',
        at: DateTime.tryParse(json['at'] as String? ?? '') ?? DateTime.now(),
      );
}

class CodingProfileData {
  final PlatformStats leetCode;
  final PlatformStats codeChef;
  final PlatformStats hackerRank;
  final GithubActivity github;
  final List<PracticeEntry> practiceLog; // newest first
  /// Daily snapshots: yyyy-MM-dd -> { platformId -> totalSolved }.
  final Map<String, Map<String, int>> history;
  final DateTime? lastUpdated;

  const CodingProfileData({
    this.leetCode = const PlatformStats(platformId: 'leetcode', platformName: 'LeetCode'),
    this.codeChef = const PlatformStats(platformId: 'codechef', platformName: 'CodeChef'),
    this.hackerRank = const PlatformStats(platformId: 'hackerrank', platformName: 'HackerRank'),
    this.github = const GithubActivity(),
    this.practiceLog = const [],
    this.history = const {},
    this.lastUpdated,
  });

  List<PlatformStats> get platforms => [leetCode, codeChef, hackerRank];

  PlatformStats platform(String id) => switch (id) {
        'codechef' => codeChef,
        'hackerrank' => hackerRank,
        _ => leetCode,
      };

  int practiceCount(String platformId) => practiceLog.where((p) => p.platformId == platformId).length;

  /// Fetched totals plus manually logged problems.
  int totalSolved(String platformId) => platform(platformId).totalSolved + practiceCount(platformId);

  int get totalProblemsSolved => platforms.fold(0, (a, p) => a + totalSolved(p.platformId));

  bool isOverallActiveAt(DateTime now) =>
      platforms.any((p) => p.isActiveAt(now)) ||
      practiceLog.any((e) => now.difference(e.at).inDays <= 7);
  bool get isOverallActive => isOverallActiveAt(DateTime.now());

  /// Real difficulty totals (only platforms that report a split) plus logs.
  ({int easy, int medium, int hard}) get difficultyTotals {
    var e = 0, m = 0, h = 0;
    for (final p in platforms) {
      if (p.hasDifficultySplit) {
        e += p.easySolved!;
        m += p.mediumSolved!;
        h += p.hardSolved!;
      }
    }
    for (final p in practiceLog) {
      switch (p.difficulty) {
        case 'medium':
          m++;
        case 'hard':
          h++;
        default:
          e++;
      }
    }
    return (easy: e, medium: m, hard: h);
  }

  /// Day -> activity count for one source ('leetcode', 'hackerrank', 'github',
  /// 'practice') or [source] == null for all combined.
  Map<DateTime, int> calendar({String? source}) {
    final out = <DateTime, int>{};
    void addMap(Map<String, int> m) {
      m.forEach((k, v) {
        final d = parseDayKey(k);
        if (d != null) out[d] = (out[d] ?? 0) + v;
      });
    }

    if (source == null || source == 'leetcode') addMap(leetCode.activityCalendar);
    if (source == null || source == 'codechef') addMap(codeChef.activityCalendar);
    if (source == null || source == 'hackerrank') addMap(hackerRank.activityCalendar);
    if (source == null || source == 'github') addMap(github.calendar);
    if (source == null || source == 'practice') {
      for (final e in practiceLog) {
        final d = DateTime(e.at.year, e.at.month, e.at.day);
        out[d] = (out[d] ?? 0) + 1;
      }
    }
    return out;
  }

  ({int current, int best}) streakAt(DateTime now) => streaks(calendar().keys.toSet(), now);

  /// Total solved across fetched platforms as of [day], from daily snapshots
  /// (each platform uses its latest snapshot on or before [day]). Null when
  /// no snapshot exists that early.
  int? solvedAsOf(DateTime day) {
    final cutoff = dayKey(day);
    final days = history.keys.where((k) => k.compareTo(cutoff) <= 0).toList()..sort();
    if (days.isEmpty) return null;
    final latest = <String, int>{};
    for (final d in days) {
      history[d]!.forEach((platform, total) => latest[platform] = total);
    }
    return latest.values.fold<int>(0, (a, b) => a + b);
  }

  /// Problems solved since [since] according to snapshots, or null when we
  /// have not been tracking that long yet.
  int? solvedSince(DateTime since, DateTime now) {
    final before = solvedAsOf(since);
    final after = solvedAsOf(now);
    if (before == null || after == null) return null;
    return after - before;
  }

  Map<String, dynamic> toJson() => {
        'schemaVersion': codingSchemaVersion,
        'leetCode': leetCode.toJson(),
        'codeChef': codeChef.toJson(),
        'hackerRank': hackerRank.toJson(),
        'github': github.toJson(),
        'practiceLog': practiceLog.map((e) => e.toJson()).toList(),
        'history': history,
        'lastUpdated': lastUpdated?.toIso8601String(),
      };

  factory CodingProfileData.fromJson(Map<String, dynamic> json) {
    final legacy = (_int(json['schemaVersion']) ?? 1) < codingSchemaVersion;
    PlatformStats stats(String key, PlatformStats fallback) => json[key] is Map<String, dynamic>
        ? PlatformStats.fromJson(json[key] as Map<String, dynamic>, legacy: legacy)
        : fallback;
    final history = <String, Map<String, int>>{};
    if (json['history'] is Map) {
      (json['history'] as Map).forEach((day, v) {
        if (day is String && v is Map) history[day] = _calendar(v);
      });
    }
    return CodingProfileData(
      leetCode: stats('leetCode', const CodingProfileData().leetCode),
      codeChef: stats('codeChef', const CodingProfileData().codeChef),
      hackerRank: stats('hackerRank', const CodingProfileData().hackerRank),
      github: json['github'] is Map<String, dynamic>
          ? GithubActivity.fromJson(json['github'] as Map<String, dynamic>)
          : const GithubActivity(),
      practiceLog: (json['practiceLog'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(PracticeEntry.fromJson)
              .toList() ??
          const [],
      history: history,
      lastUpdated: json['lastUpdated'] != null ? DateTime.tryParse(json['lastUpdated'] as String) : null,
    );
  }

  CodingProfileData copyWith({
    PlatformStats? leetCode,
    PlatformStats? codeChef,
    PlatformStats? hackerRank,
    GithubActivity? github,
    List<PracticeEntry>? practiceLog,
    Map<String, Map<String, int>>? history,
    DateTime? lastUpdated,
  }) =>
      CodingProfileData(
        leetCode: leetCode ?? this.leetCode,
        codeChef: codeChef ?? this.codeChef,
        hackerRank: hackerRank ?? this.hackerRank,
        github: github ?? this.github,
        practiceLog: practiceLog ?? this.practiceLog,
        history: history ?? this.history,
        lastUpdated: lastUpdated ?? this.lastUpdated,
      );
}
