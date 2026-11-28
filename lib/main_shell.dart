import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:flutter/services.dart';
import 'dart:ui' show ImageFilter;
import 'core/theme/app_theme.dart';
import 'widgets/flow_glass.dart';
import 'core/theme/theme_provider.dart';
import 'features/tasks/screens/home_screen.dart';
import 'features/tasks/screens/kanban_screen.dart';
import 'features/calendar/screens/calendar_screen.dart';
import 'features/ai/screens/flow_ai_screen.dart';
import 'features/ai/widgets/pookie_avatar.dart';
import 'features/settings/screens/settings_screen.dart';
import 'features/projects/screens/projects_workspace_screen.dart';
import 'features/coding/screens/coding_workspace_screen.dart';
import 'features/tasks/providers/task_provider.dart';
import 'features/tasks/utils/recurrence.dart';
import 'features/analytics/analytics_screen.dart';
import 'features/projects/providers/project_provider.dart';
import 'services/notification_service.dart';
import 'widgets/wallpaper_contrast.dart';

enum ActiveWorkspaceMode {
  normal,
  projects,
  coding,
}

final activeWorkspaceModeProvider =
    StateProvider<ActiveWorkspaceMode>((ref) => ActiveWorkspaceMode.normal);

final shellTabIndexProvider = StateProvider<int>((ref) => 0);

final sidebarCollapsedProvider = StateProvider<bool>((ref) => false);

final desktopPriorityFilterProvider = StateProvider<int?>((ref) => null);
final desktopCategoryFilterProvider = StateProvider<String?>((ref) => null);

class MainShell extends HookConsumerWidget {
  const MainShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaceMode = ref.watch(activeWorkspaceModeProvider);
    final currentIndex = ref.watch(shellTabIndexProvider);
    final theme = ref.watch(themeProvider);
    final isDark = theme.isDark;

    final lifecycleState = useAppLifecycleState();

    useEffect(() {
      // Safely request notification permissions once UI is mounted and visible
      NotificationService.requestNotificationPermissions();
      return null;
    }, const []);

    useEffect(() {
      if (lifecycleState == AppLifecycleState.resumed || lifecycleState == null) {
        // App is in foreground: check once for any active alerts and check recurring rollover
        NotificationService.checkActiveAlerts();
        ref.read(taskListProvider.notifier).reloadTasks();
        // Pull new GitHub commits (throttled to once per 5 minutes).
        ref.read(projectSyncProvider.notifier).syncAll();
      } else if (lifecycleState == AppLifecycleState.paused ||
          lifecycleState == AppLifecycleState.inactive ||
          lifecycleState == AppLifecycleState.detached) {
        // App is in background/paused: immediately release audio hardware to enter deep sleep
        NotificationService.onAppBackgrounded();
      }
      return null;
    }, [lifecycleState]);

    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 800;

    const screens = [
      HomeScreen(),
      KanbanScreen(),
      CalendarScreen(),
      FlowAiScreen(),
      SettingsScreen(),
      AnalyticsScreen(), // desktop-only tab; on mobile it is pushed from Settings
    ];

    Widget contentBody;
    if (workspaceMode == ActiveWorkspaceMode.projects) {
      contentBody = const ProjectsWorkspaceScreen();
    } else if (workspaceMode == ActiveWorkspaceMode.coding) {
      contentBody = const CodingWorkspaceScreen();
    } else if (isDesktop) {
      contentBody = screens[currentIndex.clamp(0, screens.length - 1)];
    } else {
      contentBody = _FadeIndexedStack(index: currentIndex.clamp(0, 4), children: screens.sublist(0, 5));
    }

