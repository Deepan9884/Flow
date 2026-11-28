import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/flow_heatmap.dart';
import '../../widgets/flow_layout.dart';
import '../../widgets/flow_motion_ext.dart';
import '../../widgets/flow_ui.dart';
import '../categories/providers/category_provider.dart';
import '../projects/models/project.dart';
import '../projects/providers/project_provider.dart';
import '../tasks/models/task.dart';
import '../tasks/widgets/task_detail_sheet.dart';
import 'analytics_engine.dart';
import 'analytics_providers.dart';

const _prioNames = ['Low', 'Medium', 'High', 'Critical'];
const _prioColors = [Color(0xFF64748B), Color(0xFFF59E0B), Color(0xFFEF4444), Color(0xFF9333EA)];

String _duration(int minutes) {
  if (minutes < 60) return '${minutes}m';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

class AnalyticsScreen extends ConsumerWidget {
  /// Shows a back button when pushed as its own route (mobile).
  final bool showBack;
  const AnalyticsScreen({super.key, this.showBack = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(analyticsReportProvider);
    final snap = ref.watch(taskSnapshotProvider);
    final range = ref.watch(analyticsRangeProvider);
    final projects = ref.watch(projectListProvider);
    final hasProjects = projects.isNotEmpty;

    final summary = <String>[
      '${r.completed} done',
      if (hasProjects) '${r.commits} commits',
      if (r.taskStreak > 0) '${r.taskStreak}-day streak',
    ].join(' · ');

    return FlowPage(
      title: 'Analytics',
      subtitle: '$summary in the last ${range.label}',
      leading: showBack
          ? IconButton.filledTonal(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_rounded),
            )
          : null,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FlowSegmented<AnalyticsRange>(
            value: range,
            options: {for (final v in AnalyticsRange.values) v: v.label},
            onChanged: (v) => ref.read(analyticsRangeProvider.notifier).state = v,
          ),
        ),
        if (snap.total == 0 && !hasProjects)
          const FlowEmptyState(
            icon: Icons.insights_rounded,
            title: 'Nothing to analyse yet',
            message:
                'Complete a few tasks or connect GitHub projects and your trends will appear here.',
          )
        else ...[
          _Kpis(r: r, snap: snap, hasProjects: hasProjects),
          FlowResponsiveGrid(children: [
            FlowGridSpan(span: 2, child: _TasksChart(r: r)),
            _InsightsCard(r: r),
            if (hasProjects) FlowGridSpan(span: 2, child: _CommitsChart(r: r)),
            if (hasProjects) _ProjectsCard(r: r, projects: projects),
            FlowGridSpan(
              span: 3,
              child: _HeatCard(
                title: 'Task activity',
                subtitle: 'Completions per day',
                data: r.completionsByDay,
                color: FlowColors.success,
                unit: 'completions',
              ),
            ),
            if (hasProjects)
              FlowGridSpan(
                span: 3,
                child: _HeatCard(
                  title: 'Commit activity',
                  subtitle: 'Every day you pushed a commit',
                  data: r.commitsByDay,
                  color: FlowColors.brandSoft,
                  unit: 'commits',
                ),
              ),
            _WeekdayCard(r: r),
            _CategoriesCard(r: r),
            _PrioritiesCard(r: r),
            FlowGridSpan(span: 3, child: _AttentionCard(r: r)),
          ]),
        ],
      ],
    );
  }
}

// ───────────────────────── shared card shell ─────────────────────────

class _Card extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? trailing;
  const _Card({required this.title, this.subtitle, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    return FlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                if (subtitle != null)
                  Text(subtitle!, style: TextStyle(fontSize: 12, color: context.flowMuted)),
              ]),
            ),
            if (trailing != null) trailing!,
          ]),
          const SizedBox(height: FlowSpace.lg),
          child,
        ],
      ),
    ).flowEntrance(0);
  }
}

class _EmptyHint extends StatelessWidget {
  final String text;
  const _EmptyHint(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.flowMuted)),
        ),
      );
}

// ───────────────────────── KPIs ─────────────────────────

class _Kpis extends StatelessWidget {
  final AnalyticsReport r;
  final TaskSnapshot snap;
  final bool hasProjects;
  const _Kpis({required this.r, required this.snap, required this.hasProjects});

