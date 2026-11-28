import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../widgets/flow_glass.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/task.dart';
import '../providers/task_provider.dart';
import '../../categories/models/category.dart';
import '../../categories/providers/category_provider.dart';
import '../../profile/providers/user_profile_provider.dart';
import '../../../main_shell.dart';
import '../widgets/desktop_task_dialog.dart';
import '../widgets/task_detail_sheet.dart';
import 'package:flutter/services.dart';
import '../utils/task_ui_helpers.dart';
import '../utils/recurrence.dart';
import '../../../widgets/flow_motion_ext.dart';
import '../../../widgets/flow_ui.dart';
import '../../../widgets/wallpaper_contrast.dart';

class DesktopHomeView extends ConsumerStatefulWidget {
  const DesktopHomeView({super.key});

  @override
  ConsumerState<DesktopHomeView> createState() => _DesktopHomeViewState();
}

class _DesktopHomeViewState extends ConsumerState<DesktopHomeView> {
  String _selectedCategoryId = 'all';
  String _sortBy = 'Upcoming'; // 'Upcoming', 'Priority', 'Title'
  bool _isGridView = true;
  bool _showCompleted = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 100% Real Live Providers
    final tasks = ref.watch(taskListProvider);
    final categories = ref.watch(categoryListProvider);
    final userProfile = ref.watch(userProfileProvider);
    final priorityFilter = ref.watch(desktopPriorityFilterProvider);
    final categoryFilter = ref.watch(desktopCategoryFilterProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final effectiveCatId = categoryFilter ?? _selectedCategoryId;
    final now = DateTime.now();

    // Only the current day's tasks appear in the main area
    final todayTasks = tasks.where((t) => isTaskForToday(t, now)).toList();

    // Filter tasks based on priority, category, completion, and search
    final activeTasks = todayTasks.where((t) => !t.isCompleted).toList();
    final completedTasks = todayTasks.where((t) => t.isCompleted).toList();
    final baseList = _showCompleted ? todayTasks : activeTasks;

    final filteredTasks = baseList.where((task) {
      if (priorityFilter != null) {
        if (priorityFilter == 2 && task.priority < 2) return false;
        if (priorityFilter == 1 && task.priority != 1) return false;
        if (priorityFilter == 0 && task.priority != 0) return false;
      }
      if (effectiveCatId != 'all' && !task.categoryIds.contains(effectiveCatId)) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final titleMatch = task.title.toLowerCase().contains(q);
        final notesMatch = task.notes?.toLowerCase().contains(q) ?? false;
        if (!titleMatch && !notesMatch) return false;
      }
      return true;
    }).toList();

    // Sort tasks
    if (_sortBy == 'Upcoming') {
      filteredTasks.sort((a, b) {
        if (a.dueDate == null && b.dueDate == null) return 0;
        if (a.dueDate == null) return 1;
        if (b.dueDate == null) return -1;
        return a.dueDate!.compareTo(b.dueDate!);
      });
    } else if (_sortBy == 'Priority') {
      filteredTasks.sort((a, b) => b.priority.compareTo(a.priority));
    } else if (_sortBy == 'Title') {
      filteredTasks.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }

    return Scaffold(
      backgroundColor: Colors.transparent, // app backdrop (wallpaper) shows through
      body: Stack(
        children: [

          // Main Scrollable Dashboard Content
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Top Header Bar (Page Title, Search, Notification, Profile)
              _buildTopHeaderBar(context, isDark, userProfile, filteredTasks.length, priorityFilter, effectiveCatId, categories),

              // 2. Sub-Header Toolbar (Category Dropdown, Sort Dropdown, View Toggles, Add Button)
              _buildFilterToolbar(context, isDark, categories, completedTasks.length, effectiveCatId),

              // 3. Grid / List of Real Tasks or Empty State
              Expanded(
                child: filteredTasks.isEmpty && ref.watch(taskInitialLoadingProvider)
                    ? const FlowTaskSkeleton(grid: true, count: 6)
                    : filteredTasks.isEmpty
                    ? _buildEmptyState(context, isDark, tasks.isEmpty)
                    : (_isGridView
                        ? _buildTasksGrid(filteredTasks, categories, userProfile, isDark)
                        : _buildTasksList(filteredTasks, categories, userProfile, isDark)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTopHeaderBar(
    BuildContext context,
    bool isDark,
    dynamic userProfile,
    int totalCount,
    int? priorityFilter,
    String effectiveCatId,
    List<Category> categories,
  ) {
    String pageTitle = 'Tasks';
    if (priorityFilter == 2) pageTitle = 'High Priority Tasks';
    if (priorityFilter == 1) pageTitle = 'Medium Priority Tasks';
    if (priorityFilter == 0) pageTitle = 'Low Priority Tasks';
    if (effectiveCatId != 'all') {
      final matchingCat = categories.where((c) => c.uuid == effectiveCatId).firstOrNull;
      if (matchingCat != null) {
        pageTitle = '${matchingCat.name} Tasks';
      }
    }

    final userName = (userProfile.name as String).isNotEmpty ? userProfile.name as String : 'User';
    final userInitial = userName[0].toUpperCase();

    return Container(
      padding: const EdgeInsets.fromLTRB(36, 28, 36, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left: Page Title + Active Tasks Counter Badge
          Text(
            pageTitle,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: context.backdropText(isDark ? Colors.white : const Color(0xFF0F172A)),
              shadows: context.backdropShadows,
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E212B) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$totalCount ${totalCount == 1 ? 'task' : 'tasks'}',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : const Color(0xFF64748B),
              ),
            ),
          ),
          const Spacer(),

          // Right Item 1: Pill Search Bar
          Container(
            width: 240,
            height: 42,
            decoration: flowGlassDecoration(context, radius: 24),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val),
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                color: isDark ? Colors.white : const Color(0xFF1E293B),
              ),
              decoration: InputDecoration(
                hintText: 'Search tasks...',
                hintStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: Color(0xFF94A3B8),
                ),
                prefixIcon: Center(
                  widthFactor: 1.0,
                  child: CustomPaint(
                    size: const Size(16, 16),
                    painter: _SearchMagnifierPainter(color: const Color(0xFF94A3B8)),
                  ),
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 16),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 14),

          // Right Item 2: Notification Bell Button with Red Dot Badge
          Container(
            width: 42,
            height: 42,
            decoration: flowGlassDecoration(context, radius: 12),
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size(18, 18),
                  painter: _NotificationBellPainter(
                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                  ),
                ),
                Positioned(
                  top: 9,
                  right: 9,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: Color(0xFFEF4444),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),

          // Right Item 3: Real User Profile Pill
          Container(
            height: 42,
            padding: const EdgeInsets.fromLTRB(6, 4, 12, 4),
            decoration: flowGlassDecoration(context, radius: 24),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: const Color(0xFF7C3AED),
                  child: Text(
                    userInitial,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  userName,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(width: 6),
                CustomPaint(
                  size: const Size(10, 6),
                  painter: _ChevronDownPainter(
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterToolbar(
    BuildContext context,
    bool isDark,
    List<Category> categories,
    int completedCount,
    String effectiveCatId,
  ) {
    final selectedCategory = categories.where((c) => c.uuid == effectiveCatId).firstOrNull;
    final categoryDisplayName = effectiveCatId == 'all' ? 'All' : (selectedCategory?.name ?? 'Category');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 12),
      child: Row(
        children: [
          // Dropdown 1: Category Selector
          PopupMenuButton<String>(
            onSelected: (catId) {
              setState(() => _selectedCategoryId = catId);
              ref.read(desktopCategoryFilterProvider.notifier).state = catId == 'all' ? null : catId;
            },
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'all',
                child: Row(
                  children: [
                    Icon(Icons.category_rounded, size: 16, color: Color(0xFF64748B)),
                    SizedBox(width: 8),
                    Text('All Categories'),
                  ],
                ),
              ),
              ...categories.map((c) => PopupMenuItem(
                    value: c.uuid,
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: Color(c.colorValue),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(c.name),
                      ],
                    ),
                  )),
            ],
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: context.glassOnWallpaper(isDark ? const Color(0x2BFFFFFF) : const Color(0xB8FFFFFF)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Category',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    categoryDisplayName,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(width: 6),
                  CustomPaint(
                    size: const Size(10, 6),
                    painter: _ChevronDownPainter(
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Dropdown 2: Sort By Selector
          PopupMenuButton<String>(
            onSelected: (sort) => setState(() => _sortBy = sort),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            itemBuilder: (ctx) => [
              const PopupMenuItem(value: 'Upcoming', child: Text('Due Date (Upcoming)')),
              const PopupMenuItem(value: 'Priority', child: Text('Priority (Highest First)')),
              const PopupMenuItem(value: 'Title', child: Text('Title (Alphabetical)')),
            ],
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: context.glassOnWallpaper(isDark ? const Color(0x2BFFFFFF) : const Color(0xB8FFFFFF)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Sort by',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _sortBy,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(width: 6),
                  CustomPaint(
                    size: const Size(10, 6),
                    painter: _ChevronDownPainter(
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Completed Toggle Chip
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _showCompleted = !_showCompleted),
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: _showCompleted
                    ? (isDark ? const Color(0xFF1E3A2F) : const Color(0xFFECFDF5))
                    : context.glassOnWallpaper(isDark ? const Color(0x2BFFFFFF) : const Color(0xB8FFFFFF)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _showCompleted
                      ? const Color(0xFF10B981)
                      : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _showCompleted ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    size: 15,
                    color: _showCompleted ? const Color(0xFF10B981) : const Color(0xFF94A3B8),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Completed ($completedCount)',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12.5,
                      fontWeight: _showCompleted ? FontWeight.w700 : FontWeight.w500,
                      color: _showCompleted
                          ? const Color(0xFF10B981)
                          : (isDark ? Colors.white70 : const Color(0xFF64748B)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),

          // View Toggles: Grid [::] and List [=]
          Container(
            height: 40,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E212B) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => setState(() => _isGridView = true),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: _isGridView
                          ? (isDark ? const Color(0xFF2D3342) : Colors.white)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                      boxShadow: _isGridView
                          ? [
                              const BoxShadow(
                                color: Color(0x0C000000),
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Center(
                      child: CustomPaint(
                        size: const Size(14, 14),
                        painter: _GridSquaresPainter(
                          color: _isGridView
                              ? (isDark ? Colors.white : const Color(0xFF0F172A))
                              : const Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => _isGridView = false),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: !_isGridView
                          ? (isDark ? const Color(0xFF2D3342) : Colors.white)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                      boxShadow: !_isGridView
                          ? [
                              const BoxShadow(
                                color: Color(0x0C000000),
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Center(
                      child: CustomPaint(
                        size: const Size(14, 10),
                        painter: _ListLinesPainter(
                          color: !_isGridView
                              ? (isDark ? Colors.white : const Color(0xFF0F172A))
                              : const Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),

          // Primary Button: + Add New Project / Task (Real Isar Dialog)
          ElevatedButton.icon(
            onPressed: () => showDesktopAddTaskDialog(context, ref),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: CustomPaint(
              size: const Size(14, 14),
              painter: const _PlusIconPainter(color: Colors.white),
            ),
            label: const Text(
              'Add New Task',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTasksGrid(
    List<Task> tasks,
    List<Category> categories,
    dynamic userProfile,
    bool isDark,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 900 ? 3 : (constraints.maxWidth > 650 ? 2 : 1);
        final horizontalPadding = constraints.maxWidth > 900 ? 36.0 : 20.0;

        return GridView.builder(
          padding: EdgeInsets.fromLTRB(horizontalPadding, 10, horizontalPadding, 32),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 18,
            mainAxisSpacing: 18,
            childAspectRatio: 1.34,
          ),
          itemCount: tasks.length,
          itemBuilder: (context, index) {
            return _buildRealTaskCard(tasks[index], categories, userProfile, isDark)
                .flowEntrance(index);
          },
        );
      },
    );
  }

  Widget _buildTasksList(
    List<Task> tasks,
    List<Category> categories,
    dynamic userProfile,
    bool isDark,
  ) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(36, 12, 36, 36),
      itemCount: tasks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        return _buildRealTaskCard(tasks[index], categories, userProfile, isDark, isList: true)
            .flowEntrance(index);
      },
    );
  }

  Widget _buildRealTaskCard(
    Task task,
    List<Category> categories,
    dynamic userProfile,
    bool isDark, {
    bool isList = false,
  }) {
    // Resolve real category details
    final primaryCat = categories.where((c) => task.categoryIds.contains(c.uuid)).firstOrNull;
    final catColor = primaryCat != null ? Color(primaryCat.colorValue) : const Color(0xFF7C3AED);
    final catName = primaryCat != null ? primaryCat.name : 'General';

    // Subtask count
    final totalSubtasks = task.subtasks.length;
    final completedSubtasks = task.subtasks.where((s) => s.isDone).length;

    // Due date
    final dueDateStr = task.dueDate != null
        ? DateFormat('d MMM, yyyy').format(task.dueDate!)
        : 'No due date';

    final isOverdue = task.dueDate != null &&
        task.dueDate!.isBefore(DateTime.now()) &&
        !task.isCompleted;

    final userName = (userProfile.name as String).isNotEmpty ? userProfile.name as String : 'User';
    final userInitial = userName[0].toUpperCase();

    final hasWallpaper = task.wallpaperPath != null &&
        task.wallpaperPath!.isNotEmpty &&
        File(task.wallpaperPath!).existsSync();
    final double alignmentY = task.wallpaperOffsetY.clamp(-1.0, 1.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          HapticFeedback.lightImpact();
          ref.read(taskListProvider.notifier).toggleTask(task.uuid);
        },
        onLongPress: () {
          HapticFeedback.mediumImpact();
          showTaskDetailSheet(context, ref, task);
        },
        // Right-click: the desktop equivalent of mobile swipe actions.
        onSecondaryTapDown: (d) => _showTaskContextMenu(task, d.globalPosition),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: flowGlassDecoration(context, radius: 18),
          child: Stack(
            children: [
              // Custom Panel Background Image (panel bg img)
              if (hasWallpaper) ...[
                Positioned.fill(
                  child: Image.file(
                    File(task.wallpaperPath!),
                    fit: BoxFit.cover,
                    alignment: Alignment(0.0, alignmentY),
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
                // Frosted wash so typography remains ultra sharp
                Positioned.fill(
                  child: Container(
                    color: (isDark ? const Color(0xFF191C26) : Colors.white)
                        .withValues(alpha: 0.85),
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
              // Row 1: Real Category Icon Container & Real Completion Toggle
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: catColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: _buildCategoryVectorIcon(primaryCat?.iconName, catColor),
                    ),
                  ),
                  // Real Interactive Checkbox
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => ref.read(taskListProvider.notifier).toggleTask(task.uuid),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: task.isCompleted ? const Color(0xFF22C55E) : Colors.transparent,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: task.isCompleted
                              ? const Color(0xFF22C55E)
                              : const Color(0xFFCBD5E1),
                          width: 1.8,
                        ),
                      ),
                      child: task.isCompleted
                          ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                          : null,
                    ),
                  ),
                ],
              ),

              // Row 2: Title and Category Pill Tag
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      task.title,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14.0,
                        fontWeight: FontWeight.w700,
                        decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                        color: task.isCompleted
                            ? (isDark ? Colors.white38 : const Color(0xFF94A3B8))
                            : (isDark ? Colors.white : const Color(0xFF0F172A)),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: catColor.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: catColor.withOpacity(0.3),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      catName,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: catColor,
                      ),
                    ),
                  ),
                ],
              ),

              // Row 3: Stats Shelf (Subtasks count, Real Priority, Real Due Date)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF13161F) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildMetricColumn(
                      totalSubtasks > 0 ? 'Subtasks' : 'Status',
                      totalSubtasks > 0
                          ? '$completedSubtasks/$totalSubtasks'
                          : (task.isCompleted ? 'Done' : 'Active'),
                      isDark,
                    ),
                    _buildMetricColumn(
                      'Priority',
                      priorityLabel(task.priority),
                      isDark,
                      valueColor: priorityTextColor(task.priority),
                    ),
                    _buildMetricColumn(
                      'Due on',
                      dueDateStr,
                      isDark,
                      valueColor: isOverdue ? const Color(0xFFEF4444) : null,
                    ),
                  ],
                ),
              ),

              // Row 4: Avatar Stack & Task Metadata Indicators
              Row(
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: catColor,
                    child: Text(
                      userInitial,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (totalSubtasks > 0)
                    Text(
                      '$completedSubtasks of $totalSubtasks done',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white60 : const Color(0xFF64748B),
                      ),
                    ),
                  const Spacer(),
                  if (task.notes != null && task.notes!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Icon(
                        Icons.notes_rounded,
                        size: 15,
                        color: isDark ? Colors.white54 : const Color(0xFF94A3B8),
                      ),
                    ),
                  if (task.reminderAt != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Icon(
                        Icons.alarm_rounded,
                        size: 15,
                        color: isDark ? Colors.white54 : const Color(0xFF94A3B8),
                      ),
                    ),
                  if (hasWallpaper)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Icon(
                        Icons.image_outlined,
                        size: 15,
                        color: isDark ? Colors.white70 : const Color(0xFF64748B),
                      ),
                    ),
                  if (task.soundPath != null && task.soundPath!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Icon(
                        Icons.music_note_rounded,
                        size: 15,
                        color: isDark ? Colors.white70 : const Color(0xFF64748B),
                      ),
                    ),
                  if (isOverdue)
                    Container(
                      margin: const EdgeInsets.only(left: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Overdue',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  ),
),
);
}

  Widget _buildMetricColumn(
    String label,
    String value,
    bool isDark, {
    Color? valueColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: Color(0xFF94A3B8),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: valueColor ?? (isDark ? Colors.white : const Color(0xFF0F172A)),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context, bool isDark, bool noTasksAtAll) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: const Color(0xFFF3E8FF),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Center(
              child: CustomPaint(
                size: const Size(36, 36),
                painter: _SparkleStarPainter(color: const Color(0xFF7C3AED)),
              ),
            ),
          ).flowPopIn(),
          const SizedBox(height: 20),
          Text(
            noTasksAtAll ? 'All clear! No tasks yet' : 'No tasks match current filter',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: context.backdropText(isDark ? Colors.white : const Color(0xFF0F172A)),
              shadows: context.backdropShadows,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            noTasksAtAll
                ? 'Click "+ Add New Task" to create your first deliverable.'
                : 'Try adjusting your search query, priority, or category filters.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              color: context.backdropMuted(const Color(0xFF64748B)),
              shadows: context.backdropShadows,
            ),
          ),
          const SizedBox(height: 20),
          if (noTasksAtAll)
            ElevatedButton.icon(
              onPressed: () => showDesktopAddTaskDialog(context, ref),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: CustomPaint(
                size: const Size(14, 14),
                painter: const _PlusIconPainter(color: Colors.white),
              ),
              label: const Text(
                'Add First Task',
                style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600),
              ),
            )
          else
            OutlinedButton(
              onPressed: () {
                setState(() {
                  _searchController.clear();
                  _searchQuery = '';
                  _selectedCategoryId = 'all';
                  _showCompleted = false;
                });
                ref.read(desktopPriorityFilterProvider.notifier).state = null;
                ref.read(desktopCategoryFilterProvider.notifier).state = null;
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF7C3AED),
                side: const BorderSide(color: Color(0xFF7C3AED)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Reset All Filters'),
            ),
        ],
      ),
    );
  }

  Future<void> _showTaskContextMenu(Task task, Offset position) async {
    HapticFeedback.selectionClick();
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(position.dx, position.dy, position.dx, position.dy),
      items: [
        PopupMenuItem(
          value: 'toggle',
          child: Row(children: [
            Icon(task.isCompleted ? Icons.undo_rounded : Icons.check_rounded, size: 18),
            const SizedBox(width: 10),
            Text(task.isCompleted ? 'Reopen' : 'Complete'),
          ]),
        ),
        const PopupMenuItem(
          value: 'edit',
          child: Row(children: [
            Icon(Icons.edit_rounded, size: 18),
            SizedBox(width: 10),
            Text('Edit details'),
          ]),
        ),
        const PopupMenuItem(
          value: 'delete',
          child: Row(children: [
            Icon(Icons.delete_rounded, size: 18, color: Color(0xFFEF4444)),
            SizedBox(width: 10),
            Text('Delete', style: TextStyle(color: Color(0xFFEF4444))),
          ]),
        ),
      ],
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'toggle':
        ref.read(taskListProvider.notifier).toggleTask(task.uuid);
      case 'edit':
        showTaskDetailSheet(context, ref, task);
      case 'delete':
        ref.read(taskListProvider.notifier).deleteTask(task.uuid);
    }
  }

  Widget _buildCategoryVectorIcon(String? iconName, Color color) {
    switch (iconName?.toLowerCase()) {
      case 'work':
      case 'business':
        return Icon(Icons.work_outline_rounded, color: color, size: 20);
      case 'focus':
      case 'bolt':
        return Icon(Icons.bolt_rounded, color: color, size: 22);
      case 'star':
        return Icon(Icons.star_outline_rounded, color: color, size: 22);
      case 'school':
      case 'study':
        return Icon(Icons.school_outlined, color: color, size: 20);
      case 'shopping':
      case 'cart':
        return Icon(Icons.shopping_bag_outlined, color: color, size: 20);
      case 'code':
      case 'dev':
        return Icon(Icons.terminal_rounded, color: color, size: 20);
      default:
        return CustomPaint(
          size: const Size(20, 20),
          painter: _SparkleStarPainter(color: color),
        );
    }
  }
}

class _SparkleStarPainter extends CustomPainter {
  final Color color;
  const _SparkleStarPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final path = Path();
    final cx = size.width / 2;
    final cy = size.height / 2;
    final w = size.width;
    final h = size.height;