    final mainContentWithAlert = Stack(
      children: [
        contentBody,
        ValueListenableBuilder<String?>(
          valueListenable: NotificationService.activeAlertTitle,
          builder: (context, alertTitle, _) {
            if (alertTitle == null) return const SizedBox.shrink();
            return Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              left: 16,
              right: 16,
              child: Material(
                elevation: 8,
                borderRadius: BorderRadius.circular(16),
                color: isDark ? const Color(0xFF261D1D) : const Color(0xFFFFF5F5),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.5),
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.notifications_active_rounded,
                          color: Colors.redAccent,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              alertTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : const Color(0xFF191C1D),
                              ),
                            ),
                            Text(
                              'Alert sound is currently playing',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () async {
                          await NotificationService.stopActiveSoundNotifications();
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.stop_rounded, size: 16),
                        label: const Text(
                          'Stop Sound',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );

    if (isDesktop) {
      return Scaffold(
        body: Row(
          children: [
            DesktopNavigationSidebar(
              selectedIndex: currentIndex,
              workspaceMode: workspaceMode,
              isDark: isDark,
              onTabSelected: (index) {
                ref.read(activeWorkspaceModeProvider.notifier).state = ActiveWorkspaceMode.normal;
                ref.read(shellTabIndexProvider.notifier).state = index;
              },
              onWorkspaceSelected: (mode) {
                ref.read(activeWorkspaceModeProvider.notifier).state = mode;
              },
            ),
            Expanded(child: mainContentWithAlert),
          ],
        ),
      );
    }

    if (workspaceMode != ActiveWorkspaceMode.normal) {
      // Full-screen workspace on mobile. Android back returns to the normal
      // shell instead of leaving the app, and the alarm banner stays visible.
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            ref.read(activeWorkspaceModeProvider.notifier).state = ActiveWorkspaceMode.normal;
          }
        },
        child: Scaffold(body: mainContentWithAlert),
      );
    }

    return Scaffold(
      body: mainContentWithAlert,
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: FlowGlass(
            radius: 32,
            blur: 28,
            child: NavigationBar(
              selectedIndex: currentIndex,
              onDestinationSelected: (index) {
                HapticFeedback.selectionClick();
                ref.read(shellTabIndexProvider.notifier).state = index;
              },
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.checklist_rounded),
                  selectedIcon: Icon(Icons.checklist_rounded),
                  label: 'Tasks',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.view_kanban_outlined),
                  selectedIcon: Icon(Icons.view_kanban_rounded),
                  label: 'Board',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  selectedIcon: Icon(Icons.calendar_month_rounded),
                  label: 'Calendar',
                ),
                NavigationDestination(
                  icon: _FlowNavIconWithSwipe(isAnimated: false, ref: ref),
                  selectedIcon: _FlowNavIconWithSwipe(
                    isAnimated: true,
                    showBadge: true,
                    ref: ref,
                  ),
                  label: 'Flow',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.settings_outlined),
                  selectedIcon: Icon(Icons.settings_rounded),
                  label: 'Settings',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Desktop left sidebar navigation designed to match the Versa UI specification
class DesktopNavigationSidebar extends ConsumerWidget {
  final int selectedIndex;
  final ActiveWorkspaceMode workspaceMode;
  final bool isDark;
  final ValueChanged<int> onTabSelected;
  final ValueChanged<ActiveWorkspaceMode> onWorkspaceSelected;