  @override
  Widget build(BuildContext context) {
    final onTime = r.onTimeRate;
    return FlowResponsiveGrid(children: [
      FlowStatTile(
        icon: Icons.check_circle_rounded,
        label: 'Completed',
        value: '${r.completed}',
        color: FlowColors.success,
        delta: AnalyticsReport.delta(r.completed, r.prevCompleted),
        caption: '${snap.open} open · ${snap.overdue} overdue',
      ),
      FlowStatTile(
        icon: Icons.timer_outlined,
        label: 'On-time rate',
        value: onTime == null ? '—' : '${(onTime * 100).round()}%',
        color: FlowColors.brand,
        caption: onTime == null ? 'Needs 3+ dated completions' : 'Finished by the due date',
      ),
      FlowStatTile(
        icon: Icons.local_fire_department_rounded,
        label: 'Task streak',
        value: '${r.taskStreak}d',
        color: FlowColors.warning,
        caption: 'Best ${r.bestTaskStreak} days',
      ),
      if (hasProjects)
        FlowStatTile(
          icon: Icons.commit_rounded,
          label: 'Commits',
          value: '${r.commits}',
          color: FlowColors.brandSoft,
          delta: AnalyticsReport.delta(r.commits, r.prevCommits),
          caption: '${r.activeCommitDays} active days',
        ),
      if (hasProjects)
        FlowStatTile(
          icon: Icons.bolt_rounded,
          label: 'Commit streak',
          value: '${r.commitStreak}d',
          color: FlowColors.violet,
          caption: 'Best ${r.bestCommitStreak} days',
        ),
      if (r.focusMinutes > 0 || r.prevFocusMinutes > 0)
        FlowStatTile(
          icon: Icons.hourglass_bottom_rounded,
          label: 'Focus time',
          value: _duration(r.focusMinutes),
          color: FlowColors.danger,
          delta: AnalyticsReport.delta(r.focusMinutes, r.prevFocusMinutes),
        ),
    ]);
  }
}

// ───────────────────────── bar charts ─────────────────────────

String _bucketLabel(AnalyticsReport r, int i) {
  final d = r.buckets[i].start;
  if (r.monthly) return DateFormat('MMM').format(d);
  if (r.weekly) return i.isEven ? DateFormat('MMM d').format(d) : '';
  if (r.range == AnalyticsRange.d7) return DateFormat('E').format(d);
  return (i % 5 == 0 || i == r.buckets.length - 1) ? DateFormat('d').format(d) : '';
}

String _bucketTitle(AnalyticsReport r, Bucket b) {
  if (r.monthly) return DateFormat('MMMM y').format(b.start);
  if (r.weekly) return 'Week of ${DateFormat('MMM d').format(b.start)}';
  return DateFormat('EEE, MMM d').format(b.start);
}

