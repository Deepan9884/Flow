import 'package:flutter/foundation.dart' hide Category;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../models/ai_config.dart';
import '../models/chat_message.dart';
import '../models/chat_session.dart';
import '../services/ai_storage_service.dart';
import '../services/gemini_service.dart';
import '../../tasks/providers/task_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../../categories/models/category.dart';
import '../../profile/providers/user_profile_provider.dart';

class AiChatState {
  final List<ChatSession> sessions;
  final String? currentSessionId;
  final bool isThinking;
  final AiConfig config;

  const AiChatState({
    this.sessions = const [],
    this.currentSessionId,
    this.isThinking = false,
    this.config = const AiConfig(),
  });

  ChatSession? get currentSession {
    if (sessions.isEmpty) return null;
    if (currentSessionId == null) return sessions.first;
    return sessions.firstWhere(
      (s) => s.id == currentSessionId,
      orElse: () => sessions.first,
    );
  }

  List<ChatMessage> get currentMessages => currentSession?.messages ?? const [];

  AiChatState copyWith({
    List<ChatSession>? sessions,
    String? currentSessionId,
    bool? isThinking,
    AiConfig? config,
  }) {
    return AiChatState(
      sessions: sessions ?? this.sessions,
      currentSessionId: currentSessionId ?? this.currentSessionId,
      isThinking: isThinking ?? this.isThinking,
      config: config ?? this.config,
    );
  }
}

final aiChatProvider = StateNotifierProvider<AiChatNotifier, AiChatState>((ref) {
  return AiChatNotifier(ref);
});

class AiChatNotifier extends StateNotifier<AiChatState> {
  final Ref _ref;

  AiChatNotifier(this._ref) : super(const AiChatState()) {
    _init();
  }

