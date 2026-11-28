import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../main_shell.dart';
import '../../../widgets/flow_layout.dart';
import '../../../widgets/flow_ui.dart';
import '../../profile/providers/user_profile_provider.dart';
import '../../tasks/providers/task_provider.dart';
import '../models/project.dart';
import '../project_activity.dart';
import '../providers/project_provider.dart';
import '../widgets/project_card.dart';
import '../widgets/project_editor_dialog.dart';
import 'project_detail_view.dart';
import '../../../widgets/wallpaper_contrast.dart';

enum _Sort { recent, name, deadline }

class ProjectsWorkspaceScreen extends HookConsumerWidget {
  const ProjectsWorkspaceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectListProvider);
    final commits = ref.watch(commitLogProvider);
    final tasks = ref.watch(taskListProvider);
    final sync = ref.watch(projectSyncProvider);
    final username = ref.watch(userProfileProvider.select((p) => p.githubUsername));
    final width = MediaQuery.sizeOf(context).width;
    final masterDetail = width >= 1100;
    final isDesktop = width >= 800;

    final statusFilter = useState<ProjectStatus?>(null);
    final sort = useState(_Sort.recent);
    final query = useState('');
    final showHidden = useState(false);
    final selectedId = useState<String?>(null);

    // Sync on first open (throttled), so commits are fresh when you arrive.
    useEffect(() {
      Future.microtask(() => ref.read(projectSyncProvider.notifier).syncAll());
      return null;
    }, const []);

    final now = DateTime.now();
    final commitsByProject = <String, List<dynamic>>{};
    for (final c in commits) {
      (commitsByProject[c.projectId] ??= []).add(c);
    }
    ProjectActivity activityOf(Project p) =>
        projectActivity((commitsByProject[p.uuid] ?? const []).cast(), now);

    var visible = projects.where((p) => showHidden.value || !p.archived).toList();
    if (statusFilter.value != null) {
      visible = visible.where((p) => p.status == statusFilter.value).toList();
    }
    final q = query.value.trim().toLowerCase();
    if (q.isNotEmpty) {
      visible = visible
          .where((p) =>
              p.name.toLowerCase().contains(q) ||
              (p.description ?? '').toLowerCase().contains(q) ||
              (p.language ?? '').toLowerCase().contains(q))
          .toList();
    }
    final acts = {for (final p in visible) p.uuid: activityOf(p)};
    visible.sort((a, b) {
      switch (sort.value) {
        case _Sort.name:
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case _Sort.deadline:
          final da = a.deadline, db = b.deadline;
          if (da == null && db == null) return 0;
          if (da == null) return 1;
          if (db == null) return -1;
          return da.compareTo(db);
        case _Sort.recent:
          final la = acts[a.uuid]!.lastCommit, lb = acts[b.uuid]!.lastCommit;
          if (la == null && lb == null) return b.updatedAt.compareTo(a.updatedAt);
          if (la == null) return 1;
          if (lb == null) return -1;
          return lb.compareTo(la);
      }
    });

    final selectedUuid = masterDetail
        ? (visible.any((p) => p.uuid == selectedId.value) ? selectedId.value : visible.firstOrNull?.uuid)
        : null;

    final weekCommits = acts.values.fold<int>(0, (a, x) => a + x.week);
    final activeCount = acts.values.where((a) => a.level == ActivityLevel.active).length;

    Widget cardFor(Project p) {
      final linked = tasks.where((t) => t.projectId == p.uuid);
      return ProjectCard(
        project: p,
        activity: acts[p.uuid]!,
        unseen: unseenCommitCount(p, commits),
        tasksDone: linked.where((t) => t.isCompleted).length,
        tasksTotal: linked.length,
        selected: masterDetail && selectedUuid == p.uuid,
        onTap: () {
          if (masterDetail) {
            selectedId.value = p.uuid;
          } else {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => ProjectDetailPage(projectUuid: p.uuid)),
            );
          }
        },
      );
    }

    final filters = Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
      SizedBox(
        width: 220,
        child: TextField(
          onChanged: (v) => query.value = v,
          decoration: InputDecoration(
            hintText: 'Search projects',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            isDense: true,
            // Readable box instead of a bare underline when a photo is behind it.
            filled: context.onWallpaper,
            fillColor: context.glassOnWallpaper(Colors.transparent),
          ),
        ),
      ),
      FlowSegmented<ProjectStatus?>(
        value: statusFilter.value,
        options: const {
          null: 'All',
          ProjectStatus.active: 'Active',
          ProjectStatus.planning: 'Planning',
          ProjectStatus.paused: 'Paused',
          ProjectStatus.done: 'Done',
        },
        onChanged: (v) => statusFilter.value = v,
      ),
      PopupMenuButton<_Sort>(
        tooltip: 'Sort',
        onSelected: (s) => sort.value = s,
        itemBuilder: (_) => const [
          PopupMenuItem(value: _Sort.recent, child: Text('Latest commit')),
          PopupMenuItem(value: _Sort.name, child: Text('Name')),
          PopupMenuItem(value: _Sort.deadline, child: Text('Deadline')),
        ],
        child: Chip(
          avatar: const Icon(Icons.sort_rounded, size: 16),
          label: Text(switch (sort.value) {
            _Sort.recent => 'Latest commit',
            _Sort.name => 'Name',
            _Sort.deadline => 'Deadline',
          }),
        ),
      ),
      FilterChip(
        label: const Text('Show hidden'),
        selected: showHidden.value,
        onSelected: (v) => showHidden.value = v,
      ),
    ]);

    Widget banner() {
      if (sync.error != null) {
        return FlowCard(
          color: FlowColors.danger.withValues(alpha: 0.10),
          child: Row(children: [
            const Icon(Icons.error_outline_rounded, color: FlowColors.danger),
            const SizedBox(width: 10),
            Expanded(child: Text(sync.error!, style: const TextStyle(fontSize: 13))),
          ]),
        );
      }
      if (sync.newCommits > 0 && !sync.syncing) {
        return FlowCard(
          color: FlowColors.success.withValues(alpha: 0.10),
          child: Row(children: [
            const Icon(Icons.commit_rounded, color: FlowColors.success),
            const SizedBox(width: 10),
            Text('${sync.newCommits} new commit${sync.newCommits == 1 ? '' : 's'} found',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
        );
      }
      return const SizedBox.shrink();
    }

    Widget list() {
      if (username.isEmpty && projects.isEmpty) {
        return FlowEmptyState(
          icon: Icons.commit_rounded,
          title: 'Connect GitHub',
          message:
              'Add your GitHub username in Settings → GitHub & projects. Flow will import your repos and mark every commit you push.',
          actionLabel: 'Create a project manually',
          onAction: () => showProjectEditor(context),
        );
      }
      if (projects.isEmpty) {
        return FlowEmptyState(
          icon: Icons.folder_open_rounded,
          title: sync.syncing ? 'Importing your repos…' : 'No projects yet',
          message: sync.syncing
              ? 'Reading your GitHub repositories and commits.'
              : 'Press Sync to import your GitHub repos, or create a project manually.',
          actionLabel: 'New project',
          onAction: () => showProjectEditor(context),
        );
      }
      if (visible.isEmpty) {
        return const FlowEmptyState(
          icon: Icons.search_off_rounded,
          title: 'No matching projects',
          message: 'Try a different search or filter.',
        );
      }
      if (masterDetail) {
        return ListView.separated(
          padding: const EdgeInsets.only(bottom: 80),
          itemCount: visible.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (_, i) => cardFor(visible[i]),
        );
      }
      return SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 100),
        child: FlowResponsiveGrid(
          maxColumns: 3,
          children: [for (final p in visible) cardFor(p)],
        ),
      );
    }

    final header = Row(children: [
      if (!isDesktop) ...[
        TextButton.icon(
          onPressed: () =>
              ref.read(activeWorkspaceModeProvider.notifier).state = ActiveWorkspaceMode.normal,
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: const Text('Exit'),
        ),
        const SizedBox(width: 6),
      ],
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Projects',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: context.backdropText(context.flowText), shadows: context.backdropShadows)),
          Text(
            projects.isEmpty
                ? 'Every commit you push, marked and counted'
                : '${projects.where((p) => !p.archived).length} projects · $activeCount active this week · $weekCommits commits',
            style: TextStyle(
                fontSize: 13.5, color: context.backdropMuted(context.flowMuted), shadows: context.backdropShadows),
          ),
        ]),
      ),
      IconButton.filledTonal(
        tooltip: 'Sync GitHub commits',
        onPressed: sync.syncing
            ? null
            : () => ref.read(projectSyncProvider.notifier).syncAll(force: true),
        icon: sync.syncing
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.sync_rounded),
      ),
      const SizedBox(width: 8),
      FilledButton.icon(
        onPressed: () => showProjectEditor(context),
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('New'),
      ),
    ]);

    final pad = isDesktop ? 32.0 : 16.0;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, isDesktop ? 28 : 10, pad, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            header,
            const SizedBox(height: 16),
            banner(),
            if (sync.error != null || (sync.newCommits > 0 && !sync.syncing)) const SizedBox(height: 12),
            filters,
            const SizedBox(height: 16),
            Expanded(
              child: masterDetail
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: 380, child: list()),
                      const SizedBox(width: 20),
                      Expanded(
                        child: selectedUuid == null
                            ? const FlowEmptyState(
                                icon: Icons.touch_app_rounded,
                                title: 'Select a project',
                                message: 'Pick one on the left to see its commits, tasks and focus time.',
                              )
                            : ProjectDetailView(
                                key: ValueKey(selectedUuid),
                                projectUuid: selectedUuid,
                                onClose: () => selectedId.value = null,
                              ),
                      ),
                    ])
                  : list(),
            ),
          ]),
        ),
      ),
    );
  }
}