Widget _barChart(
  BuildContext context,
  AnalyticsReport r, {
  required List<(String, Color, int Function(Bucket))> series,
}) {
  final maxY = r.buckets
      .expand((b) => series.map((s) => s.$3(b)))
      .fold<int>(0, (a, b) => a > b ? a : b);
  final top = (maxY < 4 ? 4 : maxY + (maxY * 0.15).ceil()).toDouble();
  final many = r.buckets.length > 20;
  final barW = many ? (series.length == 1 ? 5.0 : 3.0) : (series.length == 1 ? 14.0 : 8.0);

  return SizedBox(
    height: 220,
    child: BarChart(
      BarChartData(
        maxY: top,
        alignment: BarChartAlignment.spaceAround,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: top <= 6 ? 1 : (top / 4).ceilToDouble(),
          getDrawingHorizontalLine: (_) =>
              FlLine(color: context.flowOutline.withValues(alpha: 0.6), strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              maxIncluded: false,
              interval: top <= 6 ? 1 : (top / 4).ceilToDouble(),
              getTitlesWidget: (v, meta) => Text(v.toInt().toString(),
                  style: TextStyle(fontSize: 10.5, color: context.flowMuted)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= r.buckets.length) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_bucketLabel(r, i),
                      style: TextStyle(fontSize: 10.5, color: context.flowMuted)),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => context.isDarkMode ? const Color(0xFF2A2F3E) : const Color(0xFF12141C),
            getTooltipItem: (group, gi, rod, ri) {
              final b = r.buckets[group.x];
              if (ri != 0) return null;
              final lines = series.map((s) => '${s.$1}: ${s.$3(b)}').join('\n');
              return BarTooltipItem(
                '${_bucketTitle(r, b)}\n$lines',
                const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < r.buckets.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 2,
              barRods: [
                for (final s in series)
                  BarChartRodData(
                    toY: s.$3(r.buckets[i]).toDouble(),
                    color: s.$2,
                    width: barW,
                    borderRadius: BorderRadius.circular(3),
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

class _Legend extends StatelessWidget {
  final List<(String, Color)> items;
  const _Legend(this.items);
  @override
  Widget build(BuildContext context) => Wrap(spacing: 14, children: [
        for (final i in items)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: i.$2, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 6),
            Text(i.$1, style: TextStyle(fontSize: 12, color: context.flowMuted)),
          ]),
      ]);
}

class _TasksChart extends StatelessWidget {
  final AnalyticsReport r;
  const _TasksChart({required this.r});
  @override
  Widget build(BuildContext context) {
    final created = FlowColors.brandSoft.withValues(alpha: 0.45);
    return _Card(
      title: 'Task throughput',
      subtitle: 'Completed vs created',
      trailing: _Legend([('Completed', FlowColors.success), ('Created', created)]),
      child: r.completed == 0 && r.created == 0
          ? const _EmptyHint('No task activity in this period.')
          : _barChart(context, r, series: [
              ('Completed', FlowColors.success, (b) => b.completed),
              ('Created', created, (b) => b.created),
            ]),
    );
  }
}

class _CommitsChart extends StatelessWidget {
  final AnalyticsReport r;
  const _CommitsChart({required this.r});
  @override
  Widget build(BuildContext context) {
    return _Card(
      title: 'Commits',
      subtitle: '${r.commits} in this period across all projects',
      child: r.commits == 0
          ? const _EmptyHint('No commits in this period. Sync your projects or push some code.')
          : _barChart(context, r, series: [('Commits', FlowColors.brandSoft, (b) => b.commits)]),
    );
  }
}

// ───────────────────────── insights / projects ─────────────────────────

class _InsightsCard extends StatelessWidget {
  final AnalyticsReport r;
  const _InsightsCard({required this.r});
  @override
  Widget build(BuildContext context) {
    return _Card(
      title: 'Insights',
      child: r.insights.isEmpty
          ? const _EmptyHint('Not enough data yet. Insights appear as you work.')
          : Column(children: [
              for (final s in r.insights)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(Icons.auto_awesome_rounded, size: 16, color: FlowColors.violet),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(s, style: const TextStyle(fontSize: 13.5, height: 1.4))),
                  ]),
                ),
            ]),
    );
  }
}

class _ProjectsCard extends StatelessWidget {
  final AnalyticsReport r;
  final List<Project> projects;
  const _ProjectsCard({required this.r, required this.projects});
  @override
  Widget build(BuildContext context) {
    final byId = {for (final p in projects) p.uuid: p};
    final entries = r.commitsByProject.entries.where((e) => byId.containsKey(e.key)).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = entries.isEmpty ? 1 : entries.first.value;
    return _Card(
      title: 'Most active projects',
      subtitle: 'By commits in this period',
      child: entries.isEmpty
          ? const _EmptyHint('No project commits in this period.')
          : Column(children: [
              for (final e in entries.take(6))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(children: [
                    Row(children: [
                      Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                              color: Color(byId[e.key]!.colorValue), shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(byId[e.key]!.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                      Text('${e.value}',
                          style: TextStyle(fontSize: 13, color: context.flowMuted)),
                    ]),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: e.value / top,
                        minHeight: 6,
                        color: Color(byId[e.key]!.colorValue),
                        backgroundColor: context.flowOutline,
                      ),
                    ),
                  ]),
                ),
            ]),
    );
  }
}

// ───────────────────────── heatmap ─────────────────────────

class _HeatCard extends StatelessWidget {
  final String title, subtitle, unit;
  final Map<DateTime, int> data;
  final Color color;
  const _HeatCard({
    required this.title,
    required this.subtitle,
    required this.data,
    required this.color,
    required this.unit,
  });
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    return _Card(
      title: title,
      subtitle: subtitle,
      child: FlowHeatmap(data: data, weeks: wide ? 52 : 26, color: color, unit: unit),
    );
  }
}

// ───────────────────────── rhythm / categories / priorities ─────────────────────────

