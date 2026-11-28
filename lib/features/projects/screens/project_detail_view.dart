import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../main_shell.dart';
import '../../../widgets/flow_heatmap.dart';
import '../../../widgets/flow_layout.dart';
import '../../../widgets/flow_ui.dart';
import '../../ai/providers/ai_chat_provider.dart';
import '../../tasks/providers/task_provider.dart';
import '../../tasks/widgets/task_detail_sheet.dart';
import '../models/project.dart';
import '../project_activity.dart';
import '../providers/focus_provider.dart';
import '../providers/project_provider.dart';
import '../widgets/project_card.dart';
import '../widgets/project_editor_dialog.dart';
import '../../../widgets/wallpaper_contrast.dart';

String _mmss(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// Pushed route used on narrow screens.
class ProjectDetailPage extends ConsumerWidget {
  final String projectUuid;
  const ProjectDetailPage({super.key, required this.projectUuid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      body: ProjectDetailView(projectUuid: projectUuid, onClose: () => Navigator.of(context).pop()),
    );
  }
}

class ProjectDetailView extends HookConsumerWidget {
  final String projectUuid;
  final VoidCallback? onClose;
  const ProjectDetailView({super.key, required this.projectUuid, this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.watch(projectListProvider).where((p) => p.uuid == projectUuid).firstOrNull;
    final allCommits = ref.watch(commitLogProvider);
    final now = DateTime.now();

    // Capture "new since last visit" before marking the project as seen.
    final unseenAtOpen = useMemoized(
      () => project == null ? 0 : unseenCommitCount(project, allCommits),
      [projectUuid],
    );
    useEffect(() {
      Future.microtask(() => ref.read(projectListProvider.notifier).markSeen(projectUuid));
      return null;
    }, [projectUuid]);

    if (project == null) {
      return const FlowEmptyState(
        icon: Icons.folder_off_rounded,
        title: 'Project not found',
        message: 'It may have been deleted.',
      );
    }

    final commits = allCommits.where((c) => c.projectId == projectUuid).toList()
      ..sort((a, b) => b.committedAt.compareTo(a.committedAt));
    final act = projectActivity(commits, now);
    final color = Color(project.colorValue);
    final pace = act.paceRatio;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 80),
      children: [
        _Header(project: project, onClose: onClose),
        if (unseenAtOpen > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FlowCard(
              color: FlowColors.brand.withValues(alpha: 0.10),
              child: Row(children: [
                const Icon(Icons.commit_rounded, color: FlowColors.brand),
                const SizedBox(width: 10),
                Text('$unseenAtOpen new commit${unseenAtOpen == 1 ? '' : 's'} since your last visit',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        const SizedBox(height: 16),
        FlowResponsiveGrid(maxColumns: 3, children: [
          FlowStatTile(
            icon: Icons.commit_rounded,
            label: 'This week',
            value: '${act.week}',
            color: color,
            caption: pace == null
                ? 'No earlier weeks to compare'
                : pace >= 1
                    ? 'Busier than your ${act.weeklyAverage.toStringAsFixed(1)}/wk average'
                    : 'Below your ${act.weeklyAverage.toStringAsFixed(1)}/wk average',
          ),
          FlowStatTile(
            icon: Icons.calendar_month_rounded,
            label: 'Last 30 days',
            value: '${act.month}',
            color: FlowColors.brandSoft,
            caption: '${act.total} commits tracked in total',
          ),
          FlowStatTile(
            icon: Icons.local_fire_department_rounded,
            label: 'Commit streak',
            value: '${act.streak}d',
            color: FlowColors.warning,
            caption: 'Best ${act.bestStreak} days',
          ),
        ]),
        const SizedBox(height: 16),
        _Section(
          title: 'Commit activity',
          trailing: FlowPill(label: act.level.label, color: activityColor(act.level)),
          child: commits.isEmpty
              ? _Empty(project.githubRepo == null
                  ? 'Link a GitHub repo (edit project) to track commits here.'
                  : 'No commits tracked yet. Pull to refresh or press Sync.')
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FlowHeatmap(
                      data: commitsByDay(commits), weeks: 26, color: color, unit: 'commits'),
                  const SizedBox(height: 16),
                  _WeeklyBars(values: act.weekly, color: color),
                ]),
        ),
        const SizedBox(height: 16),
        _Section(
          title: 'Recent commits',
          child: commits.isEmpty
              ? const _Empty('Nothing here yet.')
              : Column(children: [
                  for (final c in commits.take(12))
                    InkWell(
                      borderRadius: BorderRadius.circular(FlowRadius.sm),
                      onTap: project.htmlUrl == null
                          ? null
                          : () => openExternal(context, '${project.htmlUrl}/commit/${c.sha}'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                        child: Row(children: [
                          Icon(Icons.commit_rounded, size: 18, color: color),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(c.message.isEmpty ? '(no message)' : c.message,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                              Text(
                                '${c.sha.substring(0, c.sha.length < 7 ? c.sha.length : 7)} · '
                                '${DateFormat('MMM d, h:mm a').format(c.committedAt)}',
                                style: TextStyle(fontSize: 12, color: context.flowMuted),
                              ),
                            ]),
                          ),
                          Text(timeAgo(c.committedAt, now),
                              style: TextStyle(fontSize: 12, color: context.flowMuted)),
                        ]),
                      ),
                    ),
                ]),
        ),
        const SizedBox(height: 16),
        _FocusSection(project: project),
        const SizedBox(height: 16),
        _TasksSection(project: project),
      ],
    );
  }
}

class _Header extends ConsumerWidget {
  final Project project;
  final VoidCallback? onClose;
  const _Header({required this.project, this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = Color(project.colorValue);
    final notifier = ref.read(projectListProvider.notifier);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(project.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: context.backdropText(context.flowText), shadows: context.backdropShadows)),
        ),
        if (project.htmlUrl != null)
          IconButton(
            tooltip: 'Open on GitHub',
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: () => openExternal(context, project.htmlUrl!),
          ),
        IconButton(
          tooltip: 'Ask Flow AI',
          icon: const Icon(Icons.auto_awesome_rounded),
          onPressed: () {
            ref.read(aiChatProvider.notifier).sendMessage(
                'Flow AI, review my project "${project.name}". Given its recent commit activity and open tasks, what should I focus on next?');
            ref.read(activeWorkspaceModeProvider.notifier).state = ActiveWorkspaceMode.normal;
            ref.read(shellTabIndexProvider.notifier).state = 3;
          },
        ),
        PopupMenuButton<String>(
          onSelected: (v) async {
            switch (v) {
              case 'edit':
                await showProjectEditor(context, project: project);
              case 'archive':
                await notifier.setArchived(project.uuid, !project.archived);
                onClose?.call();
              case 'delete':
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('Delete "${project.name}"?'),
                    content: const Text(
                        'Its tracked commits are removed and linked tasks are unlinked (not deleted).'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
                    ],
                  ),
                );
                if (ok == true) {
                  await notifier.delete(project.uuid);
                  onClose?.call();
                }
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'edit', child: Text('Edit')),
            PopupMenuItem(value: 'archive', child: Text(project.archived ? 'Unarchive' : 'Hide from list')),
            const PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ]),
      if (project.description != null && project.description!.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(project.description!,
              style: TextStyle(
                  height: 1.4, color: context.backdropMuted(context.flowMuted), shadows: context.backdropShadows)),
        ),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        PopupMenuButton<ProjectStatus>(
          tooltip: 'Change status',
          onSelected: (s) => notifier.update(project.copyWith(status: s)),
          itemBuilder: (_) => [
            for (final s in ProjectStatus.values)
              PopupMenuItem(value: s, child: Text(s.name[0].toUpperCase() + s.name.substring(1))),
          ],
          child: FlowPill(
            label: project.status.name[0].toUpperCase() + project.status.name.substring(1),
            color: statusColor(project.status),
            icon: Icons.expand_more_rounded,
          ),
        ),
        if (project.language != null && project.language!.isNotEmpty)
          FlowPill(label: project.language!, color: color),
        if (project.githubRepo != null)
          FlowPill(label: project.githubRepo!, color: FlowColors.brandSoft, icon: Icons.commit_rounded),
        if (project.stars > 0)
          FlowPill(label: '${project.stars}', color: FlowColors.warning, icon: Icons.star_rounded),
        if (project.openIssues > 0)
          FlowPill(label: '${project.openIssues} issues', color: FlowColors.danger),
        if (project.deadline != null)
          FlowPill(
            label: 'Due ${DateFormat('MMM d').format(project.deadline!)}',
            color: project.deadline!.isBefore(DateTime.now()) && project.status != ProjectStatus.done
                ? FlowColors.danger
                : FlowColors.violet,
            icon: Icons.event_rounded,
          ),
      ]),
    ]);
  }
}

