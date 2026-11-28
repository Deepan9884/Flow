import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/flow_ui.dart';
import '../models/project.dart';
import '../project_activity.dart';
import '../providers/project_provider.dart';

Color activityColor(ActivityLevel l) {
  switch (l) {
    case ActivityLevel.active:
      return FlowColors.success;
    case ActivityLevel.idle:
      return FlowColors.warning;
    case ActivityLevel.stale:
      return const Color(0xFF94A3B8);
    case ActivityLevel.none:
      return const Color(0xFF94A3B8);
  }
}

/// One project in the list: commit pace, recent activity, "+N new" badge.
class ProjectCard extends StatelessWidget {
  final Project project;
  final ProjectActivity activity;
  final int unseen;
  final int tasksDone, tasksTotal;
  final bool selected;
  final VoidCallback onTap;

  const ProjectCard({
    super.key,
    required this.project,
    required this.activity,
    required this.unseen,
    required this.tasksDone,
    required this.tasksTotal,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = Color(project.colorValue);
    final lvl = activity.level;
    final maxSpark = activity.spark.fold<int>(0, (a, b) => a > b ? a : b);
    final now = DateTime.now();

    return FlowCard(
      onTap: onTap,
      color: selected ? color.withValues(alpha: context.isDarkMode ? 0.14 : 0.08) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(project.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            if (unseen > 0)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: FlowPill(
                    label: '+$unseen new',
                    color: FlowColors.brand,
                    icon: Icons.commit_rounded),
              ),
          ]),
          if (project.description != null && project.description!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(project.description!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: context.flowMuted)),
            ),
          const SizedBox(height: 12),
          Row(children: [
            FlowPill(label: lvl.label, color: activityColor(lvl)),
            if (project.status != ProjectStatus.active) ...[
              const SizedBox(width: 6),
              FlowPill(
                  label: project.status.name[0].toUpperCase() + project.status.name.substring(1),
                  color: statusColor(project.status)),
            ],
            const Spacer(),
            if (activity.lastCommit != null)
              Text(timeAgo(activity.lastCommit!, now),
                  style: TextStyle(fontSize: 12, color: context.flowMuted)),
          ]),
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            // 14-day commit sparkline
            SizedBox(
              height: 28,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (final v in activity.spark)
                  Container(
                    width: 5,
                    height: maxSpark == 0 ? 3 : 3 + 25 * v / maxSpark,
                    margin: const EdgeInsets.only(right: 3),
                    decoration: BoxDecoration(
                      color: v == 0 ? context.flowOutline : color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
              ]),
            ),
            const Spacer(),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${activity.week}',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: context.flowText)),
              Text('commits this week',
                  style: TextStyle(fontSize: 11, color: context.flowMuted)),
            ]),
          ]),
          if (tasksTotal > 0 || project.deadline != null) ...[
            const SizedBox(height: 12),
            Row(children: [
              if (tasksTotal > 0) ...[
                Icon(Icons.checklist_rounded, size: 14, color: context.flowMuted),
                const SizedBox(width: 4),
                Text('$tasksDone/$tasksTotal tasks',
                    style: TextStyle(fontSize: 12, color: context.flowMuted)),
              ],
              const Spacer(),
              if (project.deadline != null)
                Text(
                  'Due ${DateFormat('MMM d').format(project.deadline!)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: project.deadline!.isBefore(now) && project.status != ProjectStatus.done
                        ? FlowColors.danger
                        : context.flowMuted,
                  ),
                ),
            ]),
          ],
        ],
      ),
    );
  }
}