class _WeekdayCard extends StatelessWidget {
  final AnalyticsReport r;
  const _WeekdayCard({required this.r});
  @override
  Widget build(BuildContext context) {
    final total = r.byWeekday.fold<int>(0, (a, b) => a + b);
    final maxV = r.byWeekday.fold<int>(0, (a, b) => a > b ? a : b);
    const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return _Card(
      title: 'Weekly rhythm',
      subtitle: 'Completions by weekday',
      child: total < 3
          ? const _EmptyHint('Complete a few more tasks to see your rhythm.')
          : SizedBox(
              height: 150,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Tooltip(
                        message: '${r.byWeekday[i]} completed',
                        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                          Text('${r.byWeekday[i]}',
                              style: TextStyle(fontSize: 11, color: context.flowMuted)),
                          const SizedBox(height: 4),
                          AnimatedContainer(
                            duration: FlowMotion.base,
                            curve: FlowMotion.curve,
                            height: maxV == 0 ? 4 : 4 + 90 * r.byWeekday[i] / maxV,
                            margin: const EdgeInsets.symmetric(horizontal: 5),
                            decoration: BoxDecoration(
                              color: r.byWeekday[i] == maxV
                                  ? FlowColors.brand
                                  : FlowColors.brand.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(days[i],
                              style: TextStyle(fontSize: 11.5, color: context.flowMuted)),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _CategoriesCard extends ConsumerWidget {
  final AnalyticsReport r;
  const _CategoriesCard({required this.r});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoryListProvider);
    final byId = {for (final c in cats) c.uuid: c};
    final rows = <(String, Color, int)>[
      for (final e in r.categoryAssignments.entries)
        if (byId.containsKey(e.key))
          (byId[e.key]!.name, Color(byId[e.key]!.colorValue), e.value),
      if (r.uncategorised > 0) ('Uncategorised', const Color(0xFF94A3B8), r.uncategorised),
    ]..sort((a, b) => b.$3.compareTo(a.$3));
    final total = rows.fold<int>(0, (a, b) => a + b.$3);
    return _Card(
      title: 'By category',
      subtitle: 'Share of completions',
      child: total == 0
          ? const _EmptyHint('No completed tasks in this period.')
          : Row(children: [
              SizedBox(
                width: 110,
                height: 110,
                child: PieChart(PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 30,
                  sections: [
                    for (final row in rows)
                      PieChartSectionData(
                        value: row.$3.toDouble(),
                        color: row.$2,
                        radius: 16,
                        showTitle: false,
                      ),
                  ],
                )),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(children: [
                  for (final row in rows.take(5))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: row.$2, shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(row.$1,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5))),
                        Text('${(row.$3 / total * 100).round()}%',
                            style: TextStyle(fontSize: 12.5, color: context.flowMuted)),
                      ]),
                    ),
                ]),
              ),
            ]),
    );
  }
}

class _PrioritiesCard extends StatelessWidget {
  final AnalyticsReport r;
  const _PrioritiesCard({required this.r});
  @override
  Widget build(BuildContext context) {
    final total = r.openByPriority.fold<int>(0, (a, b) => a + b);
    return _Card(
      title: 'Open by priority',
      subtitle: 'What is still on your plate',
      child: total == 0
          ? const _EmptyHint('No open tasks. Nicely done.')
          : Column(children: [
              for (var p = 3; p >= 0; p--)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(children: [
                    Row(children: [
                      Text(_prioNames[p],
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      const Spacer(),
                      if (r.overdueByPriority[p] > 0)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FlowPill(
                              label: '${r.overdueByPriority[p]} overdue',
                              color: FlowColors.danger),
                        ),
                      Text('${r.openByPriority[p]}',
                          style: TextStyle(fontSize: 13, color: context.flowMuted)),
                    ]),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: r.openByPriority[p] / total,
                        minHeight: 6,
                        color: _prioColors[p],
                        backgroundColor: context.flowOutline,
                      ),
                    ),
                  ]),
                ),
            ]),
    );
  }
}

// ───────────────────────── needs attention ─────────────────────────

class _AttentionCard extends ConsumerWidget {
  final AnalyticsReport r;
  const _AttentionCard({required this.r});

  Widget _row(BuildContext context, WidgetRef ref, Task t, {required bool late}) {
    final due = t.dueDate!;
    final label = late
        ? 'Overdue · ${DateFormat('MMM d, h:mm a').format(due)}'
        : 'Due ${DateFormat('E, MMM d · h:mm a').format(due)}';
    return InkWell(
      borderRadius: BorderRadius.circular(FlowRadius.sm),
      onTap: () => showTaskDetailSheet(context, ref, t),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(children: [
          Container(
              width: 4,
              height: 34,
              decoration: BoxDecoration(
                  color: _prioColors[t.priority.clamp(0, 3)],
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              Text(label,
                  style: TextStyle(
                      fontSize: 12, color: late ? FlowColors.danger : context.flowMuted)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: context.flowMuted),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final late = r.overdueTasks.take(6).toList();
    final soon = r.dueSoon.take(4).toList();
    return _Card(
      title: 'Needs attention',
      subtitle: 'Overdue tasks and what is due in the next 48 hours',
      child: late.isEmpty && soon.isEmpty
          ? const _EmptyHint('Nothing overdue or due soon.')
          : Column(children: [
              for (final t in late) _row(context, ref, t, late: true),
              for (final t in soon) _row(context, ref, t, late: false),
            ]),
    );
  }
}