class _Section extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final Widget child;
  const _Section({required this.title, this.trailing, required this.child});
  @override
  Widget build(BuildContext context) => FlowCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
            if (trailing != null) trailing!,
          ]),
          const SizedBox(height: 14),
          child,
        ]),
      );
}

class _Empty extends StatelessWidget {
  final String text;
  const _Empty(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Center(
            child: Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: context.flowMuted))),
      );
}

class _WeeklyBars extends StatelessWidget {
  final List<int> values; // oldest first
  final Color color;
  const _WeeklyBars({required this.values, required this.color});
  @override
  Widget build(BuildContext context) {
    final maxV = values.fold<int>(0, (a, b) => a > b ? a : b);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Commits per week (last 12 weeks)',
          style: TextStyle(fontSize: 12, color: context.flowMuted)),
      const SizedBox(height: 10),
      SizedBox(
        height: 56,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Tooltip(
                message: '${values[i]} commits',
                child: Container(
                  height: maxV == 0 ? 4 : 4 + 52 * values[i] / maxV,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: values[i] == 0 ? context.flowOutline : color,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
        ]),
      ),
    ]);
  }
}

class _FocusSection extends HookConsumerWidget {
  final Project project;
  const _FocusSection({required this.project});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeFocusProvider);
    final sessions = ref.watch(focusSessionsProvider).valueOrNull ?? const [];
    final mine = active != null && active.projectId == project.uuid;
    // Rebuild every second while this project's timer is running.
    useStream(useMemoized(() => mine ? Stream.periodic(const Duration(seconds: 1)) : const Stream<int>.empty(), [mine]));

    final weekStart = DateTime.now().subtract(const Duration(days: 6));
    final projectSessions = sessions.where((s) => s.projectId == project.uuid).toList();
    final weekSecs = projectSessions
        .where((s) => !s.startedAt.isBefore(DateTime(weekStart.year, weekStart.month, weekStart.day)))
        .fold<int>(0, (a, s) => a + (s.durationSeconds ?? 0));
    final totalSecs = projectSessions.fold<int>(0, (a, s) => a + (s.durationSeconds ?? 0));
    final elapsed = mine ? DateTime.now().difference(active.startedAt) : Duration.zero;

    return _Section(
      title: 'Focus time',
      trailing: Text('${(weekSecs / 3600).toStringAsFixed(1)}h this week · ${(totalSecs / 3600).toStringAsFixed(1)}h total',
          style: TextStyle(fontSize: 12, color: context.flowMuted)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (mine)
            Expanded(
              child: Text(_mmss(elapsed),
                  style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1)),
            )
          else
            Expanded(
              child: Text(
                active != null ? 'Another session is running. Starting here will end it.' : 'Track time spent on this project.',
                style: TextStyle(color: context.flowMuted),
              ),
            ),
          const SizedBox(width: 12),
          mine
              ? FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: FlowColors.danger),
                  onPressed: () => ref.read(activeFocusProvider.notifier).stop(),
                  icon: const Icon(Icons.stop_rounded),
                  label: const Text('Stop'),
                )
              : FilledButton.icon(
                  onPressed: () => ref.read(activeFocusProvider.notifier).start(projectId: project.uuid),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start focus'),
                ),
        ]),
        if (projectSessions.isNotEmpty) ...[
          const SizedBox(height: 14),
          for (final s in projectSessions.take(4))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Icon(Icons.timer_outlined, size: 16, color: context.flowMuted),
                const SizedBox(width: 8),
                Text(DateFormat('EEE, MMM d · h:mm a').format(s.startedAt),
                    style: const TextStyle(fontSize: 13)),
                const Spacer(),
                Text('${((s.durationSeconds ?? 0) / 60).round()} min',
                    style: TextStyle(fontSize: 13, color: context.flowMuted)),
              ]),
            ),
        ],
      ]),
    );
  }
}

