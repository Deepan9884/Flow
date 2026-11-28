import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../models/coding_stats.dart';
import '../services/coding_platform_service.dart';
import '../services/coding_storage_service.dart';

final codingProfileProvider = StateNotifierProvider<CodingProfileNotifier, CodingProfileData>((ref) {
  return CodingProfileNotifier(ref);
});

/// Platform ids currently being fetched ('leetcode', 'codechef', 'hackerrank', 'github').
final codingSyncingProvider = StateProvider<Set<String>>((ref) => const {});

class CodingProfileNotifier extends StateNotifier<CodingProfileData> {
  CodingProfileNotifier(this._ref) : super(const CodingProfileData()) {
    _init();
  }

  final Ref _ref;

  /// Re-reads saved data in place (used after cloud sync).
  Future<void> reload() async {
    final data = await CodingStorageService.loadData();
    if (mounted) state = data;
  }

  Future<void> _init() async {
    state = await CodingStorageService.loadData();
    // No automatic fetch here: the workspace refreshes stale data on open.
  }

  Future<void> _commit(CodingProfileData updated) async {
    state = updated;
    await CodingStorageService.saveData(updated);
  }

  void _setSyncing(String id, bool on) {
    final cur = {..._ref.read(codingSyncingProvider)};
    on ? cur.add(id) : cur.remove(id);
    _ref.read(codingSyncingProvider.notifier).state = cur;
  }

  /// Records today's totals so the Analytics/Coding charts can show progress.
  Map<String, Map<String, int>> _withSnapshot(CodingProfileData d, String platformId, int total) {
    final key = dayKey(DateTime.now());
    final history = {for (final e in d.history.entries) e.key: {...e.value}};
    (history[key] ??= {})[platformId] = total;
    return history;
  }

  Future<void> setHandle(String platformId, String handle) async {
    final clean = handle.trim();
    if (platformId == 'github') {
      await _commit(state.copyWith(github: state.github.copyWith(handle: clean)));
      return;
    }
    final p = state.platform(platformId);
    final updated = p.copyWith(handle: clean);
    await _commit(switch (platformId) {
      'codechef' => state.copyWith(codeChef: updated),
      'hackerrank' => state.copyWith(hackerRank: updated),
      _ => state.copyWith(leetCode: updated),
    });
  }

  /// Fetches one platform. Ignores the call if that platform is already
  /// being fetched. Returns `{success, error?}`.
  Future<Map<String, dynamic>> fetch(String platformId, {String? handle}) async {
    if (_ref.read(codingSyncingProvider).contains(platformId)) {
      return {'success': false, 'error': 'Already syncing'};
    }
    final user = (handle ?? (platformId == 'github' ? state.github.handle : state.platform(platformId).handle)).trim();
    if (user.isEmpty) return {'success': false, 'error': 'No handle set'};

    _setSyncing(platformId, true);
    try {
      final now = DateTime.now();
      if (platformId == 'github') {
        final res = await CodingPlatformService.fetchGithubContributions(user);
        if (res['success'] != true) return res;
        await _commit(state.copyWith(github: res['github'] as GithubActivity, lastUpdated: now));
        return {'success': true};
      }
      final res = switch (platformId) {
        'codechef' => await CodingPlatformService.fetchCodeChef(user),
        'hackerrank' => await CodingPlatformService.fetchHackerRank(user),
        _ => await CodingPlatformService.fetchLeetCode(user),
      };
      if (res['success'] != true) return res;
      final stats = res['stats'] as PlatformStats;
      final history = _withSnapshot(state, platformId, stats.totalSolved);
      await _commit(switch (platformId) {
        'codechef' => state.copyWith(codeChef: stats, history: history, lastUpdated: now),
        'hackerrank' => state.copyWith(hackerRank: stats, history: history, lastUpdated: now),
        _ => state.copyWith(leetCode: stats, history: history, lastUpdated: now),
      });
      return {'success': true, 'stats': stats};
    } finally {
      _setSyncing(platformId, false);
    }
  }

  Future<Map<String, dynamic>> fetchLeetCode(String username) => fetch('leetcode', handle: username);
  Future<Map<String, dynamic>> fetchCodeChef(String username) => fetch('codechef', handle: username);
  Future<Map<String, dynamic>> fetchHackerRank(String username) => fetch('hackerrank', handle: username);

  /// Fetches every platform that has a handle, in parallel. The result maps
  /// platform id -> `{success, error?}`; platforms without a handle are
  /// skipped (absent from the map).
  Future<Map<String, Map<String, dynamic>>> fetchAllPlatforms({
    String? leetcodeUser,
    String? codechefUser,
    String? hackerrankUser,
    String? githubUser,
  }) async {
    final targets = <String, String>{
      'leetcode': (leetcodeUser ?? state.leetCode.handle).trim(),
      'codechef': (codechefUser ?? state.codeChef.handle).trim(),
      'hackerrank': (hackerrankUser ?? state.hackerRank.handle).trim(),
      'github': (githubUser ?? state.github.handle).trim(),
    }..removeWhere((_, h) => h.isEmpty);

    final ids = targets.keys.toList();
    final results = await Future.wait([for (final id in ids) fetch(id, handle: targets[id])]);
    return {for (var i = 0; i < ids.length; i++) ids[i]: results[i]};
  }

  /// Refreshes platforms whose data is missing or older than [maxAge].
  Future<void> refreshStale({Duration maxAge = const Duration(hours: 6)}) async {
    final now = DateTime.now();
    bool stale(DateTime? t) => t == null || now.difference(t) > maxAge;
    for (final p in state.platforms) {
      if (p.hasHandle && stale(p.lastSyncedAt)) fetch(p.platformId);
    }
    if (state.github.hasHandle && stale(state.github.lastSyncedAt)) fetch('github');
  }

  /// Adds a manually logged problem. Never touched by live fetches.
  Future<void> logSolvedProblem({
    required String platformId,
    required String problemName,
    required String difficulty, // easy | medium | hard
  }) async {
    final entry = PracticeEntry(
      platformId: platformId,
      title: problemName.trim(),
      difficulty: difficulty,
      at: DateTime.now(),
    );
    await _commit(state.copyWith(
      practiceLog: [entry, ...state.practiceLog],
      lastUpdated: entry.at,
    ));
  }

  Future<void> deletePractice(PracticeEntry entry) async {
    await _commit(state.copyWith(
      practiceLog: state.practiceLog.where((e) => !identical(e, entry)).toList(),
    ));
  }
}