  const DesktopNavigationSidebar({
    super.key,
    required this.selectedIndex,
    required this.workspaceMode,
    required this.isDark,
    required this.onTabSelected,
    required this.onWorkspaceSelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Over a wallpaper the sidebar turns nearly solid so its labels stay readable.
    final bgColor = context.glassOnWallpaper(isDark ? const Color(0x9913151D) : const Color(0x99FFFFFF));
    final borderColor = isDark ? Colors.white12 : const Color(0xFFF1F5F9);

    // Real live data from TaskListProvider and CategoryProvider
    final tasks = ref.watch(taskListProvider);
    final todayTasks = tasks.where((t) => isTaskForToday(t)).toList();
    final activeTasks = todayTasks.where((t) => !t.isCompleted).toList();
    final highCount = activeTasks.where((t) => t.priority >= 2).length;
    final medCount = activeTasks.where((t) => t.priority == 1).length;
    final lowCount = activeTasks.where((t) => t.priority == 0).length;
    final activePriorityFilter = ref.watch(desktopPriorityFilterProvider);
    final activeCategoryFilter = ref.watch(desktopCategoryFilterProvider);
    final collapsed = ref.watch(sidebarCollapsedProvider);

    return ClipRect(
      child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
      child: AnimatedContainer(
      duration: FlowMotion.base,
      curve: FlowMotion.curve,
      width: collapsed ? 76 : 248,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(
          right: BorderSide(color: borderColor, width: 1.2),
        ),
      ),
      child: _SidebarCompact(
        compact: collapsed,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. App Header: emblem + wordmark + collapse toggle
          Padding(
            padding: EdgeInsets.fromLTRB(collapsed ? 0 : 20, 18, collapsed ? 0 : 12, 14),
            child: collapsed
                ? Center(
                    child: Tooltip(
                      message: 'Expand sidebar',
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () =>
                            ref.read(sidebarCollapsedProvider.notifier).state = false,
                        child: const _FlowEmblem(),
                      ),
                    ),
                  )
                : Row(
                    children: [
                      const _FlowEmblem(),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Flow',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.2,
                                color: context.flowText,
                              ),
                            ),
                            Text(
                              'Workspace',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11,
                                fontWeight: FontWeight.w400,
                                letterSpacing: 0.0,
                                color: context.flowMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () =>
                            ref.read(sidebarCollapsedProvider.notifier).state = true,
                        tooltip: 'Collapse sidebar',
                        icon: Icon(Icons.keyboard_double_arrow_left_rounded,
                            size: 20, color: context.flowMuted),
                      ),
                    ],
                  ),
          ),

          // 2. Navigation Items (CORE VIEWS, WORKSPACES, PRIORITIES, CATEGORIES)
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(horizontal: collapsed ? 12 : 14),
              children: [
                _buildSectionHeader('Views', isDark, collapsed),
                _SidebarItem(
                  iconName: 'tasks',
                  label: 'Tasks',
                  badge: activeTasks.isNotEmpty ? '${activeTasks.length}' : null,
                  isSelected: workspaceMode == ActiveWorkspaceMode.normal && selectedIndex == 0 && activePriorityFilter == null && activeCategoryFilter == null,
                  isDark: isDark,
                  onTap: () {
                    ref.read(desktopPriorityFilterProvider.notifier).state = null;
                    ref.read(desktopCategoryFilterProvider.notifier).state = null;
                    onTabSelected(0);
                  },
                ),
                _SidebarItem(
                  iconName: 'kanban',
                  label: 'Kanban',
                  isSelected: workspaceMode == ActiveWorkspaceMode.normal && selectedIndex == 1,
                  isDark: isDark,
                  onTap: () {
                    ref.read(desktopPriorityFilterProvider.notifier).state = null;
                    ref.read(desktopCategoryFilterProvider.notifier).state = null;
                    onTabSelected(1);
                  },
                ),
                _SidebarItem(
                  iconName: 'calendar',
                  label: 'Calendar',
                  isSelected: workspaceMode == ActiveWorkspaceMode.normal && selectedIndex == 2,
                  isDark: isDark,
                  onTap: () {
                    ref.read(desktopPriorityFilterProvider.notifier).state = null;
                    ref.read(desktopCategoryFilterProvider.notifier).state = null;
                    onTabSelected(2);
                  },
                ),
                _SidebarItem(
                  iconName: 'ai',
                  label: 'Flow AI',
                  badge: 'AI',
                  isSelected: workspaceMode == ActiveWorkspaceMode.normal && selectedIndex == 3,
                  isDark: isDark,
                  onTap: () {
                    ref.read(desktopPriorityFilterProvider.notifier).state = null;
                    ref.read(desktopCategoryFilterProvider.notifier).state = null;
                    onTabSelected(3);
                  },
                ),
                _SidebarItem(
                  iconName: 'analytics',
                  label: 'Analytics',
                  isSelected: workspaceMode == ActiveWorkspaceMode.normal && selectedIndex == 5,
                  isDark: isDark,
                  onTap: () {
                    ref.read(desktopPriorityFilterProvider.notifier).state = null;
                    ref.read(desktopCategoryFilterProvider.notifier).state = null;
                    onTabSelected(5);
                  },
                ),
                const SizedBox(height: 10),
                _buildSectionHeader('Workspaces', isDark, collapsed),
                _SidebarItem(
                  iconName: 'projects',
                  label: 'Projects',
                  isSelected: workspaceMode == ActiveWorkspaceMode.projects,
                  isDark: isDark,
                  onTap: () => onWorkspaceSelected(ActiveWorkspaceMode.projects),
                ),
                _SidebarItem(
                  iconName: 'code',
                  label: 'Coding & Git',
                  isSelected: workspaceMode == ActiveWorkspaceMode.coding,
                  isDark: isDark,
                  onTap: () => onWorkspaceSelected(ActiveWorkspaceMode.coding),
                ),
                const SizedBox(height: 10),
                _buildSectionHeader('Priorities', isDark, collapsed),
                _SidebarItem(
                  customLeading: const CustomPaint(
                    size: Size(16, 16),
                    painter: _RibbonTagPainter(color: Color(0xFFEF4444)),
                  ),
                  label: 'High Priority',
                  badge: highCount > 0 ? '$highCount' : null,
                  isSelected: workspaceMode == ActiveWorkspaceMode.normal && selectedIndex == 0 && activePriorityFilter == 2,
                  isDark: isDark,
                  activeBgColor: const Color(0xFFFEF2F2),
                  activeTextColor: const Color(0xFFDC2626),
                  accentColor: const Color(0xFFDC2626),
                  onTap: () {
                    ref.read(desktopPriorityFilterProvider.notifier).state = 2;
                    ref.read(desktopCategoryFilterProvider.notifier).state = null;
                    onTabSelected(0);
                  },
                ),
                _SidebarItem(
                  customLeading: const CustomPaint(
                    size: Size(16, 16),
                    painter: _RibbonTagPainter(color: Color(0xFFF59E0B)),
                  ),
                  label: 'Medium Priority',
                  badge: medCount > 0 ? '$medCount' : null,
                  isSelected: workspaceMode == ActiveWorkspaceMode.normal && selectedIndex == 0 && activePriorityFilter == 1,
                  isDark: isDark,
                  activeBgColor: const Color(0xFFFFFBEB),
                  activeTextColor: const Color(0xFFD97706),
                  accentColor: const Color(0xFFD97706),
                  onTap: () {
                    ref.read(desktopPriorityFilterProvider.notifier).state = 1;
                    ref.read(desktopCategoryFilterProvider.notifier).state = null;
                    onTabSelected(0);
                  },
                ),
                _SidebarItem(
                  customLeading: const CustomPaint(
                    size: Size(16, 16),
                    painter: _RibbonTagPainter(color: Color(0xFF64748B)),
                  ),
                  label: 'Low Priority',
                  badge: lowCount > 0 ? '$lowCount' : null,
                  isSelected: workspaceMode == ActiveWorkspaceMode.normal && selectedIndex == 0 && activePriorityFilter == 0,
                  isDark: isDark,
                  activeBgColor: const Color(0xFFF8FAFC),
                  activeTextColor: const Color(0xFF475569),
                  accentColor: const Color(0xFF475569),
                  onTap: () {
                    ref.read(desktopPriorityFilterProvider.notifier).state = 0;
                    ref.read(desktopCategoryFilterProvider.notifier).state = null;
                    onTabSelected(0);
                  },
                ),
              ],
            ),
          ),

