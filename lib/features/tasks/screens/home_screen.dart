import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../categories/models/category.dart';
import '../../../core/theme/app_theme.dart';
import '../models/task.dart';
import '../providers/task_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../../../widgets/flow_glass.dart';
import '../../../widgets/flow_motion_ext.dart';
import '../../../widgets/flow_ui.dart';
import '../../../widgets/task_banner_card.dart' hide resolveCategoryLabel;
import '../utils/task_ui_helpers.dart';
import '../utils/recurrence.dart';
import '../widgets/add_task_sheet.dart';
import '../widgets/task_detail_sheet.dart';
import '../widgets/category_dialog.dart';
import 'desktop_home_view.dart';
import '../../../widgets/wallpaper_contrast.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String _selectedCategoryId = 'all';
  String _searchQuery = '';
  bool _showCompleted = true;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 5) return 'Burning the midnight oil';
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _today() {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final n = DateTime.now();
    return '${days[n.weekday - 1]}, ${months[n.month - 1]} ${n.day}';
  }

  void _toggle(Task task) {
    HapticFeedback.lightImpact();
    ref.read(taskListProvider.notifier).toggleTask(task.uuid);
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= 900) {
      return const DesktopHomeView();
    }
    final tasks = ref.watch(taskListProvider);
    final categories = ref.watch(categoryListProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final query = _searchQuery.toLowerCase();
    final now = DateTime.now();



    // Only the current day's tasks appear in the main area
    final todayTasks = tasks.where((t) => isTaskForToday(t, now)).toList();

    final filteredTasks = todayTasks.where((task) {
      final matchesCategory =
          _selectedCategoryId == 'all' || task.categoryIds.contains(_selectedCategoryId);
      final matchesSearch = query.isEmpty ||
          task.title.toLowerCase().contains(query) ||
          (task.notes != null && task.notes!.toLowerCase().contains(query));
      return matchesCategory && matchesSearch;
    }).toList();
    final openTasks = filteredTasks.where((t) => !t.isCompleted).toList();
    final doneTasks = filteredTasks.where((t) => t.isCompleted).toList();

    // Overall progress (unfiltered) for the header card.
    final totalCount = todayTasks.length;
    final doneCount = todayTasks.where((t) => t.isCompleted).length;
    final progress = totalCount == 0 ? 0.0 : doneCount / totalCount;

    final dueToday = todayTasks.where((t) {
      final d = t.dueDate?.toLocal();
      return !t.isCompleted &&
          d != null &&
          d.year == now.year &&
          d.month == now.month &&
          d.day == now.day;
    }).length;

    final featuredTasks = todayTasks
        .where((t) =>
            !t.isCompleted &&
            (t.priority >= 2 || (t.wallpaperPath != null && t.wallpaperPath!.isNotEmpty)))
        .toList();
    final browsing = _searchQuery.isEmpty && _selectedCategoryId == 'all';

    Widget buildTile(Task task, int index) => _TaskTile(
          key: ValueKey(task.uuid),
          index: index,
          task: task,
          categories: categories,
          onToggle: () => _toggle(task),
          onOpen: () => showTaskDetailSheet(context, ref, task),
          onDelete: () => ref.read(taskListProvider.notifier).deleteTask(task.uuid),
        );

    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                // ── Header ──────────────────────────────────────────────
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 12, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _today(),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0,
                                  color: context.onWallpaper ? context.backdropMuted(primary) : context.flowMuted,
                                  shadows: context.backdropShadows,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _greeting(),
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium
                                    ?.copyWith(
                                        fontSize: 28,
                                        color: context.backdropText(context.flowText),
                                        shadows: context.backdropShadows),
                              ),
                            ],
                          ),
                        ),
                        Tooltip(
                          message: 'Manage categories',
                          child: FlowGlass.circle(
                            size: 46,
                            onTap: () => showManageCategoriesDialog(context, ref),
                            child: Icon(Icons.style_rounded, size: 21, color: primary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Progress card ───────────────────────────────────────
                if (browsing)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                      child: _ProgressCard(
                        progress: progress,
                        done: doneCount,
                        total: totalCount,
                        dueToday: dueToday,
                      ),
                    ),
                  ),

                // ── Search ──────────────────────────────────────────────
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                    child: FlowGlass(
                      radius: 20,
                      blur: 20,
                      shadow: false,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) => setState(() => _searchQuery = v),
                        textInputAction: TextInputAction.search,
                        style: TextStyle(fontSize: 14.5),
                        decoration: InputDecoration(
                          hintText: 'Search tasks and notes',
                          prefixIcon: Icon(Icons.search_rounded, color: context.flowMuted),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                  ),
                ),

                // ── Featured carousel ───────────────────────────────────
                if (featuredTasks.isNotEmpty && browsing)
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 24),
                        const FlowSectionLabel('Priority & featured'),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 156,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: featuredTasks.length,
                            itemBuilder: (context, index) {
                              final task = featuredTasks[index];
                              return Container(
                                width: 300,
                                margin: const EdgeInsets.symmetric(horizontal: 4),
                                child: TaskBannerCard(
                                  task: task,
                                  onTap: () => _toggle(task),
                                  onLongPress: () {
                                    HapticFeedback.mediumImpact();
                                    showTaskDetailSheet(context, ref, task);
                                  },
                                  onToggle: () => _toggle(task),
                                  categoryLabel: resolveCategoryLabel(categories, task),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),

                // ── Category filter chips ───────────────────────────────
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 22),
                    child: SizedBox(
                      height: 40,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: categories.length + 1,
                        itemBuilder: (context, index) {
                          final isAll = index == 0;
                          final id = isAll ? 'all' : categories[index - 1].uuid;
                          final name = isAll ? 'All' : categories[index - 1].name;
                          final selected = _selectedCategoryId == id;
                          final tint =
                              isAll ? primary : Color(categories[index - 1].colorValue);
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: _FilterChip(
                              label: name,
                              color: tint,
                              selected: selected,
                              showDot: !isAll,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _selectedCategoryId = id);
                              },
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),

                // ── Lists ───────────────────────────────────────────────
                if (filteredTasks.isEmpty && ref.watch(taskInitialLoadingProvider))
                  const SliverToBoxAdapter(child: FlowTaskSkeleton())
                else if (filteredTasks.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: FlowEmptyState(
                      icon: _searchQuery.isNotEmpty
                          ? Icons.search_off_rounded
                          : Icons.task_alt_rounded,
                      title: _searchQuery.isNotEmpty ? 'No matches' : 'A clear runway',
                      message: _searchQuery.isNotEmpty
                          ? 'Nothing matches “$_searchQuery”. Try a different word.'
                          : 'You have no tasks here yet. Add one and get into flow.',
                      actionLabel: _searchQuery.isEmpty ? 'New task' : null,
                      onAction: _searchQuery.isEmpty
                          ? () => showAddTaskSheet(context, ref)
                          : null,
                    ),
                  )
                else ...[
                  if (openTasks.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 22, bottom: 10),
                        child: FlowSectionLabel('To do · ${openTasks.length}'),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList.builder(
                        itemCount: openTasks.length,
                        itemBuilder: (_, i) => buildTile(openTasks[i], i),
                      ),
                    ),
                  ],
                  if (doneTasks.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 22, bottom: 10),
                        child: InkWell(
                          onTap: () => setState(() => _showCompleted = !_showCompleted),
                          child: FlowSectionLabel(
                            'Done · ${doneTasks.length}',
                            trailing: AnimatedRotation(
                              turns: _showCompleted ? 0 : -0.25,
                              duration: FlowMotion.base,
                              child: Icon(Icons.expand_more_rounded,
                                  size: 20, color: context.backdropMuted(context.flowMuted)),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_showCompleted)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.builder(
                          itemCount: doneTasks.length,
                          itemBuilder: (_, i) => buildTile(doneTasks[i], i),
                        ),
                      ),
                  ],
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 120)),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FlowGlass(
        radius: 30,
        blur: 20,
        tint: primary,
        tintAlpha: 0.92,
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        onTap: () {
          HapticFeedback.mediumImpact();
          showAddTaskSheet(context, ref);
        },
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, size: 24, color: Colors.white),
            SizedBox(width: 8),
            Text('New task',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1)),
          ],
        ),
      ),
    );
  }
}

