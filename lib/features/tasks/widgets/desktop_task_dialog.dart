import '../../projects/widgets/project_picker.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../services/media_import_service.dart';
import '../providers/task_provider.dart';
import '../widgets/sound_selection_modal.dart';
import '../../categories/providers/category_provider.dart';

/// Shows a polished, keyboard-friendly Desktop Task Creation Dialog
Future<void> showDesktopAddTaskDialog(
  BuildContext context,
  WidgetRef ref, {
  int initialPriority = 0,
  String? initialCategoryId,
  String? initialTitle,
  String? initialNotes,
  String? initialProjectId,
}) async {
  final titleController = TextEditingController(text: initialTitle ?? '');
  final notesController = TextEditingController(text: initialNotes ?? '');
  int priority = initialPriority;
  String? selectedCategoryId = initialCategoryId;
  String? selectedProjectId = initialProjectId;
  DateTime selectedDueDate = DateTime.now().add(const Duration(hours: 4));
  bool hasDueDate = true;
  String? pickedWallpaperPath;
  double pickedWallpaperOffsetY = 0.0;
  String? pickedSoundPath;

  final categories = ref.read(categoryListProvider);
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;

  await showDialog(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return Dialog(
            backgroundColor: isDark ? const Color(0xFF1E1E22) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            elevation: 16,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0058BE).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.add_task_rounded,
                            color: Color(0xFF0058BE),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'New Task',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : const Color(0xFF191C1D),
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          tooltip: 'Cancel (Esc)',
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Title Input
                    TextField(
                      controller: titleController,
                      autofocus: true,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        hintText: 'What needs to be done?',
                        filled: true,
                        fillColor: isDark ? const Color(0xFF26262B) : const Color(0xFFF3F4F6),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      onSubmitted: (_) {
                        if (titleController.text.trim().isNotEmpty) {
                          ref.read(taskListProvider.notifier).addTask(
                                title: titleController.text.trim(),
                                notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
                                priority: priority,
                                categoryIds: selectedCategoryId != null ? [selectedCategoryId!] : [],
                                projectId: selectedProjectId,
                                dueDate: hasDueDate ? selectedDueDate : null,
                              );
                          Navigator.of(dialogContext).pop();
                        }
                      },
                    ),
                    const SizedBox(height: 12),

                    // Notes Input
                    TextField(
                      controller: notesController,
                      maxLines: 3,
                      minLines: 2,
                      style: const TextStyle(fontFamily: 'Inter', fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Add description, notes or links...',
                        filled: true,
                        fillColor: isDark ? const Color(0xFF26262B) : const Color(0xFFF3F4F6),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.all(12),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Priority & Category Row
                    Row(
                      children: [
                        // Priority Selector
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'PRIORITY',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                  color: isDark ? Colors.white54 : Colors.black54,
                                ),
                              ),
                              const SizedBox(height: 6),
                              SegmentedButton<int>(
                                segments: const [
                                  ButtonSegment(value: 0, label: Text('Low', style: TextStyle(fontSize: 11))),
                                  ButtonSegment(value: 1, label: Text('Med', style: TextStyle(fontSize: 11))),
                                  ButtonSegment(value: 2, label: Text('High', style: TextStyle(fontSize: 11))),
                                  ButtonSegment(value: 3, label: Text('Crit', style: TextStyle(fontSize: 11))),
                                ],
                                selected: {priority},
                                onSelectionChanged: (set) {
                                  setDialogState(() => priority = set.first);
                                },
                                style: SegmentedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  selectedBackgroundColor: priority == 3
                                      ? Colors.redAccent.withValues(alpha: 0.25)
                                      : (priority == 2
                                          ? Colors.orangeAccent.withValues(alpha: 0.25)
                                          : const Color(0xFF0058BE).withValues(alpha: 0.2)),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        // Category Dropdown
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'CATEGORY',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                  color: isDark ? Colors.white54 : Colors.black54,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF26262B) : const Color(0xFFF3F4F6),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String?>(
                                    value: selectedCategoryId,
                                    isExpanded: true,
                                    hint: const Text('None', style: TextStyle(fontSize: 12)),
                                    items: [
                                      const DropdownMenuItem<String?>(
                                        value: null,
                                        child: Text('No Category', style: TextStyle(fontSize: 12)),
                                      ),
                                      ...categories.map((c) => DropdownMenuItem<String?>(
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
                                                Text(c.name, style: const TextStyle(fontSize: 12)),
                                              ],
                                            ),
                                          )),
                                    ],
                                    onChanged: (val) {
                                      setDialogState(() => selectedCategoryId = val);
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ProjectPickerField(
                      value: selectedProjectId,
                      onChanged: (v) => setDialogState(() => selectedProjectId = v),
                    ),
                    const SizedBox(height: 16),

                    // Due Date Picker Row
                    Row(
                      children: [
                        Icon(
                          Icons.event_outlined,
                          size: 16,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          hasDueDate
                              ? 'Due: ${DateFormat('EEE, MMM d, yyyy • h:mm a').format(selectedDueDate)}'
                              : 'No Due Date',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () async {
                            final now = DateTime.now();
                            final pickedDate = await showDatePicker(
                              context: context,
                              initialDate: selectedDueDate,
                              firstDate: now.subtract(const Duration(days: 30)),
                              lastDate: now.add(const Duration(days: 365)),
                            );
                            if (pickedDate != null && context.mounted) {
                              final pickedTime = await showTimePicker(
                                context: context,
                                initialTime: TimeOfDay.fromDateTime(selectedDueDate),
                              );
                              final finalTime = pickedTime ?? const TimeOfDay(hour: 18, minute: 0);
                              setDialogState(() {
                                selectedDueDate = DateTime(
                                  pickedDate.year,
                                  pickedDate.month,
                                  pickedDate.day,
                                  finalTime.hour,
                                  finalTime.minute,
                                );
                                hasDueDate = true;
                              });
                            }
                          },
                          child: const Text('Change Date', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                    // Custom Media & Parity Options (Wallpaper Banner & Audio)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF26262B) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        children: [
                          // Wallpaper Banner Pill
                          if (pickedWallpaperPath == null)
                            OutlinedButton.icon(
                              onPressed: () async {
                                final path = await MediaImportService.pickAndSaveImage();
                                if (path != null) {
                                  setDialogState(() => pickedWallpaperPath = path);
                                }
                              },
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              icon: const Icon(Icons.image_outlined, size: 15),
                              label: const Text('Add Banner Wallpaper', style: TextStyle(fontSize: 11.5)),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF7C3AED).withOpacity(0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFF7C3AED).withOpacity(0.3)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: Image.file(
                                      File(pickedWallpaperPath!),
                                      width: 20,
                                      height: 20,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Text(
                                    'Banner Wallpaper',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF7C3AED),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  InkWell(
                                    onTap: () => setDialogState(() => pickedWallpaperPath = null),
                                    child: const Icon(Icons.close_rounded, size: 14, color: Color(0xFF7C3AED)),
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(width: 10),
                          // Alert Audio Chime Pill
                          if (pickedSoundPath == null)
                            OutlinedButton.icon(
                              onPressed: () async {
                                await showSoundSelectionModal(
                                  context: context,
                                  currentSoundPath: pickedSoundPath,
                                  onSoundSelected: (newPath) {
                                    setDialogState(() => pickedSoundPath = newPath);
                                  },
                                );
                              },
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              icon: const Icon(Icons.music_note_rounded, size: 15),
                              label: const Text('Sound: Default', style: TextStyle(fontSize: 11.5)),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF59E0B).withOpacity(0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.3)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.music_note_rounded, size: 15, color: Color(0xFFF59E0B)),
                                  const SizedBox(width: 6),
                                  Text(
                                    pickedSoundPath!.split(Platform.isWindows ? '\\' : '/').last,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFFF59E0B),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  InkWell(
                                    onTap: () => setDialogState(() => pickedSoundPath = null),
                                    child: const Icon(Icons.close_rounded, size: 14, color: Color(0xFFF59E0B)),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Actions
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 12),
                        FilledButton.icon(
                          onPressed: () {
                            final title = titleController.text.trim();
                            if (title.isNotEmpty) {
                              ref.read(taskListProvider.notifier).addTask(
                                    title: title,
                                    notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
                                    priority: priority,
                                    categoryIds: selectedCategoryId != null ? [selectedCategoryId!] : [],
                                projectId: selectedProjectId,
                                    dueDate: hasDueDate ? selectedDueDate : null,
                                    wallpaperPath: pickedWallpaperPath,
                                    wallpaperOffsetY: pickedWallpaperOffsetY,
                                    soundPath: pickedSoundPath,
                                  );
                              Navigator.of(dialogContext).pop();
                            }
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF0058BE),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('Create Task', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