          // 3. Bottom Section: Settings
          Padding(
            padding: EdgeInsets.fromLTRB(collapsed ? 12 : 14, 8, collapsed ? 12 : 14, 12),
            child: _SidebarItem(
              iconName: 'settings',
              label: 'Settings',
              isSelected: workspaceMode == ActiveWorkspaceMode.normal && selectedIndex == 4,
              isDark: isDark,
              onTap: () => onTabSelected(4),
            ),
          ),
        ],
        ),
      ),
    ),
    ));
  }

  Widget _buildSectionHeader(String title, bool isDark, bool collapsed) {
    if (collapsed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
        child: Divider(height: 1, color: isDark ? Colors.white12 : const Color(0xFFE5E8F0)),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(left: 10, bottom: 4, top: 10),
      child: Text(
        title,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.0,
          color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
        ),
      ),
    );
  }
}

class _FlowLogoPainter extends CustomPainter {
  final Color color;
  const _FlowLogoPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;

    final path1 = Path();
    path1.moveTo(w * 0.22, h * 0.78);
    path1.cubicTo(w * 0.22, h * 0.35, w * 0.40, h * 0.22, w * 0.78, h * 0.22);

    final path2 = Path();
    path2.moveTo(w * 0.22, h * 0.50);
    path2.cubicTo(w * 0.45, h * 0.50, w * 0.55, h * 0.46, w * 0.78, h * 0.46);

