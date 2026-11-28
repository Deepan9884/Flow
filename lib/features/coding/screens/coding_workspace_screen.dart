import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../main_shell.dart';
import '../../../widgets/flow_heatmap.dart';
import '../../../widgets/flow_layout.dart';
import '../../../widgets/flow_ui.dart';
import '../../profile/providers/user_profile_provider.dart';
import '../../projects/project_activity.dart';
import '../models/coding_stats.dart';
import '../providers/coding_provider.dart';
import '../../../widgets/flow_toast.dart';
import '../../../widgets/wallpaper_contrast.dart';

const _platformColors = <String, Color>{
  'leetcode': Color(0xFFF59E0B),
  'codechef': Color(0xFF8B5E3C),
  'hackerrank': Color(0xFF16A34A),
  'github': Color(0xFF3B82F6),
  'practice': Color(0xFF7C3AED),
};

String _profileUrl(String id, String handle) => switch (id) {
      'leetcode' => 'https://leetcode.com/u/$handle',
      'codechef' => 'https://www.codechef.com/users/$handle',
      'hackerrank' => 'https://www.hackerrank.com/profile/$handle',
      _ => 'https://github.com/$handle',
    };

class CodingWorkspaceScreen extends HookConsumerWidget {
  const CodingWorkspaceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(codingProfileProvider);
    final syncing = ref.watch(codingSyncingProvider);
    final profileGithub = ref.watch(userProfileProvider.select((p) => p.githubUsername));
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 800;
    final source = useState<String?>(null);
    final errors = useState<Map<String, String>>(const {});
    final now = DateTime.now();

    // Use the profile's GitHub username until a specific one is set.
    final githubHandle = data.github.hasHandle ? data.github.handle : profileGithub;

    useEffect(() {
      Future.microtask(() {
        final n = ref.read(codingProfileProvider.notifier);
        if (!ref.read(codingProfileProvider).github.hasHandle && profileGithub.isNotEmpty) {
          n.setHandle('github', profileGithub);
        }
        n.refreshStale();
      });
      return null;
    }, [profileGithub]);

    Future<void> refresh(String id) async {
      final res = await ref.read(codingProfileProvider.notifier).fetch(id);
      if (!context.mounted) return;
      final next = {...errors.value};
      if (res['success'] == true) {
        next.remove(id);
      } else if (res['error'] != 'Already syncing') {
        next[id] = (res['error'] ?? 'Could not refresh').toString();
      }
      errors.value = next;
    }

    Future<void> refreshAll() async {
      final results = await ref.read(codingProfileProvider.notifier).fetchAllPlatforms();
      if (!context.mounted) return;
      errors.value = {
        for (final e in results.entries)
          if (e.value['success'] != true) e.key: (e.value['error'] ?? 'Could not refresh').toString(),
      };
      if (results.isEmpty) {
        flowToast('Add a handle first (Accounts)');
      }
    }

    final streak = data.streakAt(now);
    final month = data.solvedSince(now.subtract(const Duration(days: 30)), now);
    final activeDays30 = data
        .calendar()
        .keys
        .where((d) => now.difference(d).inDays < 30 && !d.isAfter(now))
        .length;
    final anySyncing = syncing.isNotEmpty;