class _TasksSection extends HookConsumerWidget {
  final Project project;
  const _TasksSection({required this.project});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(taskListProvider).where((t) => t.projectId == project.uuid).toList();
    final open = tasks.where((t) => !t.isCompleted).toList();
    final done = tasks.where((t) => t.isCompleted).toList();
    final input = useTextEditingController();

    Future<void> add() async {
      final title = input.text.trim();
      if (title.isEmpty) return;
      input.clear();
      await ref.read(taskListProvider.notifier).addTask(title: title, projectId: project.uuid);
    }

    Widget row(task) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            FlowCheck(
              checked: task.isCompleted,
              color: Color(project.colorValue),
              onTap: () => ref.read(taskListProvider.notifier).toggleTask(task.uuid),
            ),
            Expanded(
              child: InkWell(
                onTap: () => showTaskDetailSheet(context, ref, task),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                        color: task.isCompleted ? context.flowMuted : context.flowText,
                      )),
                ),
              ),
            ),
          ]),
        );

    return _Section(
      title: 'Tasks',
      trailing: Text('${done.length}/${tasks.length} done',
          style: TextStyle(fontSize: 12, color: context.flowMuted)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          controller: input,
          onSubmitted: (_) => add(),
          decoration: InputDecoration(
            hintText: 'Add a task to this project',
            prefixIcon: const Icon(Icons.add_rounded),
            suffixIcon: IconButton(icon: const Icon(Icons.arrow_upward_rounded), onPressed: add),
          ),
        ),
        const SizedBox(height: 8),
        if (tasks.isEmpty)
          const _Empty('No tasks yet. Add one above.')
        else ...[
          for (final t in open) row(t),
          if (done.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Completed', style: TextStyle(fontSize: 12, color: context.flowMuted)),
            for (final t in done.take(6)) row(t),
          ],
        ],
      ]),
    );
  }
}