    canvas.drawPath(path1, strokePaint);
    canvas.drawPath(path2, strokePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SidebarIconPainter extends CustomPainter {
  final String iconName;
  final Color color;
  const _SidebarIconPainter({required this.iconName, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final w = size.width;
    final h = size.height;

    switch (iconName) {
      case 'dashboard':
        final path = Path();
        path.moveTo(w * 0.1, h * 0.7);
        path.lineTo(w * 0.32, h * 0.7);
        path.lineTo(w * 0.5, h * 0.25);
        path.lineTo(w * 0.68, h * 0.85);
        path.lineTo(w * 0.82, h * 0.5);
        path.lineTo(w * 0.95, h * 0.5);
        canvas.drawPath(path, strokePaint);
        break;

      case 'projects':
        final path = Path();
        path.moveTo(w * 0.12, h * 0.3);
        path.lineTo(w * 0.42, h * 0.3);
        path.lineTo(w * 0.52, h * 0.42);
        path.lineTo(w * 0.88, h * 0.42);
        path.lineTo(w * 0.88, h * 0.82);
        path.lineTo(w * 0.12, h * 0.82);
        path.close();
        canvas.drawPath(path, strokePaint);
        break;

      case 'tasks':
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.12, h * 0.15, w * 0.76, h * 0.72), const Radius.circular(3.5)), strokePaint);
        final path = Path();
        path.moveTo(w * 0.28, h * 0.5);
        path.lineTo(w * 0.45, h * 0.67);
        path.lineTo(w * 0.72, h * 0.36);
        canvas.drawPath(path, strokePaint);
        break;

      case 'kanban':
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.12, h * 0.15, w * 0.22, h * 0.70), const Radius.circular(2.5)), strokePaint);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.39, h * 0.15, w * 0.22, h * 0.52), const Radius.circular(2.5)), strokePaint);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.66, h * 0.15, w * 0.22, h * 0.62), const Radius.circular(2.5)), strokePaint);
        break;

      case 'calendar':
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.12, h * 0.22, w * 0.76, h * 0.68), const Radius.circular(3.5)), strokePaint);
        canvas.drawLine(Offset(w * 0.12, h * 0.42), Offset(w * 0.88, h * 0.42), strokePaint);
        canvas.drawLine(Offset(w * 0.32, h * 0.1), Offset(w * 0.32, h * 0.24), strokePaint);
        canvas.drawLine(Offset(w * 0.68, h * 0.1), Offset(w * 0.68, h * 0.24), strokePaint);
        break;

      case 'ai':
        final spark = Path();
        spark.moveTo(w * 0.5, h * 0.12);
        spark.cubicTo(w * 0.5, h * 0.40, w * 0.56, h * 0.5, w * 0.88, h * 0.5);
        spark.cubicTo(w * 0.56, h * 0.5, w * 0.5, h * 0.60, w * 0.5, h * 0.88);
        spark.cubicTo(w * 0.5, h * 0.60, w * 0.44, h * 0.5, w * 0.12, h * 0.5);
        spark.cubicTo(w * 0.44, h * 0.5, w * 0.5, h * 0.40, w * 0.5, h * 0.12);
        canvas.drawPath(spark, strokePaint);
        break;

      case 'code':
        final b1 = Path();
        b1.moveTo(w * 0.34, h * 0.30);
        b1.lineTo(w * 0.14, h * 0.50);
        b1.lineTo(w * 0.34, h * 0.70);
        canvas.drawPath(b1, strokePaint);
        final b2 = Path();
        b2.moveTo(w * 0.66, h * 0.30);
        b2.lineTo(w * 0.86, h * 0.50);
        b2.lineTo(w * 0.66, h * 0.70);
        canvas.drawPath(b2, strokePaint);
        canvas.drawLine(Offset(w * 0.56, h * 0.26), Offset(w * 0.44, h * 0.74), strokePaint);
        break;

      case 'analytics':
        canvas.drawLine(Offset(w * 0.12, h * 0.85), Offset(w * 0.88, h * 0.85), strokePaint);
        canvas.drawLine(Offset(w * 0.28, h * 0.85), Offset(w * 0.28, h * 0.55), strokePaint);
        canvas.drawLine(Offset(w * 0.50, h * 0.85), Offset(w * 0.50, h * 0.35), strokePaint);
        canvas.drawLine(Offset(w * 0.72, h * 0.85), Offset(w * 0.72, h * 0.20), strokePaint);
        break;

      case 'messages':
        final rrect = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.12, h * 0.15, w * 0.76, h * 0.58), const Radius.circular(4));
        canvas.drawRRect(rrect, strokePaint);
        final path = Path();
        path.moveTo(w * 0.3, h * 0.73);
        path.lineTo(w * 0.2, h * 0.9);
        path.lineTo(w * 0.5, h * 0.73);
        canvas.drawPath(path, strokePaint);
        break;

      case 'integrations':
        canvas.drawCircle(Offset(w * 0.32, h * 0.5), w * 0.16, strokePaint);
        canvas.drawCircle(Offset(w * 0.68, h * 0.32), w * 0.14, strokePaint);
        canvas.drawCircle(Offset(w * 0.68, h * 0.68), w * 0.14, strokePaint);
        canvas.drawLine(Offset(w * 0.48, h * 0.44), Offset(w * 0.54, h * 0.38), strokePaint);
        canvas.drawLine(Offset(w * 0.48, h * 0.56), Offset(w * 0.54, h * 0.62), strokePaint);
        break;

      case 'support':
        final path = Path();
        path.moveTo(w * 0.18, h * 0.6);
        path.cubicTo(w * 0.18, h * 0.18, w * 0.82, h * 0.18, w * 0.82, h * 0.6);
        canvas.drawPath(path, strokePaint);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.1, h * 0.52, w * 0.16, h * 0.28), const Radius.circular(2)), fillPaint);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.74, h * 0.52, w * 0.16, h * 0.28), const Radius.circular(2)), fillPaint);
        break;

      case 'settings':
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.22, strokePaint);
        for (int i = 0; i < 6; i++) {
          final angle = i * 3.141592653589793 / 3;
          final x1 = w * 0.5 + w * 0.25 * math.cos(angle);
          final y1 = h * 0.5 + h * 0.25 * math.sin(angle);
          final x2 = w * 0.5 + w * 0.4 * math.cos(angle);
          final y2 = h * 0.5 + h * 0.4 * math.sin(angle);
          canvas.drawLine(Offset(x1, y1), Offset(x2, y2), strokePaint);
        }
        break;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RibbonTagPainter extends CustomPainter {
  final Color color;
  const _RibbonTagPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;
    final path = Path();
    path.moveTo(w * 0.2, h * 0.1);
    path.lineTo(w * 0.8, h * 0.1);
    path.lineTo(w * 0.8, h * 0.9);
    path.lineTo(w * 0.5, h * 0.65);
    path.lineTo(w * 0.2, h * 0.9);
    path.close();

    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// IndexedStack (keeps each tab's state) that eases the new tab in with a
/// short fade instead of snapping.
class _FadeIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;
  const _FadeIndexedStack({required this.index, required this.children});

  @override
  State<_FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<_FadeIndexedStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: FlowMotion.fade, value: 1);

  @override
  void didUpdateWidget(_FadeIndexedStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: _c, curve: Curves.easeOut),
      child: IndexedStack(index: widget.index, children: widget.children),
    );
  }
}