    final pad = isDesktop ? 32.0 : 16.0;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: ListView(
              padding: EdgeInsets.fromLTRB(pad, isDesktop ? 28 : 10, pad, 100),
              children: [
                Row(children: [
                  if (!isDesktop) ...[
                    TextButton.icon(
                      onPressed: () => ref.read(activeWorkspaceModeProvider.notifier).state =
                          ActiveWorkspaceMode.normal,
                      icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      label: const Text('Exit'),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Coding',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: context.backdropText(context.flowText), shadows: context.backdropShadows)),
                      Text(
                        data.totalProblemsSolved == 0 && data.github.calendar.isEmpty
                            ? 'Connect your accounts to see real progress'
                            : '${data.totalProblemsSolved} problems solved'
                                '${streak.current > 0 ? ' · ${streak.current}-day streak' : ''}',
                        style: TextStyle(
                            fontSize: 13.5,
                            color: context.backdropMuted(context.flowMuted),
                            shadows: context.backdropShadows),
                      ),
                    ]),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Refresh all',
                    onPressed: anySyncing ? null : refreshAll,
                    icon: anySyncing
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sync_rounded),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    tooltip: 'Accounts',
                    onPressed: () => _showAccounts(context, ref, githubHandle),
                    icon: const Icon(Icons.manage_accounts_rounded),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => _showLogDialog(context, ref),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Log'),
                  ),
                ]),
                const SizedBox(height: 20),
                FlowResponsiveGrid(children: [
                  FlowStatTile(
                    icon: Icons.task_alt_rounded,
                    label: 'Problems solved',
                    value: '${data.totalProblemsSolved}',
                    color: FlowColors.success,
                    caption: month == null
                        ? 'Monthly change appears after a few days of syncing'
                        : '${month >= 0 ? '+' : ''}$month in the last 30 days',
                  ),
                  FlowStatTile(
                    icon: Icons.local_fire_department_rounded,
                    label: 'Coding streak',
                    value: '${streak.current}d',
                    color: FlowColors.warning,
                    caption: 'Best ${streak.best} days · all platforms combined',
                  ),
                  FlowStatTile(
                    icon: Icons.calendar_month_rounded,
                    label: 'Active days (30d)',
                    value: '$activeDays30',
                    color: FlowColors.brandSoft,
                    caption: data.github.lastSyncedAt != null
                        ? '${data.github.totalLastYear} GitHub contributions this year'
                        : null,
                  ),
                ]),
                const SizedBox(height: 16),
                _Card(
                  title: 'Activity',
                  subtitle: 'Every day you solved a problem or contributed',
                  trailing: Wrap(spacing: 6, children: [
                    for (final e in const {
                      null: 'All',
                      'leetcode': 'LeetCode',
                      'hackerrank': 'HackerRank',
                      'github': 'GitHub',
                      'practice': 'Logged',
                    }.entries)
                      ChoiceChip(
                        label: Text(e.value, style: const TextStyle(fontSize: 12)),
                        selected: source.value == e.key,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => source.value = e.key,
                      ),
                  ]),
                  child: data.calendar(source: source.value).isEmpty
                      ? const _Hint('No activity yet. Sync an account or log a problem.')
                      : FlowHeatmap(
                          data: data.calendar(source: source.value),
                          weeks: isDesktop ? 40 : 26,
                          color: _platformColors[source.value] ?? FlowColors.success,
                          unit: 'contributions',
                        ),
                ),
                const SizedBox(height: 16),
                FlowResponsiveGrid(maxColumns: 2, children: [
                  _PlatformCard(
                    id: 'leetcode',
                    stats: data.leetCode,
                    syncing: syncing.contains('leetcode'),
                    error: errors.value['leetcode'],
                    onRefresh: () => refresh('leetcode'),
                    onConnect: () => _showAccounts(context, ref, githubHandle),
                    practice: data.practiceCount('leetcode'),
                  ),
                  _PlatformCard(
                    id: 'github',
                    github: data.github.copyWith(handle: githubHandle),
                    syncing: syncing.contains('github'),
                    error: errors.value['github'],
                    onRefresh: () => refresh('github'),
                    onConnect: () => _showAccounts(context, ref, githubHandle),
                  ),
                  _PlatformCard(
                    id: 'codechef',
                    stats: data.codeChef,
                    syncing: syncing.contains('codechef'),
                    error: errors.value['codechef'],
                    onRefresh: () => refresh('codechef'),
                    onConnect: () => _showAccounts(context, ref, githubHandle),
                    practice: data.practiceCount('codechef'),
                  ),
                  _PlatformCard(
                    id: 'hackerrank',
                    stats: data.hackerRank,
                    syncing: syncing.contains('hackerrank'),
                    error: errors.value['hackerrank'],
                    onRefresh: () => refresh('hackerrank'),
                    onConnect: () => _showAccounts(context, ref, githubHandle),
                    practice: data.practiceCount('hackerrank'),
                  ),
                ]),
                const SizedBox(height: 16),
                _ProgressCard(data: data),
                const SizedBox(height: 16),
                _PracticeCard(data: data),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── shared bits ─────────────────────────

class _Card extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  const _Card({required this.title, this.subtitle, this.trailing, required this.child});
  @override
  Widget build(BuildContext context) => FlowCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                if (subtitle != null)
                  Text(subtitle!, style: TextStyle(fontSize: 12, color: context.flowMuted)),
              ]),
            ),
            if (trailing != null) Flexible(flex: 2, child: Align(alignment: Alignment.topRight, child: trailing!)),
          ]),
          const SizedBox(height: 16),
          child,
        ]),
      );
}

