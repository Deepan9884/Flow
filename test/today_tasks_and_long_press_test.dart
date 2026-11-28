import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:flow_todo/features/tasks/models/task.dart';
import 'package:flow_todo/features/tasks/models/recurrence_rule.dart';
import 'package:flow_todo/features/tasks/providers/task_provider.dart';
import 'package:flow_todo/features/categories/providers/category_provider.dart';
import 'package:flow_todo/features/categories/models/category.dart';
import 'package:flow_todo/features/profile/providers/user_profile_provider.dart';
import 'package:flow_todo/features/profile/models/user_profile.dart';
import 'package:flow_todo/features/tasks/utils/recurrence.dart';
import 'package:flow_todo/features/tasks/screens/home_screen.dart';
import 'package:flow_todo/features/tasks/screens/desktop_home_view.dart';

class _MockTaskNotifier extends StateNotifier<List<Task>> implements TaskNotifier {
  _MockTaskNotifier(super.state);

  String? lastToggledUuid;

  @override
  Future<void> reloadTasks() async {}

  @override
  Future<void> toggleTask(String taskId) async {
    lastToggledUuid = taskId;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('isTaskForToday logic tests', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 14, 0);

    test('Identifies today task as for today', () {
      final taskToday = Task(
        uuid: 'task-today',
        title: 'Due Today',
        dueDate: today,
        categoryIds: [],
        subtasks: [],
        createdAt: now,
        updatedAt: now,
      );
      expect(isTaskForToday(taskToday, now), isTrue);
    });

    test('Excludes future task (due tomorrow)', () {
      final taskTomorrow = Task(
        uuid: 'task-tomorrow',
        title: 'Due Tomorrow',
        dueDate: now.add(const Duration(days: 1)),
        categoryIds: [],
        subtasks: [],
        createdAt: now,
        updatedAt: now,
      );
      expect(isTaskForToday(taskTomorrow, now), isFalse);
    });

    test('Includes overdue uncompleted task from yesterday', () {
      final taskOverdue = Task(
        uuid: 'task-overdue',
        title: 'Due Yesterday',
        dueDate: now.subtract(const Duration(days: 1)),
        isCompleted: false,
        categoryIds: [],
        subtasks: [],
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now,
      );
      expect(isTaskForToday(taskOverdue, now), isTrue);
    });

    test('Excludes task completed yesterday', () {
      final taskCompletedYesterday = Task(
        uuid: 'task-done-yesterday',
        title: 'Done Yesterday',
        dueDate: now.subtract(const Duration(days: 1)),
        isCompleted: true,
        completedAt: now.subtract(const Duration(days: 1)),
        categoryIds: [],
        subtasks: [],
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(days: 1)),
      );
      expect(isTaskForToday(taskCompletedYesterday, now), isFalse);
    });

    test('Includes task completed today', () {
      final taskCompletedToday = Task(
        uuid: 'task-done-today',
        title: 'Done Today',
        dueDate: today,
        isCompleted: true,
        completedAt: now,
        categoryIds: [],
        subtasks: [],
        createdAt: now,
        updatedAt: now,
      );
      expect(isTaskForToday(taskCompletedToday, now), isTrue);
    });

    test('Includes recurring daily task', () {
      final recurringDaily = Task(
        uuid: 'task-daily',
        title: 'Daily Habits',
        categoryIds: [],
        subtasks: [],
        recurrence: const RecurrenceRule(frequency: RecurrenceFrequency.daily),
        createdAt: now.subtract(const Duration(days: 5)),
        updatedAt: now,
      );
      expect(isTaskForToday(recurringDaily, now), isTrue);
    });
  });

  group('Main area tasks view & long press interaction', () {
    final now = DateTime.now();

    final taskToday = Task(
      uuid: 'task-1',
      title: 'Current Day Task Alpha',
      dueDate: now.add(const Duration(hours: 1)),
      priority: 1,
      isCompleted: false,
      categoryIds: [],
      subtasks: [],
      createdAt: now,
      updatedAt: now,
    );

    final taskTomorrow = Task(
      uuid: 'task-2',
      title: 'Tomorrow Future Task Beta',
      dueDate: now.add(const Duration(days: 1)),
      priority: 2,
      isCompleted: false,
      categoryIds: [],
      subtasks: [],
      createdAt: now,
      updatedAt: now,
    );

    testWidgets('DesktopHomeView only renders current day task and opens edit options on long press',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockTasks = _MockTaskNotifier([taskToday, taskTomorrow]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskListProvider.overrideWith((ref) => mockTasks),
            categoryListProvider.overrideWith((ref) => CategoryNotifierMock([])),
            userProfileProvider.overrideWith((ref) => UserProfileNotifierMock(const UserProfile(name: 'Test'))),
          ],
          child: const MaterialApp(
            home: DesktopHomeView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify that Current Day Task appears in the main area
      expect(find.text('Current Day Task Alpha'), findsOneWidget);
      // Verify that Tomorrow's Task DOES NOT appear in the main area
      expect(find.text('Tomorrow Future Task Beta'), findsNothing);

      // Verify single tap toggles completion instead of opening editing sheet
      await tester.tap(find.text('Current Day Task Alpha'));
      await tester.pumpAndSettle();
      expect(mockTasks.lastToggledUuid, equals('task-1'));
      expect(find.byType(BottomSheet), findsNothing);

      // Verify long press opens the editing options / task detail sheet
      await tester.longPress(find.text('Current Day Task Alpha'));
      await tester.pumpAndSettle();

      // Expect task detail sheet / editor to appear
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    testWidgets('HomeScreen (mobile) only renders current day task and opens edit options on long press',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(600, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockTasks = _MockTaskNotifier([taskToday, taskTomorrow]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskListProvider.overrideWith((ref) => mockTasks),
            categoryListProvider.overrideWith((ref) => CategoryNotifierMock([])),
            userProfileProvider.overrideWith((ref) => UserProfileNotifierMock(const UserProfile(name: 'Test'))),
          ],
          child: const MaterialApp(
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify current day task appears
      expect(find.text('Current Day Task Alpha'), findsOneWidget);
      // Verify future task does not appear
      expect(find.text('Tomorrow Future Task Beta'), findsNothing);

      // Verify single tap toggles task without opening editing sheet
      await tester.tap(find.text('Current Day Task Alpha'));
      await tester.pumpAndSettle();
      expect(mockTasks.lastToggledUuid, equals('task-1'));
      expect(find.byType(BottomSheet), findsNothing);

      // Verify long press opens editing sheet
      await tester.longPress(find.text('Current Day Task Alpha'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
    });
  });
}

class CategoryNotifierMock extends StateNotifier<List<Category>> implements CategoryNotifier {
  CategoryNotifierMock(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class UserProfileNotifierMock extends StateNotifier<UserProfile> implements UserProfileNotifier {
  UserProfileNotifierMock(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
