import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../main_shell.dart';
import '../../tasks/models/task.dart';
import '../../tasks/providers/task_provider.dart';
import '../providers/ai_chat_provider.dart';
import '../widgets/pookie_avatar.dart';
import '../widgets/chat_message_bubble.dart';
import '../widgets/chat_drawer.dart';
import '../widgets/ai_settings_dialog.dart';
import '../../../widgets/wallpaper_contrast.dart';

class FlowAiScreen extends HookConsumerWidget {
  const FlowAiScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    final isDark = theme.isDark;
    final tasks = ref.watch(taskListProvider);
    final aiState = ref.watch(aiChatProvider);
    final messages = aiState.currentMessages;
    final isThinking = aiState.isThinking;
    final config = aiState.config;

    final textController = useTextEditingController();
    final scrollController = useScrollController();
    final scaffoldKey = useMemoized(() => GlobalKey<ScaffoldState>());

    // Auto-scroll to bottom on message list change or thinking state change
    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scrollController.hasClients) {
          scrollController.animateTo(
            scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutQuad,
          );
        }
      });
      return null;
    }, [messages.length, isThinking]);

    void handleSend([String? presetText]) {
      final textToSend = presetText ?? textController.text;
      if (textToSend.trim().isEmpty) return;
      HapticFeedback.lightImpact();
      if (presetText == null) {
        textController.clear();
      }
      ref.read(aiChatProvider.notifier).sendMessage(textToSend);
    }

    return Scaffold(
      key: scaffoldKey,
      backgroundColor: Colors.transparent, // app backdrop (wallpaper) shows through
      drawer: ChatDrawer(
        isDark: isDark,
        onOpenSettings: () => showAiSettingsDialog(context, ref, isDark),
      ),
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF1A1826) : Colors.white,
        elevation: 0,
        scrolledUnderElevation: 2,
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFF8B5CF6).withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.menu_rounded, color: Color(0xFF8B5CF6), size: 20),
          ),
          onPressed: () => scaffoldKey.currentState?.openDrawer(),
          tooltip: 'Chat History',
        ),
        title: Row(
          children: [
            const PookieAvatar(size: 36, isAnimated: true, showBadge: true),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(
                      'Flow',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF191C1D),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF8B5CF6), Color(0xFF6366F1)],
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'AI',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  'AI Companion • Online',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.folder_special_rounded, size: 20),
            color: const Color(0xFF238636),
            tooltip: 'Projects Workspace (Swipe Right on Flow)',
            onPressed: () {
              ref.read(activeWorkspaceModeProvider.notifier).state =
                  ActiveWorkspaceMode.projects;
            },
          ),
          IconButton(
            icon: const Icon(Icons.terminal_rounded, size: 20),
            color: const Color(0xFF0058BE),
            tooltip: 'Coding Workspace (Swipe Left on Flow)',
            onPressed: () {
              ref.read(activeWorkspaceModeProvider.notifier).state =
                  ActiveWorkspaceMode.coding;
            },
          ),
          IconButton(
            icon: const Icon(Icons.add_comment_rounded, size: 20),
            color: const Color(0xFF8B5CF6),
            tooltip: 'New Conversation',
            onPressed: () {
              ref.read(aiChatProvider.notifier).createNewSession();
            },
          ),
          IconButton(
            icon: const Icon(Icons.tune_rounded, size: 20),
            color: isDark ? Colors.white70 : Colors.black54,
            tooltip: 'Gemini API Settings',
            onPressed: () => showAiSettingsDialog(context, ref, isDark),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // Messages View
          Expanded(
            child: messages.isEmpty
                ? _buildEmptyState(context, isDark, config.userName, handleSend)
                : ListView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.only(top: 10, bottom: 16),
                    itemCount: messages.length + (isThinking ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == messages.length && isThinking) {
                        return _buildThinkingBubble(isDark);
                      }
                      final msg = messages[index];
                      return ChatMessageBubble(
                        message: msg,
                        isDark: isDark,
                        userName: config.userName,
                      );
                    },
                  ),
          ),

          // Suggestion Chips
          _buildQuickChips(isDark, tasks, handleSend),

          // Bottom Input Bar
          _buildInputBar(
            context,
            isDark,
            textController,
            isThinking,
            () => handleSend(),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool isDark, String userName, Function(String) onPreset) {
    final hour = DateTime.now().hour;
    final timeGreeting = (hour >= 5 && hour < 12)
        ? 'Good morning'
        : (hour >= 12 && hour < 17)
            ? 'Good afternoon'
            : (hour >= 17 && hour < 22)
                ? 'Good evening'
                : 'Hey';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const PookieAvatar(size: 80, isAnimated: true, showBadge: true),
            const SizedBox(height: 18),
            Text(
              '$timeGreeting, $userName! 👋',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: context.backdropText(isDark ? Colors.white : const Color(0xFF191C1D)),
                shadows: context.backdropShadows,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'I am Flow, your AI companion for staying productive and organized.\nChat with me freely, plan your schedule, or tap a quick briefing below.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13.5,
                height: 1.45,
                color: context.backdropMuted(isDark ? Colors.white60 : Colors.black54),
                shadows: context.backdropShadows,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThinkingBubble(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PookieAvatar(size: 34, isAnimated: true),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1C1A27) : const Color(0xFFFBFBFE),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF8B5CF6).withOpacity(0.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF8B5CF6)),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Flow is preparing your briefing...',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickChips(bool isDark, List<Task> tasks, Function(String) onPreset) {
    final now = DateTime.now();
    final hour = now.hour;
    final timeGreetingChip = (hour >= 5 && hour < 12)
        ? '🌅 Good morning'
        : (hour >= 12 && hour < 17)
            ? '☀️ Good afternoon'
            : (hour >= 17 && hour < 22)
                ? '🌆 Good evening'
                : '🌙 Working late';

    final overdueTasks = tasks.where((t) =>
        !t.isCompleted &&
        t.dueDate != null &&
        t.dueDate!.isBefore(now)).toList();

    final pendingTasks = tasks.where((t) => !t.isCompleted).toList();

    final chips = <String>[];
    chips.add(timeGreetingChip);

    if (overdueTasks.isNotEmpty) {
      chips.add('⚠️ Overdue (${overdueTasks.length}) - Reschedule?');
    }

    if (pendingTasks.isNotEmpty) {
      chips.add('🎯 What should I focus on next?');
    }

    chips.addAll([
      '📋 What is on my plate today?',
      '📈 Productivity Report',
      '💼 How are my projects?',
      '➕ Add high priority task',
    ]);

    return Container(
      height: 38,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final label = chips[i];
          return ActionChip(
            label: Text(label),
            labelStyle: TextStyle(
              fontFamily: 'Inter',
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: isDark ? const Color(0xFFDDD6FE) : const Color(0xFF5B21B6),
            ),
            backgroundColor: isDark
                ? const Color(0xFF28253D)
                : const Color(0xFFEDE9FE),
            side: BorderSide(
              color: const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.3 : 0.2),
              width: 1,
            ),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            onPressed: () {
              HapticFeedback.selectionClick();
              // Strip emoji prefix when sending preset command
              final cleanText = label.replaceFirst(RegExp(r'^[^\w\s]+\s*'), '');
              onPreset(cleanText);
            },
          );
        },
      ),
    );
  }

  Widget _buildInputBar(
    BuildContext context,
    bool isDark,
    TextEditingController controller,
    bool isThinking,
    VoidCallback onSend,
  ) {
    return Container(
      padding: EdgeInsets.only(
        left: 14,
        right: 14,
        top: 8,
        bottom: MediaQuery.of(context).padding.bottom + 10,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF181724) : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark ? Colors.white10 : Colors.black.withOpacity(0.06),
          ),
        ),
      ),
      child: Row(
        children: [
          // Text Field
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF232135) : const Color(0xFFF1F3F9),
                borderRadius: BorderRadius.circular(24),
              ),
              child: TextField(
                controller: controller,
                enabled: !isThinking,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14.5,
                  color: isDark ? Colors.white : const Color(0xFF191C1D),
                ),
                decoration: InputDecoration(
                  hintText: 'Talk to Flow in your own words...',
                  hintStyle: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                  border: InputBorder.none,
                ),
                onSubmitted: (_) => onSend(),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Send Button
          InkWell(
            onTap: isThinking
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    onSend();
                  },
            borderRadius: BorderRadius.circular(24),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isThinking
                      ? [Colors.grey, Colors.grey]
                      : const [Color(0xFF8B5CF6), Color(0xFF0058BE)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                boxShadow: isThinking
                    ? null
                    : [
                        BoxShadow(
                          color: const Color(0xFF8B5CF6).withValues(alpha: 0.35),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
              ),
              child: const Icon(
                Icons.send_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