// ── Header progress card ────────────────────────────────────────────────────

class _ProgressCard extends StatelessWidget {
  final double progress;
  final int done;
  final int total;
  final int dueToday;

  const _ProgressCard({
    required this.progress,
    required this.done,
    required this.total,
    required this.dueToday,
  });

  @override
  Widget build(BuildContext context) {
    final String headline;
    if (total == 0) {
      headline = 'Ready when you are';
    } else if (done == total) {
      headline = 'All caught up!';
    } else if (dueToday > 0) {
      headline = '$dueToday due today';
    } else {
      headline = '${total - done} to go';
    }
    return FlowGlass(
      radius: 28,
      blur: 24,
      tint: context.isDarkMode ? FlowColors.brand : null,
      tintAlpha: context.isDarkMode ? 0.86 : 0.8,
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: TextStyle(
                    color: context.isDarkMode ? Colors.white : context.flowText,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  total == 0
                      ? 'Add your first task to start tracking progress.'
                      : '$done of $total tasks completed',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.82),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FlowProgressRing(
            value: progress,
            label: '${(progress * 100).round()}%',
          ),
        ],
      ),
    );
  }
}

// ── Category chip ───────────────────────────────────────────────────────────

class _FilterChip extends StatelessWidget {
  final String label;
  final Color color;
  final bool selected;
  final bool showDot;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.color,
    required this.selected,
    required this.showDot,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FlowGlass(
      radius: 20,
      blur: 0,
      shadow: selected,
      tint: selected ? color : null,
      tintAlpha: 0.92,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 15),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: selected ? Colors.white : color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? Colors.white : context.flowText,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Task row ────────────────────────────────────────────────────────────────

class _TaskTile extends StatelessWidget {
  final int index;
  final Task task;
  final List<Category> categories;
  final VoidCallback onToggle;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  const _TaskTile({
    super.key,
    required this.index,
    required this.task,
    required this.categories,
    required this.onToggle,
    required this.onOpen,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final hasWallpaper = task.wallpaperPath != null &&
        task.wallpaperPath!.isNotEmpty &&
        File(task.wallpaperPath!).existsSync();

    if (hasWallpaper) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: TaskBannerCard(
          task: task,
          enableTilt: false,
          onTap: onToggle,
          onLongPress: onOpen,
          onToggle: onToggle,
          onDelete: onDelete,
          categoryLabel: resolveCategoryLabel(categories, task),
        ),
      ).flowEntrance(index);
    }

