import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import '../features/tasks/models/task.dart';
import '../features/tasks/models/recurrence_rule.dart';
import '../features/categories/models/category.dart';
import '../features/tasks/utils/task_ui_helpers.dart';
import '../services/notification_service.dart';
import 'tilt_banner.dart';
import '../core/theme/app_theme.dart';

/// Resolves a human-readable category label for a task's first category id.
/// Falls back to the raw id when the category no longer exists.
String? resolveCategoryLabel(List<Category> categories, Task task) {
  if (task.categoryIds.isEmpty) return null;
  final id = task.categoryIds.first;
  for (final c in categories) {
    if (c.uuid == id) return c.name;
  }
  return id;
}

class TaskBannerCard extends StatefulWidget {
  final Task task;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onToggle;
  final VoidCallback? onDelete;
  final String? categoryLabel;
  final bool enableTilt;

  const TaskBannerCard({
    super.key,
    required this.task,
    this.onTap,
    this.onLongPress,
    this.onToggle,
    this.onDelete,
    this.categoryLabel,
    this.enableTilt = true,
  });

  @override
  State<TaskBannerCard> createState() => _TaskBannerCardState();
}

class _TaskBannerCardState extends State<TaskBannerCard> {
  static AudioPlayer? _sharedPlayer;
  static StreamSubscription<PlayerState>? _playerSub;
  bool _isPlaying = false;

  static Future<void> stopAllPreviews() async {
    if (_sharedPlayer != null) {
      await _sharedPlayer!.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    NotificationService.registerAudioStopCallback(stopAllPreviews);
  }

  @override
  void dispose() {
    // If this specific card is playing when disposed, stop it.
    // No setState here: the state object is being torn down.
    if (_isPlaying && _sharedPlayer != null) {
      _sharedPlayer!.stop();
      _isPlaying = false;
    }
    super.dispose();
  }

  Future<void> _togglePlayPreview() async {
    final path = widget.task.soundPath;
    if (path == null || path.isEmpty) return;

    try {
      if (_sharedPlayer != null) {
        await _sharedPlayer!.stop();
      } else {
        _sharedPlayer = AudioPlayer();
      }

      if (_isPlaying) {
        setState(() {
          _isPlaying = false;
        });
        return;
      }

      setState(() {
        _isPlaying = true;
      });

      await _playerSub?.cancel();
      _playerSub = _sharedPlayer!.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) {
          _sharedPlayer?.stop();
          if (mounted) {
            setState(() {
              _isPlaying = false;
            });
          }
        }
      });