class _Hint extends StatelessWidget {
  final String text;
  const _Hint(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
            child: Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: context.flowMuted))),
      );
}

class _Metric extends StatelessWidget {
  final String label, value;
  const _Metric(this.label, this.value);
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
        Text(label, style: TextStyle(fontSize: 11.5, color: context.flowMuted)),
      ]);
}

// ───────────────────────── platform card ─────────────────────────

class _PlatformCard extends StatelessWidget {
  final String id;
  final PlatformStats? stats;
  final GithubActivity? github;
  final bool syncing;
  final String? error;
  final VoidCallback onRefresh, onConnect;
  final int practice;

  const _PlatformCard({
    required this.id,
    this.stats,
    this.github,
    required this.syncing,
    required this.error,
    required this.onRefresh,
    required this.onConnect,
    this.practice = 0,
  });

  @override
  Widget build(BuildContext context) {
    final color = _platformColors[id]!;
    final now = DateTime.now();
    final isGithub = id == 'github';
    final handle = isGithub ? github!.handle : stats!.handle;
    final hasHandle = handle.trim().isNotEmpty;
    final syncedAt = isGithub ? github!.lastSyncedAt : stats!.lastSyncedAt;
    final name = isGithub ? 'GitHub' : stats!.platformName;

    Widget body;
    if (!hasHandle) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(children: [
          Text('Not connected', style: TextStyle(color: context.flowMuted)),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: onConnect, child: Text('Connect $name')),
        ]),
      );
    } else if (syncedAt == null) {
      body = _Hint(syncing ? 'Fetching your $name stats…' : 'Not synced yet. Press refresh.');
    } else if (isGithub) {
      final g = github!;
      final last30 = g.calendar.entries
          .where((e) {
            final d = parseDayKey(e.key);
            return d != null && now.difference(d).inDays < 30;
          })
          .fold<int>(0, (a, e) => a + e.value);
      body = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _Metric('contributions this year', '${g.totalLastYear}')),
        Expanded(child: _Metric('last 30 days', '$last30')),
        Expanded(child: _Metric('current streak', '${g.streakAt(now) ?? 0}d')),
      ]);
    } else {
      final s = stats!;
      final streak = s.streakAt(now);
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: _Metric('solved${practice > 0 ? ' (+$practice logged)' : ''}',
                  s.totalSolved == 0 && id == 'hackerrank' ? '—' : '${s.totalSolved}')),
          Expanded(child: _Metric('rating', s.rating == null ? '—' : '${s.rating}')),
          Expanded(child: _Metric('streak', streak == null ? '—' : '${streak}d')),
        ]),
        if (s.hasDifficultySplit && s.totalSolved > 0) ...[
          const SizedBox(height: 14),
          _DifficultyBar(easy: s.easySolved!, medium: s.mediumSolved!, hard: s.hardSolved!),
        ],
        if (s.badgeOrRank.isNotEmpty) ...[
          const SizedBox(height: 12),
          FlowPill(label: s.badgeOrRank, color: color),
        ],
        if (s.recentProblems.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(id == 'codechef' ? 'Latest contest' : 'Recently solved',
              style: TextStyle(fontSize: 11.5, color: context.flowMuted)),
          const SizedBox(height: 4),
          for (final p in s.recentProblems.take(3))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Icon(Icons.check_rounded, size: 14, color: color),
                const SizedBox(width: 6),
                Expanded(child: Text(p, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5))),
              ]),
            ),
        ],
      ]);
    }

    return FlowCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
              width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 10),
          Text(name, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(width: 8),
          if (hasHandle)
            Flexible(
              child: InkWell(
                onTap: () => openExternal(context, _profileUrl(id, handle)),
                child: Text('@$handle',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: color, fontWeight: FontWeight.w600)),
              ),
            ),
          const Spacer(),
          if (hasHandle)
            syncing
                ? const Padding(
                    padding: EdgeInsets.all(10),
                    child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                : IconButton(
                    tooltip: 'Refresh $name',
                    visualDensity: VisualDensity.compact,
                    onPressed: onRefresh,
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
        ]),
        if (syncedAt != null)
          Text('Synced ${timeAgo(syncedAt, now)}',
              style: TextStyle(fontSize: 11.5, color: context.flowMuted)),
        const SizedBox(height: 14),
        body,
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(children: [
              const Icon(Icons.error_outline_rounded, size: 16, color: FlowColors.danger),
              const SizedBox(width: 6),
              Expanded(
                  child: Text(error!, style: const TextStyle(fontSize: 12, color: FlowColors.danger))),
              TextButton(onPressed: onRefresh, child: const Text('Retry')),
            ]),
          ),
      ]),
    );
  }
}