    final accent = resolveCategoryColor(categories, task);
    final overdue = !task.isCompleted &&
        task.dueDate != null &&
        task.dueDate!.toLocal().isBefore(DateTime.now());
    final muted = context.flowMuted;
    final subDone = task.subtasks.where((s) => s.isDone).length;
    final categoryName = resolveCategoryLabel(categories, task);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Slidable(
        key: ValueKey('slide_${task.uuid}'),
        startActionPane: ActionPane(
          motion: const BehindMotion(),
          extentRatio: 0.3,
          children: [
            SlidableAction(
              onPressed: (_) => onToggle(),
              backgroundColor: FlowColors.success,
              foregroundColor: Colors.white,
              icon: task.isCompleted ? Icons.undo_rounded : Icons.check_rounded,
              label: task.isCompleted ? 'Reopen' : 'Complete',
              borderRadius: BorderRadius.circular(FlowRadius.md),
            ),
          ],
        ),
        endActionPane: ActionPane(
          motion: const BehindMotion(),
          extentRatio: 0.26,
          children: [
            SlidableAction(
              onPressed: (_) => onDelete(),
              backgroundColor: FlowColors.danger,
              foregroundColor: Colors.white,
              icon: Icons.delete_rounded,
              label: 'Delete',
              borderRadius: BorderRadius.circular(FlowRadius.md),
            ),
          ],
        ),
        child: AnimatedOpacity(
          duration: FlowMotion.base,
          opacity: task.isCompleted ? 0.6 : 1,
          child: FlowGlass(
            radius: 22,
            blur: 0,
            onTap: onToggle,
            onLongPress: onOpen,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: FlowCheck(
                    checked: task.isCompleted,
                    onTap: onToggle,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          color: task.isCompleted ? muted : context.flowText,
                          decoration: task.isCompleted
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      if (task.notes != null && task.notes!.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          task.notes!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: muted),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (categoryName != null && categoryName.isNotEmpty && categoryName != 'General')
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: accent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  categoryName,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: muted,
                                  ),
                                ),
                              ],
                            ),
                          if (task.dueDate != null)
                            _Meta(
                              icon: overdue
                                  ? Icons.warning_amber_rounded
                                  : Icons.event_rounded,
                              text: formatDate(task.dueDate!),
                              color: overdue ? FlowColors.danger : muted,
                            )
                          else
                            const _Meta(
                              icon: Icons.spa_rounded,
                              text: 'At leisure',
                              color: FlowColors.success,
                            ),
                          if (task.subtasks.isNotEmpty)
                            _Meta(
                              icon: Icons.checklist_rounded,
                              text: '$subDone/${task.subtasks.length}',
                              color: muted,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (task.priority >= 1)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: FlowPill(
                      label: priorityLabel(task.priority),
                      color: priorityTextColor(task.priority),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ).flowEntrance(index);
  }
}

class _Meta extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _Meta({required this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(text,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color)),
      ],
    );
  }
}
