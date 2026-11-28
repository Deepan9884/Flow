import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:flow_todo/main_shell.dart';
import 'package:flow_todo/features/tasks/screens/desktop_home_view.dart';
import 'package:flow_todo/features/tasks/screens/kanban_screen.dart';
import 'package:flow_todo/features/calendar/screens/calendar_screen.dart';
import 'package:flow_todo/features/tasks/models/task.dart';
import 'package:flow_todo/features/tasks/models/subtask.dart';
import 'package:flow_todo/features/tasks/providers/task_provider.dart';
import 'package:flow_todo/features/categories/models/category.dart';
import 'package:flow_todo/features/categories/providers/category_provider.dart';
import 'package:flow_todo/features/profile/models/user_profile.dart';
import 'package:flow_todo/features/profile/providers/user_profile_provider.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall methodCall) async {
        return Directory.systemTemp.path;
      },
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (MethodCall methodCall) async {
        return null;
      },
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (MethodCall methodCall) async {
        return 1;
      },
    );

    try {
      final fontLoader = FontLoader('Inter');
      fontLoader.addFont(File('assets/fonts/Inter-Regular.ttf').readAsBytes().then((bytes) => ByteData.sublistView(bytes)));
      fontLoader.addFont(File('assets/fonts/Inter-Medium.ttf').readAsBytes().then((bytes) => ByteData.sublistView(bytes)));
      fontLoader.addFont(File('assets/fonts/Inter-SemiBold.ttf').readAsBytes().then((bytes) => ByteData.sublistView(bytes)));
      fontLoader.addFont(File('assets/fonts/Inter-Bold.ttf').readAsBytes().then((bytes) => ByteData.sublistView(bytes)));
      await fontLoader.load();
    } catch (e) {
      print('Font load error: $e');
    }

    try {
      final iconFile = File(r'C:\Users\Deepan\.puro\shared\caches\77e2e94772b6eb43759e34ed1ad7da4674e19cab\artifacts\material_fonts\materialicons-regular.otf');
      if (iconFile.existsSync()) {
        final iconLoader = FontLoader('MaterialIcons');
        iconLoader.addFont(iconFile.readAsBytes().then((bytes) => ByteData.sublistView(bytes)));
        await iconLoader.load();
      }
    } catch (e) {
      print('Icon font load error: $e');
    }
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      null,
    );
  });
  final testTasks = [
    Task(
      uuid: 'task-1',
      title: 'Architect Desktop Multi-Device Sync',
      notes: 'Implement Supabase Realtime synchronization between Windows and Mobile with soft deletes and RLS.',
      priority: 3,
      isCompleted: false,
      categoryIds: ['cat-work'],
      subtasks: [
        const Subtask(uuid: 'sub-1', title: 'Define PostgreSQL schema with soft-deletes', isDone: true),
        const Subtask(uuid: 'sub-2', title: 'Build CloudSyncService bridge for Isar', isDone: false),
        const Subtask(uuid: 'sub-3', title: 'Test WebSocket live broadcast', isDone: false),
      ],
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      updatedAt: DateTime.now(),
      dueDate: DateTime.now().add(const Duration(hours: 4)),
    ),
    Task(
      uuid: 'task-2',
      title: 'Refactor Kanban for Wide Desktop Screens',
      notes: 'Render simultaneous 3-column layout with drag targets and hover elevation.',
      priority: 2,
      isCompleted: false,
      categoryIds: ['cat-work'],
      subtasks: [
        const Subtask(uuid: 'sub-4', title: 'Two-pane split layout', isDone: true),
        const Subtask(uuid: 'sub-5', title: 'Drag-and-drop targets', isDone: true),
      ],
      createdAt: DateTime.now().subtract(const Duration(hours: 5)),
      updatedAt: DateTime.now(),
      dueDate: DateTime.now().add(const Duration(days: 1)),
    ),
    Task(
      uuid: 'task-3',
      title: 'Morning Deep Work & Code Review',
      notes: 'Reviewed PR #42 on repository and confirmed all tests pass.',
      priority: 1,
      isCompleted: false,
      categoryIds: ['cat-focus'],
      subtasks: [
        const Subtask(uuid: 'sub-6', title: 'Review pull request diff', isDone: true),
        const Subtask(uuid: 'sub-7', title: 'Verify unit test coverage', isDone: true),
      ],
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
      updatedAt: DateTime.now().subtract(const Duration(hours: 1)),
      dueDate: DateTime.now().add(const Duration(days: 2)),
    ),
    Task(
      uuid: 'task-4',
      title: 'Desktop Fluid Animations & Gestures',
      notes: 'Implement smooth hover states and spring physics transitions.',
      priority: 2,
      isCompleted: false,
      categoryIds: ['cat-design'],
      subtasks: [
        const Subtask(uuid: 'sub-8', title: 'Hover elevation curves', isDone: true),
        const Subtask(uuid: 'sub-9', title: 'Spring animation controllers', isDone: false),
      ],
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
      updatedAt: DateTime.now(),
      dueDate: DateTime.now().add(const Duration(days: 3)),
    ),
    Task(
      uuid: 'task-5',
      title: 'Security Vault & End-to-End Encryption',
      notes: 'Encrypted payload tokens using hardware-backed key store.',
      priority: 3,
      isCompleted: false,
      categoryIds: ['cat-work'],
      subtasks: [
        const Subtask(uuid: 'sub-10', title: 'Generate AES-256 keypair', isDone: false),
        const Subtask(uuid: 'sub-11', title: 'Zero-knowledge client handshake', isDone: false),
      ],
      createdAt: DateTime.now().subtract(const Duration(days: 3)),
      updatedAt: DateTime.now(),
      dueDate: DateTime.now().add(const Duration(days: 4)),
    ),
    Task(
      uuid: 'task-6',
      title: 'Polish Versa UI Typography & Design Tokens',
      notes: 'Inter font tokens, soft ambient blurs, and crisp border radiuses.',
      priority: 1,
      isCompleted: false,
      categoryIds: ['cat-design'],
      subtasks: [
        const Subtask(uuid: 'sub-12', title: 'Inter font metrics configuration', isDone: true),
        const Subtask(uuid: 'sub-13', title: 'Vector painter antialiasing review', isDone: true),
        const Subtask(uuid: 'sub-14', title: 'Dark mode theme token parity', isDone: true),
      ],
      createdAt: DateTime.now().subtract(const Duration(days: 4)),
      updatedAt: DateTime.now(),
      dueDate: DateTime.now().add(const Duration(days: 5)),
    ),
  ];

  final testCategories = [
    const Category(uuid: 'cat-work', name: 'Work', colorValue: 0xFF0058BE, iconName: 'work'),
    const Category(uuid: 'cat-focus', name: 'Focus', colorValue: 0xFF10B981, iconName: 'bolt'),
    const Category(uuid: 'cat-design', name: 'Design', colorValue: 0xFF7C3AED, iconName: 'star'),
  ];

  Future<void> captureScreen(WidgetTester tester, GlobalKey key, String filename) async {
    final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    expect(boundary, isNotNull);
    final image = await boundary!.toImage(pixelRatio: 1.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    expect(byteData, isNotNull);

    final outDir = Directory(r'C:\Users\Deepan\.gemini\antigravity\brain\38252f68-ad4b-4268-ba67-176c55d1028e\screenshots');
    if (!outDir.existsSync()) {
      outDir.createSync(recursive: true);
    }
    final file = File('${outDir.path}/$filename');
    file.writeAsBytesSync(byteData!.buffer.asUint8List());

    final localDir = Directory('build/screenshots');
    if (!localDir.existsSync()) localDir.createSync(recursive: true);
    File('build/screenshots/$filename').writeAsBytesSync(byteData.buffer.asUint8List());

    print('CAPTURED: ${file.path} (${file.lengthSync()} bytes)');
  }

  testWidgets('Capture All Desktop Views', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final currentTab = ValueNotifier<int>(0);
    final repaintKey = GlobalKey();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskListProvider.overrideWith((ref) => _MockTaskNotifier(testTasks)),
          categoryListProvider.overrideWith((ref) => _MockCategoryNotifier(testCategories)),
          userProfileProvider.overrideWith((ref) => _MockUserProfileNotifier(const UserProfile(name: 'Deepan', githubUsername: 'deepan'))),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData.light(useMaterial3: true).copyWith(
            colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF7C3AED)),
          ),
          home: ValueListenableBuilder<int>(
            valueListenable: currentTab,
            builder: (context, tab, _) {
              return RepaintBoundary(
                key: repaintKey,
                child: Scaffold(
                  body: Row(
                    children: [
                      DesktopNavigationSidebar(
                        selectedIndex: tab,
                        workspaceMode: ActiveWorkspaceMode.normal,
                        isDark: false,
                        onTabSelected: (idx) => currentTab.value = idx,
                        onWorkspaceSelected: (_) {},
                      ),
                      Expanded(
                        child: tab == 0
                            ? const DesktopHomeView()
                            : tab == 1
                                ? const KanbanScreen()
                                : const CalendarScreen(),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    // 1. Capture Versa UI Projects Dashboard
    print('STARTING VERSA UI PROJECTS DASHBOARD CAPTURE');
    await tester.pump(const Duration(milliseconds: 300));
    print('PUMP 1 DONE, NOW CAPTURING');
    await captureScreen(tester, repaintKey, 'desktop_home_view.png');
    print('VERSA UI PROJECTS DASHBOARD CAPTURED SUCCESSFULLY!');
    await tester.pumpWidget(const SizedBox());
    currentTab.dispose();
  });
}

class _MockTaskNotifier extends StateNotifier<List<Task>> implements TaskNotifier {
  _MockTaskNotifier(super.state);

  @override
  Future<void> reloadTasks() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockCategoryNotifier extends StateNotifier<List<Category>> implements CategoryNotifier {
  _MockCategoryNotifier(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockUserProfileNotifier extends StateNotifier<UserProfile> implements UserProfileNotifier {
  _MockUserProfileNotifier(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