class _DifficultyBar extends StatelessWidget {
  final int easy, medium, hard;
  const _DifficultyBar({required this.easy, required this.medium, required this.hard});
  @override
  Widget build(BuildContext context) {
    final total = easy + medium + hard;
    Widget seg(int v, Color c) => v == 0 ? const SizedBox.shrink() : Expanded(flex: v, child: Container(height: 8, color: c));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Row(children: [
          seg(easy, FlowColors.success),
          seg(medium, FlowColors.warning),
          seg(hard, FlowColors.danger),
          if (total == 0) Expanded(child: Container(height: 8, color: context.flowOutline)),
        ]),
      ),
      const SizedBox(height: 6),
      Wrap(spacing: 14, children: [
        Text('Easy $easy', style: const TextStyle(fontSize: 11.5, color: FlowColors.success)),
        Text('Medium $medium', style: const TextStyle(fontSize: 11.5, color: FlowColors.warning)),
        Text('Hard $hard', style: const TextStyle(fontSize: 11.5, color: FlowColors.danger)),
      ]),
    ]);
  }
}

// ───────────────────────── progress over time ─────────────────────────

class _ProgressCard extends StatelessWidget {
  final CodingProfileData data;
  const _ProgressCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final days = data.history.keys.toList()..sort();
    final ids = ['leetcode', 'codechef', 'hackerrank'];
    final first = days.isEmpty ? null : parseDayKey(days.first);
    final lines = <LineChartBarData>[];
    var maxY = 0.0;
    if (first != null && days.length >= 2) {
      for (final id in ids) {
        final spots = <FlSpot>[];
        for (final d in days) {
          final v = data.history[d]![id];
          final dt = parseDayKey(d);
          if (v != null && dt != null) spots.add(FlSpot(dt.difference(first).inDays.toDouble(), v.toDouble()));
        }
        if (spots.length >= 2) {
          maxY = [maxY, ...spots.map((s) => s.y)].reduce((a, b) => a > b ? a : b);
          lines.add(LineChartBarData(
            spots: spots,
            isCurved: false,
            color: _platformColors[id],
            barWidth: 2.5,
            dotData: FlDotData(show: spots.length < 15),
          ));
        }
      }
    }
    return _Card(
      title: 'Progress over time',
      subtitle: 'Total solved per platform, from daily snapshots',
      child: lines.isEmpty
          ? const _Hint('Flow records a snapshot each time you sync. Check back after a couple of days.')
          : SizedBox(
              height: 200,
              child: LineChart(LineChartData(
                minY: 0,
                maxY: maxY * 1.1 + 1,
                gridData: FlGridData(
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: context.flowOutline.withValues(alpha: 0.6), strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 34,
                      getTitlesWidget: (v, m) => Text(v.toInt().toString(),
                          style: TextStyle(fontSize: 10.5, color: context.flowMuted)),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24,
                      interval: ((days.length > 1 ? parseDayKey(days.last)!.difference(first!).inDays : 1) / 4)
                          .clamp(1, 365)
                          .toDouble(),
                      getTitlesWidget: (v, m) => Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(DateFormat('MMM d').format(first!.add(Duration(days: v.toInt()))),
                            style: TextStyle(fontSize: 10.5, color: context.flowMuted)),
                      ),
                    ),
                  ),
                ),
                lineBarsData: lines,
              )),
            ),
    );
  }
}

// ───────────────────────── practice log ─────────────────────────

