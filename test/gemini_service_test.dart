import 'package:flutter_test/flutter_test.dart';
import 'package:flow_todo/features/ai/models/ai_config.dart';
import 'package:flow_todo/features/ai/services/gemini_service.dart';
import 'package:flow_todo/features/tasks/models/task.dart';
import 'package:flow_todo/features/tasks/models/subtask.dart';
import 'package:flow_todo/features/categories/models/category.dart';

void main() {
  group('AiConfig Tests', () {
    test('Default model is a real, supported Gemini model', () {
      expect(AiConfig.defaultModel, equals('gemini-1.5-flash'));
      expect(AiConfig.availableModels, contains('gemini-1.5-flash'));
      expect(AiConfig.availableModels, contains('gemini-2.0-flash'));
      expect(AiConfig.availableModels, contains('gemini-1.5-flash-8b'));
      expect(AiConfig.availableModels, contains('gemini-1.5-pro'));
      expect(AiConfig.availableModels, contains('gemini-2.0-flash-lite'));
    });

    test('Normalizes invalid legacy models to defaultModel', () {
      final config = AiConfig.fromJson({
        'apiKey': 'dummy_key',
        'model': 'gemini-3.8-flash',
        'userName': 'Deepan',
      });
      expect(config.model, equals('gemini-1.5-flash'));
      expect(config.apiKey, equals('dummy_key'));
      expect(config.userName, equals('Deepan'));
    });
  });

  group('GeminiService Local Engine Tests (Zero Failures Guaranteed)', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final yesterday = today.subtract(const Duration(days: 2));

    final categories = [
      const Category(uuid: 'cat-work', name: 'Work', colorValue: 0xFF0058BE),
      const Category(uuid: 'cat-shopping', name: 'Shopping', colorValue: 0xFFF59E0B),
      const Category(uuid: 'cat-health', name: 'Health', colorValue: 0xFF10B981),
    ];

    final sampleTasks = [
      Task(
        uuid: 'task-1',
        title: 'Submit tax documents',
        dueDate: yesterday,
        priority: 2,
        isCompleted: false,
        categoryIds: ['cat-work'],
        subtasks: const [],
        createdAt: yesterday.subtract(const Duration(days: 3)),
        updatedAt: yesterday,
      ),
      Task(
        uuid: 'task-2',
        title: 'Team sync meeting',
        dueDate: today,
        priority: 1,
        isCompleted: false,
        categoryIds: ['cat-work'],
        subtasks: const [],
        createdAt: today,
        updatedAt: today,
      ),
      Task(
        uuid: 'task-3',
        title: 'Buy groceries',
        dueDate: tomorrow,
        priority: 0,
        isCompleted: false,
        categoryIds: ['cat-shopping'],
        subtasks: const [
          Subtask(uuid: 'sub-1', title: 'Apples', isDone: true),
          Subtask(uuid: 'sub-2', title: 'Milk', isDone: false),
        ],
        createdAt: today,
        updatedAt: today,
      ),
      Task(
        uuid: 'task-4',
        title: 'Morning workout',
        dueDate: today,
        priority: 1,
        isCompleted: true,
        categoryIds: ['cat-health'],
        subtasks: const [],
        createdAt: today,
        updatedAt: today,
      ),
    ];

    test('Quick Chip: "What should I focus on next?" ranks tasks by urgency', () async {
      final result = await GeminiService.processMessage(
        userPrompt: 'What should I focus on next?',
        history: const [],
        config: const AiConfig(userName: 'Deepan'),
        currentTasks: sampleTasks,
        currentCategories: categories,
        onAddTask: ({categoryName, dueDate, notes, priority = 0, required title}) async => null,
        onToggleTask: (_) async => true,
        onDeleteTask: (_) async => true,
        onUpdateTask: (_, {newDueDate, newNotes, newPriority, newTitle}) async => true,
        onAddSubtask: (_, __) async => true,
      );

      expect(result.actionBadge, equals('Focus Recommendation'));
      expect(result.textResponse, contains('Submit tax documents'));
      expect(result.taskPreviews.isNotEmpty, isTrue);
    });

    test('Quick Chip: "Overdue tasks" returns overdue tasks clearly', () async {
      final result = await GeminiService.processMessage(
        userPrompt: 'What is overdue?',
        history: const [],
        config: const AiConfig(userName: 'Deepan'),
        currentTasks: sampleTasks,
        currentCategories: categories,
        onAddTask: ({categoryName, dueDate, notes, priority = 0, required title}) async => null,
        onToggleTask: (_) async => true,
        onDeleteTask: (_) async => true,
        onUpdateTask: (_, {newDueDate, newNotes, newPriority, newTitle}) async => true,
        onAddSubtask: (_, __) async => true,
      );

      expect(result.actionBadge, equals('Overdue Tasks'));
      expect(result.textResponse, contains('Submit tax documents'));
      expect(result.taskPreviews.any((t) => t.title == 'Submit tax documents'), isTrue);
    });

    test('Quick Chip: "What is on my plate today?" lists today tasks', () async {
      final result = await GeminiService.processMessage(
        userPrompt: 'What is on my plate today?',
        history: const [],
        config: const AiConfig(userName: 'Deepan'),
        currentTasks: sampleTasks,
        currentCategories: categories,
        onAddTask: ({categoryName, dueDate, notes, priority = 0, required title}) async => null,
        onToggleTask: (_) async => true,
        onDeleteTask: (_) async => true,
        onUpdateTask: (_, {newDueDate, newNotes, newPriority, newTitle}) async => true,
        onAddSubtask: (_, __) async => true,
      );

      expect(result.actionBadge, equals("Today's Agenda"));
      expect(result.textResponse, contains('Team sync meeting'));
    });

    test('General task query: "What are my tasks?" shows pending backlog', () async {
      final result = await GeminiService.processMessage(
        userPrompt: 'What are my tasks?',
        history: const [],
        config: const AiConfig(userName: 'Deepan'),
        currentTasks: sampleTasks,
        currentCategories: categories,
        onAddTask: ({categoryName, dueDate, notes, priority = 0, required title}) async => null,
        onToggleTask: (_) async => true,
        onDeleteTask: (_) async => true,
        onUpdateTask: (_, {newDueDate, newNotes, newPriority, newTitle}) async => true,
        onAddSubtask: (_, __) async => true,
      );

      expect(result.actionBadge, equals('Your Tasks'));
      expect(result.textResponse, contains('Submit tax documents'));
      expect(result.textResponse, contains('Buy groceries'));
    });

    test('Subtask creation: "Add subtask buy eggs to groceries"', () async {
      String? addedToTaskId;
      String? addedSubtaskTitle;

      final result = await GeminiService.processMessage(
        userPrompt: 'Add subtask buy eggs to groceries',
        history: const [],
        config: const AiConfig(userName: 'Deepan'),
        currentTasks: sampleTasks,
        currentCategories: categories,
        onAddTask: ({categoryName, dueDate, notes, priority = 0, required title}) async => null,
        onToggleTask: (_) async => true,
        onDeleteTask: (_) async => true,
        onUpdateTask: (_, {newDueDate, newNotes, newPriority, newTitle}) async => true,
        onAddSubtask: (taskId, title) async {
          addedToTaskId = taskId;
          addedSubtaskTitle = title;
          return true;
        },
      );

      expect(result.actionBadge, equals('Subtask Added'));
      expect(addedToTaskId, equals('task-3'));
      expect(addedSubtaskTitle, equals('buy eggs'));
      expect(result.textResponse, contains('buy eggs'));
    });

    test('Natural task creation: "buy fresh bread tomorrow under shopping"', () async {
      String? createdTitle;
      String? createdCategory;
      DateTime? createdDueDate;

      final result = await GeminiService.processMessage(
        userPrompt: 'buy fresh bread tomorrow under shopping',
        history: const [],
        config: const AiConfig(userName: 'Deepan'),
        currentTasks: sampleTasks,
        currentCategories: categories,
        onAddTask: ({categoryName, dueDate, notes, priority = 0, required title}) async {
          createdTitle = title;
          createdCategory = categoryName;
          createdDueDate = dueDate;
          return Task(
            uuid: 'task-new',
            title: title,
            dueDate: dueDate,
            priority: priority,
            isCompleted: false,
            categoryIds: [],
            subtasks: const [],
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          );
        },
        onToggleTask: (_) async => true,
        onDeleteTask: (_) async => true,
        onUpdateTask: (_, {newDueDate, newNotes, newPriority, newTitle}) async => true,
        onAddSubtask: (_, __) async => true,
      );

      expect(result.actionBadge, equals('Task Created'));
      expect(createdTitle, equals('Buy fresh bread'));
      expect(createdCategory, equals('shopping'));
      expect(createdDueDate?.day, equals(tomorrow.day));
      expect(result.textResponse, contains('Buy fresh bread'));
    });

    test('Task completion: matches existing task and toggles', () async {
      String? toggledId;

      final result = await GeminiService.processMessage(
        userPrompt: 'Complete team sync',
        history: const [],
        config: const AiConfig(userName: 'Deepan'),
        currentTasks: sampleTasks,
        currentCategories: categories,
        onAddTask: ({categoryName, dueDate, notes, priority = 0, required title}) async => null,
        onToggleTask: (id) async {
          toggledId = id;
          return true;
        },
        onDeleteTask: (_) async => true,
        onUpdateTask: (_, {newDueDate, newNotes, newPriority, newTitle}) async => true,
        onAddSubtask: (_, __) async => true,
      );

      expect(result.actionBadge, equals('Task Completed'));
      expect(toggledId, equals('task-2'));
      expect(result.textResponse, contains('Team sync meeting'));
    });

    test('Task completion failure: non-existent task returns friendly error, not canned intro', () async {
      final result = await GeminiService.processMessage(
        userPrompt: 'Complete wash spaceship',
        history: const [],
        config: const AiConfig(userName: 'Deepan'),
        currentTasks: sampleTasks,
        currentCategories: categories,
        onAddTask: ({categoryName, dueDate, notes, priority = 0, required title}) async => null,
        onToggleTask: (_) async => true,
        onDeleteTask: (_) async => true,
        onUpdateTask: (_, {newDueDate, newNotes, newPriority, newTitle}) async => true,
        onAddSubtask: (_, __) async => true,
      );

      expect(result.actionBadge, equals('Task Not Found'));
      expect(result.textResponse, contains('couldn\'t find a task matching "wash spaceship"'));
    });

    test('App FAQ: "How to backup"', () async {
      final result = await GeminiService.processMessage(
        userPrompt: 'How to backup my data?',
        history: const [],
        config: const AiConfig(userName: 'Deepan'),
        currentTasks: sampleTasks,
        currentCategories: categories,
        onAddTask: ({categoryName, dueDate, notes, priority = 0, required title}) async => null,
        onToggleTask: (_) async => true,
        onDeleteTask: (_) async => true,
        onUpdateTask: (_, {newDueDate, newNotes, newPriority, newTitle}) async => true,
        onAddSubtask: (_, __) async => true,
      );

      expect(result.actionBadge, equals('Flow Help'));
      expect(result.textResponse, contains('Settings'));
    });
  });
}
