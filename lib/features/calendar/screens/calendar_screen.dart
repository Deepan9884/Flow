import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:table_calendar/table_calendar.dart';

import 'package:intl/intl.dart';

import '../../tasks/providers/task_provider.dart';

import '../../tasks/models/task.dart';

import '../../categories/providers/category_provider.dart';

import '../../../widgets/task_banner_card.dart';

import '../../tasks/widgets/task_detail_sheet.dart';

import '../../tasks/widgets/desktop_task_dialog.dart';

import '../../tasks/utils/recurrence.dart';
import '../../../widgets/wallpaper_contrast.dart';
import '../../../core/theme/app_theme.dart';



class CalendarScreen extends ConsumerStatefulWidget {

  const CalendarScreen({super.key});



  @override

  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();

}



class _CalendarScreenState extends ConsumerState<CalendarScreen> {

  DateTime _focusedDay = DateTime.now();

  DateTime? _selectedDay;



  @override

  void initState() {

    super.initState();

    _selectedDay = _focusedDay;

  }



  List<Task> _getTasksForDay(DateTime day, List<Task> tasks) {

    return tasks.where((t) => taskOccursOnDay(t, day)).toList();

  }



  @override

  Widget build(BuildContext context) {

    final tasks = ref.watch(taskListProvider);

    final categories = ref.watch(categoryListProvider);

    final selectedTasks = _getTasksForDay(_selectedDay ?? _focusedDay, tasks);

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final isDesktop = MediaQuery.sizeOf(context).width >= 900;



    if (isDesktop) {

      return Scaffold(

        backgroundColor: Colors.transparent, // app backdrop (wallpaper) shows through

        body: Column(

          crossAxisAlignment: CrossAxisAlignment.stretch,

          children: [

            // Desktop Top Toolbar

            Container(

              padding: const EdgeInsets.fromLTRB(24, 20, 24, 14),

              decoration: BoxDecoration(

                color: isDark ? const Color(0xFF1E1E22) : Colors.white,

                border: Border(

                  bottom: BorderSide(

                    color: isDark ? Colors.white10 : Colors.black12,

                    width: 1,

                  ),

                ),

              ),

              child: Row(

                children: [

                  Column(

                    crossAxisAlignment: CrossAxisAlignment.start,

                    mainAxisSize: MainAxisSize.min,

                    children: [

                      Row(

                        children: [

                          Text(

                            'Calendar & Timeline',

                            style: TextStyle(

                              fontFamily: 'Inter',

                              fontSize: 22,

                              fontWeight: FontWeight.w800,

                              color: isDark ? Colors.white : const Color(0xFF191C1D),

                            ),

                          ),

                          const SizedBox(width: 10),

                          Container(

                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),

                            decoration: BoxDecoration(

                              color: const Color(0xFF0058BE).withValues(alpha: 0.15),

                              borderRadius: BorderRadius.circular(12),

                            ),

                            child: Text(

                              '${selectedTasks.length} on this day',

                              style: const TextStyle(

                                fontFamily: 'Inter',

                                fontSize: 11,

                                fontWeight: FontWeight.bold,

                                color: Color(0xFF0058BE),

                              ),

                            ),

                          ),

                        ],

                      ),

                      const SizedBox(height: 2),

                      Text(

                        'Select dates to view scheduled deliverables and reminders',

                        style: TextStyle(

                          fontFamily: 'Inter',

                          fontSize: 12,

                          color: isDark ? Colors.white54 : Colors.black54,

                        ),

                      ),

                    ],

                  ),

                  const Spacer(),

                  OutlinedButton.icon(

                    onPressed: () {

                      final now = DateTime.now();

                      setState(() {

                        _focusedDay = now;

                        _selectedDay = now;

                      });

                    },

                    style: OutlinedButton.styleFrom(

                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),

                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),

                    ),

                    icon: const Icon(Icons.today_rounded, size: 16),

                    label: const Text('Today'),

                  ),

                  const SizedBox(width: 12),

                  FilledButton.icon(

                    onPressed: () => showDesktopAddTaskDialog(context, ref),

                    style: FilledButton.styleFrom(

                      backgroundColor: const Color(0xFF0058BE),

                      foregroundColor: Colors.white,

                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),

                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),

                    ),

                    icon: const Icon(Icons.add_rounded, size: 18),

                    label: const Text(

                      'Schedule Task',

                      style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.bold, fontSize: 13),

                    ),

                  ),

                ],

              ),

            ),



            // Two-Pane Desktop Calendar Layout

            Expanded(

              child: Padding(

                padding: const EdgeInsets.all(24),

                child: Row(

                  crossAxisAlignment: CrossAxisAlignment.stretch,

                  children: [

                    // Left Pane: Desktop Table Calendar

                    Expanded(

                      flex: 5,

                      child: Container(

                        padding: const EdgeInsets.all(16),

                        decoration: BoxDecoration(

                          color: isDark ? const Color(0xFF1E1E22) : Colors.white,

                          borderRadius: BorderRadius.circular(16),

                          border: Border.all(

                            color: isDark ? Colors.white10 : Colors.black12,

                          ),

                          boxShadow: const [

                            BoxShadow(

                              color: Color(0x06000000),

                              blurRadius: 10,

                              offset: Offset(0, 2),

                            ),

                          ],

                        ),

                        child: TableCalendar<Task>(

                          firstDay: DateTime.utc(2020, 10, 16),

                          lastDay: DateTime.utc(2030, 3, 14),

                          focusedDay: _focusedDay,

                          selectedDayPredicate: (day) => isSameDay(_selectedDay, day),

                          onDaySelected: (selectedDay, focusedDay) {

                            if (!isSameDay(_selectedDay, selectedDay)) {

                              setState(() {

                                _selectedDay = selectedDay;

                                _focusedDay = focusedDay;

                              });

                            }

                          },

                          eventLoader: (day) => _getTasksForDay(day, tasks),

                          headerStyle: HeaderStyle(
                            formatButtonVisible: false,
                            titleCentered: true,
                            titleTextStyle: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? FlowColors.darkText : FlowColors.lightText,
                            ),
                            leftChevronIcon: Icon(Icons.chevron_left, color: isDark ? FlowColors.darkText : FlowColors.lightText),
                            rightChevronIcon: Icon(Icons.chevron_right, color: isDark ? FlowColors.darkText : FlowColors.lightText),
                          ),
                          daysOfWeekStyle: DaysOfWeekStyle(
                            weekdayStyle: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? FlowColors.darkTextMuted : FlowColors.lightTextMuted,
                            ),
                            weekendStyle: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? FlowColors.darkTextMuted.withValues(alpha: 0.7) : FlowColors.lightTextMuted.withValues(alpha: 0.7),
                            ),
                          ),
                          calendarStyle: CalendarStyle(
                            defaultTextStyle: TextStyle(
                              fontFamily: 'Inter',
                              color: isDark ? FlowColors.darkText : FlowColors.lightText,
                              fontWeight: FontWeight.w500,
                            ),
                            weekendTextStyle: TextStyle(
                              fontFamily: 'Inter',
                              color: isDark ? FlowColors.darkText.withValues(alpha: 0.8) : FlowColors.lightText.withValues(alpha: 0.8),
                              fontWeight: FontWeight.w500,
                            ),
                            outsideTextStyle: TextStyle(
                              fontFamily: 'Inter',
                              color: isDark ? FlowColors.darkTextMuted.withValues(alpha: 0.4) : FlowColors.lightTextMuted.withValues(alpha: 0.4),
                            ),
                            todayTextStyle: const TextStyle(
                              fontFamily: 'Inter',
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                            selectedTextStyle: const TextStyle(
                              fontFamily: 'Inter',
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                            todayDecoration: BoxDecoration(
                              color: FlowColors.brand.withValues(alpha: isDark ? 0.4 : 0.25),
                              shape: BoxShape.circle,
                            ),
                            selectedDecoration: const BoxDecoration(
                              color: FlowColors.brand,
                              shape: BoxShape.circle,
                            ),
                            markerDecoration: const BoxDecoration(
                              color: FlowColors.brandSoft,
                              shape: BoxShape.circle,
                            ),
                          ),

                        ),

                      ),

                    ),

                    const SizedBox(width: 20),



                    // Right Pane: Day Agenda

                    Expanded(

                      flex: 6,

                      child: Container(

                        padding: const EdgeInsets.all(20),

                        decoration: BoxDecoration(

                          color: isDark ? const Color(0xFF1E1E22) : Colors.white,

                          borderRadius: BorderRadius.circular(16),

                          border: Border.all(

                            color: isDark ? Colors.white10 : Colors.black12,

                          ),

                        ),

                        child: Column(

                          crossAxisAlignment: CrossAxisAlignment.stretch,

                          children: [

                            Row(

                              children: [

                                Column(

                                  crossAxisAlignment: CrossAxisAlignment.start,

                                  children: [

                                    Text(

                                      'Daily Agenda',

                                      style: TextStyle(

                                        fontFamily: 'Inter',

                                        fontSize: 17,

                                        fontWeight: FontWeight.bold,

                                        color: isDark ? Colors.white : const Color(0xFF191C1D),

                                      ),

                                    ),

                                    const SizedBox(height: 2),

                                    Text(

                                      DateFormat('EEEE, MMMM d, yyyy').format(_selectedDay ?? _focusedDay),

                                      style: TextStyle(

                                        fontFamily: 'Inter',

                                        fontSize: 12,

                                        color: isDark ? Colors.white54 : Colors.black54,

                                      ),

                                    ),

                                  ],

                                ),

                                const Spacer(),

                                Container(

                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),

                                  decoration: BoxDecoration(

                                    color: const Color(0xFF0058BE).withValues(alpha: 0.12),

                                    borderRadius: BorderRadius.circular(8),

                                  ),

                                  child: Text(

                                    '${selectedTasks.length} tasks',

                                    style: const TextStyle(

                                      fontFamily: 'Inter',

                                      fontSize: 11,

                                      fontWeight: FontWeight.bold,

                                      color: Color(0xFF0058BE),

                                    ),

                                  ),

                                ),

                              ],

                            ),

                            const SizedBox(height: 14),

                            const Divider(height: 1),

                            const SizedBox(height: 10),



                            Expanded(

                              child: selectedTasks.isEmpty

                                  ? Center(

                                      child: Column(

                                        mainAxisSize: MainAxisSize.min,

                                        children: [

                                          Icon(

                                            Icons.event_available_rounded,

                                            size: 40,

                                            color: isDark ? Colors.white24 : Colors.black26,

                                          ),

                                          const SizedBox(height: 10),

                                          Text(

                                            'No tasks scheduled for this day',

                                            style: TextStyle(

                                              fontFamily: 'Inter',

                                              fontSize: 14,

                                              fontWeight: FontWeight.w600,

                                              color: isDark ? Colors.white70 : Colors.black87,

                                            ),

                                          ),

                                        ],

                                      ),

                                    )

                                  : ListView.separated(

                                      itemCount: selectedTasks.length,

                                      separatorBuilder: (_, __) => const SizedBox(height: 10),

                                      itemBuilder: (context, index) {

                                        final task = selectedTasks[index];

                                        final selectedDay = _selectedDay ?? _focusedDay;

                                        final isCompletedForThisDay = isCompletedTaskForDay(task, selectedDay);

                                        final displayTask = task.isCompleted != isCompletedForThisDay

                                            ? task.copyWith(isCompleted: isCompletedForThisDay)

                                            : task;

                                        return TaskBannerCard(

                                          task: displayTask,

                                          onTap: () {

                                            HapticFeedback.lightImpact();

                                            ref.read(taskListProvider.notifier).toggleTask(task.uuid);

                                          },

                                          onLongPress: () {

                                            HapticFeedback.mediumImpact();

                                            showTaskDetailSheet(context, ref, task);

                                          },

                                          onToggle: () {

                                            HapticFeedback.lightImpact();

                                            ref.read(taskListProvider.notifier).toggleTask(task.uuid);

                                          },

                                          onDelete: () => ref.read(taskListProvider.notifier).deleteTask(task.uuid),

                                          categoryLabel: resolveCategoryLabel(categories, task),

                                        );

                                      },

                                    ),

                            ),

                          ],

                        ),

                      ),

                    ),

                  ],

                ),

              ),

            ),

          ],

        ),

      );

    }



    // Mobile fallback layout

    return Scaffold(

      appBar: AppBar(

        title: Text(

          'Calendar',

          style: TextStyle(

            fontFamily: 'Inter',

            fontWeight: FontWeight.bold,

            color: context.backdropText(Theme.of(context).colorScheme.onSurface),
            shadows: context.backdropShadows,

          ),

        ),

        backgroundColor: Colors.transparent,

        elevation: 0,

      ),

      body: Column(

        children: [

          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: isDark ? FlowColors.darkSurface : FlowColors.lightSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? FlowColors.darkOutline : FlowColors.lightOutline,
              ),
              boxShadow: context.flowShadow,
            ),

            child: TableCalendar<Task>(

              firstDay: DateTime.utc(2020, 10, 16),

              lastDay: DateTime.utc(2030, 3, 14),

              focusedDay: _focusedDay,

              selectedDayPredicate: (day) => isSameDay(_selectedDay, day),

              onDaySelected: (selectedDay, focusedDay) {

                if (!isSameDay(_selectedDay, selectedDay)) {

                  setState(() {

                    _selectedDay = selectedDay;

                    _focusedDay = focusedDay;

                  });

                }

              },

              eventLoader: (day) => _getTasksForDay(day, tasks),

              headerStyle: HeaderStyle(
                formatButtonVisible: false,
                titleCentered: true,
                titleTextStyle: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? FlowColors.darkText : FlowColors.lightText,
                ),
                leftChevronIcon: Icon(Icons.chevron_left, color: isDark ? FlowColors.darkText : FlowColors.lightText),
                rightChevronIcon: Icon(Icons.chevron_right, color: isDark ? FlowColors.darkText : FlowColors.lightText),
              ),
              daysOfWeekStyle: DaysOfWeekStyle(
                weekdayStyle: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? FlowColors.darkTextMuted : FlowColors.lightTextMuted,
                ),
                weekendStyle: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? FlowColors.darkTextMuted.withValues(alpha: 0.7) : FlowColors.lightTextMuted.withValues(alpha: 0.7),
                ),
              ),
              calendarStyle: CalendarStyle(
                defaultTextStyle: TextStyle(
                  fontFamily: 'Inter',
                  color: isDark ? FlowColors.darkText : FlowColors.lightText,
                  fontWeight: FontWeight.w500,
                ),
                weekendTextStyle: TextStyle(
                  fontFamily: 'Inter',
                  color: isDark ? FlowColors.darkText.withValues(alpha: 0.8) : FlowColors.lightText.withValues(alpha: 0.8),
                  fontWeight: FontWeight.w500,
                ),
                outsideTextStyle: TextStyle(
                  fontFamily: 'Inter',
                  color: isDark ? FlowColors.darkTextMuted.withValues(alpha: 0.4) : FlowColors.lightTextMuted.withValues(alpha: 0.4),
                ),
                todayTextStyle: const TextStyle(
                  fontFamily: 'Inter',
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
                selectedTextStyle: const TextStyle(
                  fontFamily: 'Inter',
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
                todayDecoration: BoxDecoration(
                  color: FlowColors.brand.withValues(alpha: isDark ? 0.4 : 0.25),
                  shape: BoxShape.circle,
                ),
                selectedDecoration: const BoxDecoration(
                  color: FlowColors.brand,
                  shape: BoxShape.circle,
                ),
                markerDecoration: const BoxDecoration(
                  color: FlowColors.brandSoft,
                  shape: BoxShape.circle,
                ),
              ),

            ),

          ),

          const SizedBox(height: 20),

          Padding(

            padding: const EdgeInsets.symmetric(horizontal: 20),

            child: Align(

              alignment: Alignment.centerLeft,

              child: Text(

                'Tasks for ${DateFormat('MMM d, yyyy').format(_selectedDay ?? _focusedDay)}',

                style: TextStyle(

                  fontFamily: 'Inter',

                  fontSize: 18,

                  fontWeight: FontWeight.bold,

                  color: context.backdropText(Theme.of(context).colorScheme.onSurface),
            shadows: context.backdropShadows,

                ),

              ),

            ),

          ),

          const SizedBox(height: 12),

          Expanded(

            child: selectedTasks.isEmpty

                ? Center(

                    child: Text(

                      'No tasks for this day.',

                      style: TextStyle(
                          fontFamily: 'Inter',
                          color: context.backdropMuted(Colors.grey),
                          shadows: context.backdropShadows),

                    ),

                  )

                : ListView.separated(

                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),

                    itemCount: selectedTasks.length,

                    separatorBuilder: (context, index) => const SizedBox(height: 12),

                    itemBuilder: (context, index) {

                      final task = selectedTasks[index];

                      final selectedDay = _selectedDay ?? _focusedDay;

                      final isCompletedForThisDay = isCompletedTaskForDay(task, selectedDay);

                      final displayTask = task.isCompleted != isCompletedForThisDay

                          ? task.copyWith(isCompleted: isCompletedForThisDay)

                          : task;

                      return TaskBannerCard(

                        task: displayTask,

                        onTap: () {

                          HapticFeedback.lightImpact();

                          ref.read(taskListProvider.notifier).toggleTask(task.uuid);

                        },

                        onLongPress: () {

                          HapticFeedback.mediumImpact();

                          showTaskDetailSheet(context, ref, task);

                        },

                        onToggle: () {

                          HapticFeedback.lightImpact();

                          ref.read(taskListProvider.notifier).toggleTask(task.uuid);

                        },

                        onDelete: () => ref.read(taskListProvider.notifier).deleteTask(task.uuid),

                        categoryLabel: resolveCategoryLabel(categories, task),

                      );

                    },

                  ),

          ),

        ],

      ),

    );

  }

}