    path.moveTo(cx, 0);
    path.quadraticBezierTo(cx, cy, w, cy);
    path.quadraticBezierTo(cx, cy, cx, h);
    path.quadraticBezierTo(cx, cy, 0, cy);
    path.quadraticBezierTo(cx, cy, cx, 0);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SearchMagnifierPainter extends CustomPainter {
  final Color color;
  const _SearchMagnifierPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    final cx = size.width * 0.42;
    final cy = size.height * 0.42;
    final r = size.width * 0.32;

    canvas.drawCircle(Offset(cx, cy), r, strokePaint);

    const angle = 45 * 3.141592653589793 / 180;
    final x1 = cx + r * math.cos(angle);
    final y1 = cy + r * math.sin(angle);
    final x2 = size.width * 0.9;
    final y2 = size.height * 0.9;

    canvas.drawLine(Offset(x1, y1), Offset(x2, y2), strokePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _NotificationBellPainter extends CustomPainter {
  final Color color;
  const _NotificationBellPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;

    final path = Path();
    path.moveTo(w * 0.5, h * 0.15);
    path.cubicTo(w * 0.3, h * 0.15, w * 0.25, h * 0.55, w * 0.15, h * 0.72);
    path.lineTo(w * 0.85, h * 0.72);
    path.cubicTo(w * 0.75, h * 0.55, w * 0.7, h * 0.15, w * 0.5, h * 0.15);
    path.close();

    path.moveTo(w * 0.42, h * 0.78);
    path.quadraticBezierTo(w * 0.5, h * 0.92, w * 0.58, h * 0.78);

    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ChevronDownPainter extends CustomPainter {
  final Color color;
  const _ChevronDownPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    path.moveTo(size.width * 0.15, size.height * 0.32);
    path.lineTo(size.width * 0.5, size.height * 0.68);
    path.lineTo(size.width * 0.85, size.height * 0.32);

    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GridSquaresPainter extends CustomPainter {
  final Color color;
  const _GridSquaresPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final sq = size.width * 0.38;
    final gap = size.width * 0.24;

    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, sq, sq), const Radius.circular(2)), fillPaint);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(sq + gap, 0, sq, sq), const Radius.circular(2)), fillPaint);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, sq + gap, sq, sq), const Radius.circular(2)), fillPaint);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(sq + gap, sq + gap, sq, sq), const Radius.circular(2)), fillPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ListLinesPainter extends CustomPainter {
  final Color color;
  const _ListLinesPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final w = size.width;
    canvas.drawLine(Offset(0, size.height * 0.25), Offset(w, size.height * 0.25), strokePaint);
    canvas.drawLine(Offset(0, size.height * 0.55), Offset(w, size.height * 0.55), strokePaint);
    canvas.drawLine(Offset(0, size.height * 0.85), Offset(w, size.height * 0.85), strokePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PlusIconPainter extends CustomPainter {
  final Color color;
  const _PlusIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final w = size.width;
    final h = size.height;
    canvas.drawLine(Offset(w * 0.5, h * 0.15), Offset(w * 0.5, h * 0.85), strokePaint);
    canvas.drawLine(Offset(w * 0.15, h * 0.5), Offset(w * 0.85, h * 0.5), strokePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