class _SidebarCompact extends InheritedWidget {
  final bool compact;
  const _SidebarCompact({required this.compact, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SidebarCompact>()?.compact ?? false;

  @override
  bool updateShouldNotify(_SidebarCompact old) => old.compact != compact;
}

class _FlowEmblem extends StatelessWidget {
  const _FlowEmblem();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E2433) : const Color(0xFFEEF2F6),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFD0D7E2),
          width: 0.8,
        ),
      ),
      child: Center(
        child: CustomPaint(
          size: const Size(14, 14),
          painter: _FlowLogoPainter(color: isDark ? Colors.white : FlowColors.brand),
        ),
      ),
    );
  }
}

class _SidebarItem extends StatefulWidget {
  final Widget? customLeading;
  final String? iconName;
  final String label;
  final String? badge;
  final bool isSelected;
  final bool isDark;
  final Color? accentColor;
  final Color? activeBgColor;
  final Color? activeTextColor;
  final VoidCallback onTap;

  const _SidebarItem({
    this.customLeading,
    this.iconName,
    required this.label,
    this.badge,
    required this.isSelected,
    required this.isDark,
    this.accentColor,
    this.activeBgColor,
    this.activeTextColor,
    required this.onTap,
  });

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final compact = _SidebarCompact.of(context);
    final dark = widget.isDark;
    final selected = widget.isSelected;
    