      await _sharedPlayer!.setFilePath(path);
      await _sharedPlayer!.play();
    } catch (e) {
      if (mounted) {
        setState(() {
          _isPlaying = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasWallpaper = widget.task.wallpaperPath != null && widget.task.wallpaperPath!.isNotEmpty;
    final File? wallpaperFile = hasWallpaper ? File(widget.task.wallpaperPath!) : null;

    final double alignmentY = widget.task.wallpaperOffsetY.clamp(-1.0, 1.0);

    final titleColor = hasWallpaper || isDark
        ? (widget.task.isCompleted ? Colors.white70 : Colors.white)
        : (widget.task.isCompleted ? FlowColors.lightTextMuted : FlowColors.lightText);
    final notesColor = hasWallpaper || isDark
        ? Colors.white.withOpacity(0.85)
        : FlowColors.lightTextMuted;
    final metaColor = hasWallpaper || isDark ? Colors.white70 : FlowColors.lightTextMuted;
    final buttonBg = hasWallpaper || isDark
        ? Colors.white.withOpacity(0.18)
        : Colors.black.withOpacity(0.06);
    final buttonIconColor = hasWallpaper || isDark ? Colors.white : FlowColors.lightText;

    final Widget background = Container(
      height: 140,
      width: double.infinity,
      decoration: BoxDecoration(
        color: !hasWallpaper ? (isDark ? FlowColors.darkSurface : FlowColors.lightSurface) : null,
        borderRadius: BorderRadius.circular(16),
        border: !hasWallpaper
            ? Border.all(color: isDark ? FlowColors.darkOutline : FlowColors.lightOutline, width: 1)
            : null,
        boxShadow: !hasWallpaper && !isDark
            ? const [
                BoxShadow(
                  color: Color(0x0A101828),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: hasWallpaper && wallpaperFile != null && wallpaperFile.existsSync()
          ? ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.file(
                wallpaperFile,
                fit: BoxFit.cover,
                alignment: Alignment(0.0, alignmentY),
                width: double.infinity,
                height: double.infinity,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    decoration: BoxDecoration(
                      color: isDark ? FlowColors.darkSurface : FlowColors.lightSurface,
                    ),
                  );
                },
              ),
            )
          : null,
    );

    final Widget foreground = Container(
      height: 140,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: hasWallpaper
            ? LinearGradient(
                colors: [
                  Colors.black.withOpacity(0.75),
                  Colors.black.withOpacity(0.3),
                  Colors.transparent,
                ],
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
              )
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        decoration: widget.task.isCompleted ? TextDecoration.lineThrough : null,
                        decorationColor: const Color(0xFF10B981),
                        decorationThickness: 2.2,
                        shadows: hasWallpaper
                            ? const [
                                Shadow(
                                  offset: Offset(0, 1),
                                  blurRadius: 4.0,
                                  color: Colors.black54,
                                ),
                              ]
                            : null,
                      ),
                    ),
                    if (widget.task.notes != null && widget.task.notes!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        widget.task.notes!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: notesColor,
                          fontSize: 11.5,
                          shadows: hasWallpaper
                              ? const [
                                  Shadow(offset: Offset(0, 1), blurRadius: 3.0, color: Colors.black54),
                                ]
                              : null,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (widget.task.soundPath != null && widget.task.soundPath!.isNotEmpty)
                GestureDetector(
                  onTap: _togglePlayPreview,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: buttonBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _isPlaying ? Icons.volume_up : Icons.volume_mute,
                      color: buttonIconColor,
                      size: 16,
                    ),
                  ),
                ),
              if (widget.onToggle != null)
                GestureDetector(
                  onTap: widget.onToggle,
                  child: Container(
                    margin: const EdgeInsets.only(left: 6),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: widget.task.isCompleted
                          ? const Color(0xFF10B981).withValues(alpha: 0.2)
                          : buttonBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      widget.task.isCompleted
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: widget.task.isCompleted
                          ? const Color(0xFF10B981)
                          : buttonIconColor,
                      size: 16,
                    ),
                  ),
                ),
              if (widget.onDelete != null)
                GestureDetector(
                  onTap: widget.onDelete,
                  child: Container(
                    margin: const EdgeInsets.only(left: 6),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: buttonBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.delete_outline,
                      color: buttonIconColor,
                      size: 16,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  if (widget.task.dueDate != null) ...[
                    Icon(Icons.access_time_filled_rounded, size: 12, color: metaColor),
                    const SizedBox(width: 4),
                    Text(
                      formatDate(widget.task.dueDate!),
                      style: TextStyle(color: metaColor, fontSize: 11),
                    ),
                    const SizedBox(width: 8),
                  ] else if (widget.task.reminderAt == null) ...[
                    Icon(Icons.spa_rounded, size: 12, color: metaColor),
                    const SizedBox(width: 4),
                    Text(
                      'At leisure',
                      style: TextStyle(color: metaColor, fontSize: 11, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (widget.task.recurrence != null &&
                      widget.task.recurrence!.frequency != RecurrenceFrequency.none) ...[
                    Icon(Icons.repeat_rounded, size: 13, color: metaColor),
                    const SizedBox(width: 3),
                    Text(
                      formatRecurrenceRule(widget.task.recurrence),
                      style: TextStyle(color: metaColor, fontSize: 11),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (widget.task.subtasks.isNotEmpty) ...[
                    Icon(Icons.playlist_add_check_rounded, size: 14, color: metaColor),
                    const SizedBox(width: 3),
                    Text(
                      '/',
                      style: TextStyle(color: metaColor, fontSize: 11),
                    ),
                  ],
                ],
              ),
              Row(
                children: [
                  // Priority Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: priorityBgColor(widget.task.priority).withOpacity(0.95),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      priorityLabel(widget.task.priority),
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: priorityTextColor(widget.task.priority),
                      ),
                    ),
                  ),
                  if (widget.task.categoryIds.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: buttonBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: hasWallpaper || isDark ? Colors.white24 : FlowColors.lightOutline,
                          width: 0.5,
                        ),
                      ),
                      child: Text(
                        widget.categoryLabel ?? widget.task.categoryIds.first,
                        style: TextStyle(
                          color: buttonIconColor,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );
    return TiltBanner(
      onTap: widget.onTap ?? widget.onToggle,
      onLongPress: widget.onLongPress,
      enableTilt: widget.enableTilt,
      background: background,
      foreground: foreground,
    );
  }
}