  static String getTimeGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Good morning';
    if (hour >= 12 && hour < 17) return 'Good afternoon';
    if (hour >= 17 && hour < 22) return 'Good evening';
    return 'Hey';
  }

  Future<void> _init() async {
    final loadedConfig = await AiStorageService.loadConfig();
    var loadedSessions = await AiStorageService.loadSessions();

    if (loadedSessions.isEmpty) {
      // Create initial welcome session from Flow PA
      final initialId = const Uuid().v4();
      final greeting = getTimeGreeting();
      final welcomeMsg = ChatMessage(
        id: const Uuid().v4(),
        role: 'assistant',
        content:
            '$greeting, ${loadedConfig.userName}! 👋\n\nI am Flow, your AI companion for staying productive and organized.\n\nYou can talk to me naturally in your own words:\n• 📋 "What do I have going on today?"\n• ➕ "Add buy groceries for today" or "Remind me to hit the gym under fitness"\n• 📊 "How is my productivity going?"\n• 📈 "How often do I do my projects?"\n• 🎯 "Mark gym completed"\n\nHow can I help you right now, ${loadedConfig.userName}?',
        timestamp: DateTime.now(),
        actionBadge: 'Flow Ready',
      );

      final defaultSession = ChatSession(
        id: initialId,
        title: 'Welcome Briefing',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        messages: [welcomeMsg],
      );
      loadedSessions = [defaultSession];
      await AiStorageService.saveSessions(loadedSessions);
    }

    state = state.copyWith(
      config: loadedConfig,
      sessions: loadedSessions,
      currentSessionId: loadedSessions.first.id,
    );
  }

  /// Re-reads saved conversations in place (used after cloud sync). Keeps the
  /// open conversation and any reply that is still being generated.
  Future<void> reloadSessions() async {
    final loaded = await AiStorageService.loadSessions();
    if (!mounted || loaded.isEmpty || state.isThinking) return;
    final current = state.currentSessionId;
    final keep = loaded.any((s) => s.id == current) ? current : loaded.first.id;
    state = state.copyWith(sessions: loaded, currentSessionId: keep);
  }

  Future<void> updateConfig(AiConfig newConfig) async {
    state = state.copyWith(config: newConfig);
    await AiStorageService.saveConfig(newConfig);
  }

  Future<void> createNewSession() async {
    final newId = const Uuid().v4();
    final greeting = getTimeGreeting();
    final newSession = ChatSession(
      id: newId,
      title: 'New Conversation',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      messages: [
        ChatMessage(
          id: const Uuid().v4(),
          role: 'assistant',
          content: '$greeting, ${state.config.userName}! 👋 What would you like to plan or organize right now?',
          timestamp: DateTime.now(),
          actionBadge: 'New Session',
        )
      ],
    );

    final updated = [newSession, ...state.sessions];
    state = state.copyWith(
      sessions: updated,
      currentSessionId: newId,
    );
    await AiStorageService.saveSessions(updated);
  }

  void selectSession(String sessionId) {
    state = state.copyWith(currentSessionId: sessionId);
  }

  Future<void> deleteSession(String sessionId) async {
    final updated = state.sessions.where((s) => s.id != sessionId).toList();
    if (updated.isEmpty) {
      await createNewSession();
      return;
    }
    final nextId = (state.currentSessionId == sessionId) ? updated.first.id : state.currentSessionId;
    state = state.copyWith(sessions: updated, currentSessionId: nextId);
    await AiStorageService.saveSessions(updated);
  }

  Future<void> clearAllSessions() async {
    await createNewSession();
  }

  Future<void> sendMessage(String text) async {
    if (text.trim().isEmpty || state.isThinking) return;

    final session = state.currentSession;
    if (session == null) return;

    final userMessage = ChatMessage(
      id: const Uuid().v4(),
      role: 'user',
      content: text.trim(),
      timestamp: DateTime.now(),
    );

    // Append user message immediately
    final sessionWithUser = session.copyWith(
      messages: [...session.messages, userMessage],
      updatedAt: DateTime.now(),
      title: session.messages.length <= 1
          ? (text.length > 28 ? '${text.substring(0, 28)}...' : text)
          : session.title,
    );

    final sessionsWithUser = state.sessions.map((s) => s.id == session.id ? sessionWithUser : s).toList();
    state = state.copyWith(
      sessions: sessionsWithUser,
      isThinking: true,
    );

    try {
      final currentTasks = _ref.read(taskListProvider);
      final currentCategories = _ref.read(categoryListProvider);
      final userProfile = _ref.read(userProfileProvider);

      // Process message via GeminiService
      final result = await GeminiService.processMessage(
        userPrompt: text.trim(),
        history: sessionWithUser.messages,
        config: state.config,
        currentTasks: currentTasks,
        currentCategories: currentCategories,
        currentProjects: userProfile.repositories,
        onAddTask: ({
          required String title,
          String? categoryName,
          DateTime? dueDate,
          int priority = 0,
          String? notes,
        }) async {
          List<String> categoryIds = [];
          if (categoryName != null && categoryName.isNotEmpty) {
            final catList = _ref.read(categoryListProvider);
            final existing = catList.firstWhere(
              (c) => c.name.toLowerCase() == categoryName.toLowerCase(),
              orElse: () => const Category(uuid: '', name: '', colorValue: 0),
            );
            if (existing.uuid.isNotEmpty) {
              categoryIds.add(existing.uuid);
            } else {
              // Create category automatically
              final newColor = _pickCategoryColor(categoryName);
              await _ref.read(categoryListProvider.notifier).addCategory(
                    name: _capitalize(categoryName),
                    colorValue: newColor,
                  );
              final refreshed = _ref.read(categoryListProvider);
              final newlyAdded = refreshed.firstWhere(
                (c) => c.name.toLowerCase() == categoryName.toLowerCase(),
                orElse: () => const Category(uuid: '', name: '', colorValue: 0),
              );
              if (newlyAdded.uuid.isNotEmpty) {
                categoryIds.add(newlyAdded.uuid);
              }
            }
          }

          final knownIds = _ref.read(taskListProvider).map((t) => t.uuid).toSet();
          await _ref.read(taskListProvider.notifier).addTask(
                title: title,
                notes: notes,
                dueDate: dueDate,
                priority: priority,
                categoryIds: categoryIds,
              );

          // Pick the task that is actually new (titles can be duplicated).
          final refreshedTasks = _ref.read(taskListProvider);
          return refreshedTasks.where((t) => !knownIds.contains(t.uuid)).firstOrNull ??
              refreshedTasks.where((t) => t.title == title).firstOrNull;
        },
        onToggleTask: (taskId) async {
          await _ref.read(taskListProvider.notifier).toggleTask(taskId);
          return true;
        },
        onDeleteTask: (taskId) async {
          await _ref.read(taskListProvider.notifier).deleteTask(taskId);
          return true;
        },
        onUpdateTask: (taskId, {newTitle, newDueDate, newPriority, newNotes}) async {
          await _ref.read(taskListProvider.notifier).updateTask(
                taskId,
                title: newTitle,
                dueDate: newDueDate,
                priority: newPriority,
                notes: newNotes,
              );
          return true;
        },
        onAddSubtask: (taskId, subtaskTitle) async {
          await _ref.read(taskListProvider.notifier).addSubtask(taskId, subtaskTitle);
          return true;
        },
      );

      final assistantMessage = ChatMessage(
        id: const Uuid().v4(),
        role: 'assistant',
        content: result.textResponse,
        timestamp: DateTime.now(),
        taskPreviews: result.taskPreviews,
        actionBadge: result.actionBadge,
      );

      final completedSession = sessionWithUser.copyWith(
        messages: [...sessionWithUser.messages, assistantMessage],
        updatedAt: DateTime.now(),
      );

      final allSessions = state.sessions.map((s) => s.id == session.id ? completedSession : s).toList();
      state = state.copyWith(
        sessions: allSessions,
        isThinking: false,
      );
      await AiStorageService.saveSessions(allSessions);
    } catch (e) {
      debugPrint('Error in Flow AI sendMessage: $e');
      String userFriendlyMessage;
      final errorStr = e.toString().toLowerCase();
      if (errorStr.contains('socketexception') || errorStr.contains('network') || errorStr.contains('failed host lookup')) {
        userFriendlyMessage = "I couldn't reach the internet just now, ${state.config.userName}. Please check your connection. In the meantime, I'm still ready to help offline!";
      } else if (errorStr.contains('401') || errorStr.contains('403') || errorStr.contains('api key')) {
        userFriendlyMessage = "It looks like there's an issue with your Gemini API key, ${state.config.userName}. You can update or check it in AI Settings (gear icon in the top bar).";
      } else if (errorStr.contains('quota') || errorStr.contains('429')) {
        userFriendlyMessage = "Your Gemini API quota or rate limit was momentarily reached. I've got your back in offline assistant mode!";
      } else {
        userFriendlyMessage = 'I hit a momentary snag while processing that, ${state.config.userName}. Could you try again or rephrase?';
      }

      final errorMsg = ChatMessage(
        id: const Uuid().v4(),
        role: 'assistant',
        content: userFriendlyMessage,
        timestamp: DateTime.now(),
        isError: true,
      );

      final errorSession = sessionWithUser.copyWith(
        messages: [...sessionWithUser.messages, errorMsg],
      );
      final allSessions = state.sessions.map((s) => s.id == session.id ? errorSession : s).toList();
      state = state.copyWith(
        sessions: allSessions,
        isThinking: false,
      );
      await AiStorageService.saveSessions(allSessions);
    }
  }

  static String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }

  static int _pickCategoryColor(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('leisure') || lower.contains('fun')) return 0xFFEC4899; // Pink
    if (lower.contains('work') || lower.contains('office')) return 0xFF0058BE; // Blue
    if (lower.contains('project') || lower.contains('dev')) return 0xFF8B5CF6; // Purple
    if (lower.contains('health') || lower.contains('gym')) return 0xFF10B981; // Green
    if (lower.contains('shop') || lower.contains('buy')) return 0xFFF59E0B; // Amber
    return 0xFF06B6D4; // Cyan
  }
}