    // Pro desktop unified active styling
    final activeBg = dark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFF0F172A).withValues(alpha: 0.06);
    final hoverBg = dark
        ? Colors.white.withValues(alpha: 0.04)
        : const Color(0xFF0F172A).withValues(alpha: 0.03);
    final labelColor = selected
        ? (dark ? Colors.white : const Color(0xFF0F172A))
        : (dark ? Colors.white70 : const Color(0xFF475569));
    final iconColor = selected
        ? (dark ? Colors.white : FlowColors.brand)
        : (dark ? Colors.white54 : const Color(0xFF64748B));

    final Widget leadingWidget;
    if (widget.iconName != null) {
      leadingWidget = CustomPaint(
        size: const Size(16, 16),
        painter: _SidebarIconPainter(iconName: widget.iconName!, color: iconColor),
      );
    } else {
      leadingWidget = widget.customLeading ?? const SizedBox(width: 16, height: 16);
    }

    final item = MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: FlowMotion.fast,
          curve: FlowMotion.curve,
          height: 34,
          margin: const EdgeInsets.symmetric(vertical: 1.5),
          padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 10),
          decoration: BoxDecoration(
            color: selected ? activeBg : (_isHovered ? hoverBg : Colors.transparent),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              if (selected)
                Positioned(
                  left: compact ? 2 : -10,
                  child: Container(
                    width: 2.5,
                    height: 16,
                    decoration: BoxDecoration(
                      color: dark ? Colors.white : FlowColors.brand,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              if (compact)
                Center(child: leadingWidget)
              else
                Row(
                  children: [
                    leadingWidget,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                          letterSpacing: -0.1,
                          color: labelColor,
                        ),
                      ),
                    ),
                    if (widget.badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: selected
                              ? (dark ? Colors.white12 : const Color(0xFFE2E8F0))
                              : (dark ? const Color(0xFF1E2433) : const Color(0xFFF1F5F9)),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          widget.badge!,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: selected
                                ? (dark ? Colors.white : const Color(0xFF0F172A))
                                : (dark ? Colors.white54 : const Color(0xFF64748B)),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: compact ? Tooltip(message: widget.label, child: item) : item,
    );
  }
}

/// Gesture detector on Flow AI avatar in bottom navigation bar
/// Swipe Right -> Projects Workspace
/// Swipe Left -> Coding Workspace
class _FlowNavIconWithSwipe extends StatefulWidget {
  final bool isAnimated;
  final bool showBadge;
  final WidgetRef ref;

  const _FlowNavIconWithSwipe({
    required this.isAnimated,
    this.showBadge = false,
    required this.ref,
  });

  @override
  State<_FlowNavIconWithSwipe> createState() => _FlowNavIconWithSwipeState();
}

class _FlowNavIconWithSwipeState extends State<_FlowNavIconWithSwipe> {
  double _accumulatedDelta = 0;
  bool _triggered = false;

  void _onDragStart(DragStartDetails details) {
    _accumulatedDelta = 0;
    _triggered = false;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_triggered) return;
    _accumulatedDelta += details.delta.dx;
    if (_accumulatedDelta > 28) {
      _triggered = true;
      widget.ref.read(activeWorkspaceModeProvider.notifier).state =
          ActiveWorkspaceMode.projects;
    } else if (_accumulatedDelta < -28) {
      _triggered = true;
      widget.ref.read(activeWorkspaceModeProvider.notifier).state =
          ActiveWorkspaceMode.coding;
    }
  }

  void _onDragEnd(DragEndDetails details) {
    if (_triggered) return;
    final velocity = details.primaryVelocity ?? 0;
    if (velocity > 80) {
      _triggered = true;
      widget.ref.read(activeWorkspaceModeProvider.notifier).state =
          ActiveWorkspaceMode.projects;
    } else if (velocity < -80) {
      _triggered = true;
      widget.ref.read(activeWorkspaceModeProvider.notifier).state =
          ActiveWorkspaceMode.coding;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: _onDragStart,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      child: Tooltip(
        message: 'Swipe Right: Projects · Swipe Left: Coding',
        child: PookieAvatar(
          size: widget.isAnimated ? 26 : 24,
          isAnimated: widget.isAnimated,
          showBadge: widget.showBadge,
        ),
      ),
    );
  }
}