class _PracticeCard extends ConsumerWidget {
  final CodingProfileData data;
  const _PracticeCard({required this.data});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final log = data.practiceLog;
    return _Card(
      title: 'Practice log',
      subtitle: 'Problems you logged by hand. Syncing never overwrites these',
      child: log.isEmpty
          ? const _Hint('Nothing logged yet. Use "Log" to add a problem you solved.')
          : Column(children: [
              for (final e in log.take(8))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: switch (e.difficulty) {
                            'hard' => FlowColors.danger,
                            'medium' => FlowColors.warning,
                            _ => FlowColors.success,
                          },
                          shape: BoxShape.circle,
                        )),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                        Text('${data.platform(e.platformId).platformName} · ${DateFormat('MMM d').format(e.at)}',
                            style: TextStyle(fontSize: 12, color: context.flowMuted)),
                      ]),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => ref.read(codingProfileProvider.notifier).deletePractice(e),
                    ),
                  ]),
                ),
            ]),
    );
  }
}

// ───────────────────────── dialogs ─────────────────────────

Future<void> _showLogDialog(BuildContext context, WidgetRef ref) {
  return showDialog<void>(context: context, builder: (_) => const _LogDialog());
}

class _LogDialog extends HookConsumerWidget {
  const _LogDialog();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = useTextEditingController();
    final platform = useState('leetcode');
    final difficulty = useState('medium');
    return AlertDialog(
      title: const Text('Log a solved problem'),
      content: SizedBox(
        width: 400,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            controller: title,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Problem name'),
          ),
          const SizedBox(height: 14),
          FlowSegmented<String>(
            value: platform.value,
            options: const {'leetcode': 'LeetCode', 'codechef': 'CodeChef', 'hackerrank': 'HackerRank'},
            onChanged: (v) => platform.value = v,
          ),
          const SizedBox(height: 12),
          FlowSegmented<String>(
            value: difficulty.value,
            options: const {'easy': 'Easy', 'medium': 'Medium', 'hard': 'Hard'},
            onChanged: (v) => difficulty.value = v,
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: () async {
            final t = title.text.trim();
            if (t.isEmpty) return;
            await ref.read(codingProfileProvider.notifier).logSolvedProblem(
                platformId: platform.value, problemName: t, difficulty: difficulty.value);
            if (context.mounted) {
              Navigator.of(context).pop();
              flowToast('Logged "$t"', type: FlowToastType.success);
            }
          },
          child: const Text('Log'),
        ),
      ],
    );
  }
}

Future<void> _showAccounts(BuildContext context, WidgetRef ref, String githubFallback) {
  return showDialog<void>(
    context: context,
    builder: (_) => _AccountsDialog(githubFallback: githubFallback),
  );
}

class _AccountsDialog extends HookConsumerWidget {
  final String githubFallback;
  const _AccountsDialog({required this.githubFallback});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.read(codingProfileProvider);
    final lc = useTextEditingController(text: d.leetCode.handle);
    final cc = useTextEditingController(text: d.codeChef.handle);
    final hr = useTextEditingController(text: d.hackerRank.handle);
    final gh = useTextEditingController(text: d.github.hasHandle ? d.github.handle : githubFallback);
    final busy = useState(false);

    Widget field(String label, TextEditingController c) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(controller: c, decoration: InputDecoration(labelText: label, prefixText: '@')),
        );

    return AlertDialog(
      title: const Text('Coding accounts'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            field('LeetCode', lc),
            field('CodeChef', cc),
            field('HackerRank', hr),
            field('GitHub', gh),
            Text('Leave a field empty to skip that platform.',
                style: TextStyle(fontSize: 12, color: context.flowMuted)),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: busy.value
              ? null
              : () async {
                  busy.value = true;
                  final n = ref.read(codingProfileProvider.notifier);
                  await n.setHandle('leetcode', lc.text);
                  await n.setHandle('codechef', cc.text);
                  await n.setHandle('hackerrank', hr.text);
                  await n.setHandle('github', gh.text);
                  if (context.mounted) Navigator.of(context).pop();
                  await n.fetchAllPlatforms();
                },
          child: Text(busy.value ? 'Saving…' : 'Save & sync'),
        ),
      ],
    );
  }
}
