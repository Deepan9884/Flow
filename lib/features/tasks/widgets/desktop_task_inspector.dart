import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/task.dart';
import '../providers/task_provider.dart';
import '../../categories/models/category.dart';
import '../utils/task_ui_helpers.dart';

class DesktopTaskInspector extends ConsumerStatefulWidget {
  final Task? task;
  final List<Category> categories;
  final VoidCallback? onClose;

  const DesktopTaskInspector({
    super.key,
    required this.task,
    required this.categories,
    this.onClose,
  });

  @override
  ConsumerState<DesktopTaskInspector> createState() => _DesktopTaskInspectorState();
}

class _DesktopTaskInspectorState extends ConsumerState<DesktopTaskInspector> {
  final TextEditingController _subtaskInputController = TextEditingController();

  @override
  void dispose() {
    _subtaskInputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final task = widget.task;

    if (task == null) {
      return _buildEmptyState(isDark);
    }

    final categoryLabel = resolveCategoryLabel(widget.categories, task);
    final categoryColor = resolveCategoryColor(widget.categories, task);

    return Container(
      width: 400,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E22) : const Color(0xFFFBFBFD),
        border: Border(
          left: BorderSide(
            color: isDark ? Colors.white10 : Colors.black12,
            width: 1,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Inspector Header Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: categoryColor.withValues(alpha: isDark ? 0.25 : 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: categoryColor.withValues(alpha: 0.4),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: categoryColor, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        categoryLabel ?? 'General',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : categoryColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _buildPriorityBadge(task.priority, isDark),
                const Spacer(),
                if (widget.onClose != null)
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: widget.onClose,
                    tooltip: 'Close Inspector',
                  ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Scrollable Inspector Details
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // Task Title
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: task.isCompleted,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                      activeColor: const Color(0xFF0058BE),
                      onChanged: (_) {
                        ref.read(taskListProvider.notifier).toggleTask(task.uuid);
                      },
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        task.title,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                          color: task.isCompleted
                              ? (isDark ? Colors.white38 : Colors.black38)
                              : (isDark ? Colors.white : const Color(0xFF191C1D)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Notes Box
                if (task.notes != null && task.notes!.isNotEmpty) ...[
                  Text(
                    'NOTES & DESCRIPTION',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF26262B) : const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      task.notes!,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        height: 1.4,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // Subtasks Section
                Row(
                  children: [
                    Text(
                      'SUBTASKS',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (task.subtasks.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0058BE).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${task.subtasks.where((s) => s.isDone).length}/${task.subtasks.length}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0058BE),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),

                // Subtask list
                ...task.subtasks.map((subtask) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: Checkbox(
                              value: subtask.isDone,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                              activeColor: const Color(0xFF0058BE),
                              onChanged: (_) {
                                ref.read(taskListProvider.notifier).toggleSubtask(task.uuid, subtask.uuid);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              subtask.title,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                decoration: subtask.isDone ? TextDecoration.lineThrough : null,
                                color: subtask.isDone
                                    ? (isDark ? Colors.white38 : Colors.black38)
                                    : (isDark ? Colors.white70 : Colors.black87),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )),

                // Quick Add Subtask Field
                const SizedBox(height: 6),
                TextField(
                  controller: _subtaskInputController,
                  style: const TextStyle(fontFamily: 'Inter', fontSize: 12),
                  decoration: InputDecoration(
                    hintText: '+ Add a subtask (press Enter)...',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF26262B) : const Color(0xFFF3F4F6),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  onSubmitted: (val) {
                    if (val.trim().isNotEmpty) {
                      ref.read(taskListProvider.notifier).addSubtask(task.uuid, val.trim());
                      _subtaskInputController.clear();
                    }
                  },
                ),
                const SizedBox(height: 20),

                // Timing & Due Date Info
                Text(
                  'SCHEDULE & REMINDERS',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF26262B) : const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(Icons.event_outlined, size: 16, color: isDark ? Colors.white70 : Colors.black87),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              task.dueDate != null
                                  ? 'Due: ${DateFormat('EEE, MMM d • h:mm a').format(task.dueDate!)}'
                                  : 'No Due Date Set',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontFamily: 'Inter', fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                      if (task.reminderAt != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(Icons.notifications_active_outlined, size: 16, color: Color(0xFFF59E0B)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Reminder: ${DateFormat('h:mm a').format(task.reminderAt!)}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontFamily: 'Inter', fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Inspector Action Footer
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E22) : const Color(0xFFF8F9FA),
              border: Border(
                top: BorderSide(
                  color: isDark ? Colors.white10 : Colors.black12,
                  width: 1,
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      ref.read(taskListProvider.notifier).toggleTask(task.uuid);
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: Icon(
                      task.isCompleted ? Icons.undo_rounded : Icons.check_circle_outline_rounded,
                      size: 16,
                    ),
                    label: Text(task.isCompleted ? 'Mark Active' : 'Complete'),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton(
                  onPressed: () {
                    ref.read(taskListProvider.notifier).deleteTask(task.uuid);
                    if (widget.onClose != null) widget.onClose!();
                  },
                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                  tooltip: 'Delete Task',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriorityBadge(int priority, bool isDark) {
    Color color;
    String label;
    switch (priority) {
      case 3:
        color = Colors.redAccent;
        label = 'Critical';
        break;
      case 2:
        color = Colors.orangeAccent;
        label = 'High';
        break;
      case 1:
        color = Colors.blueAccent;
        label = 'Medium';
        break;
      default:
        color = Colors.grey;
        label = 'Normal';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.25 : 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: isDark ? Colors.white70 : color,
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Container(
      width: 380,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E22) : const Color(0xFFFBFBFD),
        border: Border(
          left: BorderSide(
            color: isDark ? Colors.white10 : Colors.black12,
            width: 1,
          ),
        ),
      ),
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF0058BE).withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.touch_app_rounded,
              color: Color(0xFF0058BE),
              size: 32,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Task Inspector',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Select any task to inspect details, manage subtasks, notes, and scheduling.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 12,
              color: isDark ? Colors.white54 : Colors.black54,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
