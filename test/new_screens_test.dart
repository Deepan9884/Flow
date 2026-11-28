import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flow_todo/core/theme/app_theme.dart';
import 'package:flow_todo/core/theme/theme_config.dart';
import 'package:flow_todo/core/theme/theme_provider.dart';
import 'package:flow_todo/features/analytics/analytics_providers.dart';
import 'package:flow_todo/features/analytics/analytics_screen.dart';
import 'package:flow_todo/features/categories/models/category.dart';
import 'package:flow_todo/features/categories/providers/category_provider.dart';
import 'package:flow_todo/features/coding/models/coding_stats.dart';
import 'package:flow_todo/features/coding/screens/coding_workspace_screen.dart';
import 'package:flow_todo/features/coding/services/coding_storage_service.dart';
import 'package:flow_todo/features/profile/models/user_profile.dart';
import 'package:flow_todo/features/profile/providers/user_profile_provider.dart';
import 'package:flow_todo/features/projects/models/commit_event.dart';
import 'package:flow_todo/features/projects/models/project.dart';
import 'package:flow_todo/features/projects/providers/focus_provider.dart';
import 'package:flow_todo/features/projects/providers/project_provider.dart';
import 'package:flow_todo/features/projects/screens/projects_workspace_screen.dart';
import 'package:flow_todo/features/settings/screens/settings_screen.dart';
import 'package:flow_todo/features/tasks/models/completion_event.dart';
import 'package:flow_todo/features/tasks/models/task.dart';
import 'package:flow_todo/features/tasks/providers/task_provider.dart';

// ── seeded notifiers: no database, no network ──────────────────────────────

class _Tasks extends TaskNotifier {
  _Tasks(List<Task> seed) {
    state = seed;
  }
}

class _Cats extends CategoryNotifier {
  _Cats(List<Category> seed) {
    state = seed;
  }
}

class _Projects extends ProjectNotifier {
  _Projects(super.ref, List<Project> seed) {
    state = seed;
  }
}

class _Commits extends CommitLogNotifier {
  _Commits(List<CommitEvent> seed) {
    state = seed;
  }
}

class _NoSync extends ProjectSyncNotifier {
  _NoSync(super.ref);
  @override
  Future<void> syncAll({bool force = false}) async {}
}

class _Profile extends UserProfileNotifier {
  _Profile() {
    state = const UserProfile(name: 'Dee Sharma', githubUsername: 'dee-dev');
  }
  @override
  Future<void> load() async {}
}

class _Theme extends ThemeNotifier {
  _Theme(bool dark) {
    state = ThemeConfig.flowDefault.copyWith(isDark: dark);
  }
}

final now = DateTime.now();
DateTime ago(int days, [int hour = 10]) => DateTime(now.year, now.month, now.day - days, hour);

class _Seed {
  final List<Task> tasks = [];
  final List<CompletionEvent> events = [];
  final List<Category> cats = const [
    Category(uuid: 'work', name: 'Work', colorValue: 0xFF0058BE),
    Category(uuid: 'personal', name: 'Personal', colorValue: 0xFF10B981),
    Category(uuid: 'health', name: 'Health', colorValue: 0xFFEF4444),
  ];
  final List<Project> projects = [];
  final List<CommitEvent> commits = [];

  _Seed() {
    for (var i = 0; i < 70; i++) {
      final at = ago(i % 60, 8 + i % 11);
      final cat = ['work', 'personal', 'health'][i % 3];
      tasks.add(Task(
        uuid: 'done$i',
        title: 'Finished task $i',
        isCompleted: true,
        completedAt: at,
        priority: i % 4,
        categoryIds: i % 7 == 0 ? const [] : [cat],
        subtasks: const [],
        dueDate: at.add(Duration(hours: i % 5 == 0 ? -2 : 5)),
        projectId: i % 5 == 0 ? 'p1' : null,
        createdAt: at.subtract(const Duration(days: 2)),
        updatedAt: at,
      ));
      events.add(CompletionEvent(
        uuid: 'done$i@${at.microsecondsSinceEpoch}',
        taskUuid: 'done$i',
        title: 'Finished task $i',
        completedAt: at,
        dueDate: at.add(Duration(hours: i % 5 == 0 ? -2 : 5)),
        priority: i % 4,
        categoryIds: i % 7 == 0 ? const [] : [cat],
      ));
    }
    for (var i = 0; i < 9; i++) {
      tasks.add(Task(
        uuid: 'open$i',
        title: i == 0 ? 'Submit the quarterly report to finance' : 'Open task $i',
        priority: i % 4,
        categoryIds: const ['work'],
        subtasks: const [],
        dueDate: i < 4 ? now.subtract(Duration(hours: 5 + i * 20)) : now.add(Duration(hours: 6 + i * 9)),
        projectId: i % 2 == 0 ? 'p1' : null,
        createdAt: ago(5),
        updatedAt: ago(1),
      ));
    }
    const names = ['flow', 'portfolio-site', 'algo-notes', 'weather-app', 'dotfiles'];
    const langs = ['Dart', 'TypeScript', 'Python', 'Kotlin', 'Shell'];
    for (var i = 0; i < names.length; i++) {
      projects.add(Project(
        uuid: 'p${i + 1}',
        name: names[i],
        description: i == 0 ? 'Focus-oriented todo app with GitHub commit tracking' : 'Side project number ${i + 1}',
        colorValue: languageColor(langs[i]),
        githubRepo: 'dee-dev/${names[i]}',
        htmlUrl: 'https://github.com/dee-dev/${names[i]}',
        language: langs[i],
        stars: i * 3,
        openIssues: i,
        status: i == 3 ? ProjectStatus.paused : ProjectStatus.active,
        deadline: i == 1 ? now.add(const Duration(days: 12)) : null,
        lastSeenAt: ago(4),
        createdAt: ago(100),
        updatedAt: ago(i),
      ));
      final n = [60, 25, 8, 3, 0][i];
      for (var c = 0; c < n; c++) {
        // Project 4 is stale (old commits), others are recent.
        final day = i == 3 ? 50 + c * 4 : (c * 85 ~/ (n == 0 ? 1 : n)) + (c % 3 == 0 ? 0 : 1);
        commits.add(CommitEvent(
          uuid: 'p${i + 1}@sha$c',
          projectId: 'p${i + 1}',
          sha: 'a1b2c3d${i}e$c'.padRight(40, '0'),
          message: ['Fix login flow', 'Add dark mode toggle', 'Refactor sync service', 'Update README'][c % 4],
          committedAt: ago(day, 9 + c % 9),
        ));
      }
    }
  }
}

CodingProfileData _coding() {
  final lc = <String, int>{};
  final gh = <String, int>{};
  for (var i = 0; i < 160; i += (i % 5 == 0 ? 2 : 1)) {
    lc[dayKey(ago(i))] = 1 + i % 4;
    if (i % 3 != 0) gh[dayKey(ago(i))] = 1 + i % 6;
  }
  final synced = DateTime.now().subtract(const Duration(minutes: 20));
  return CodingProfileData(
    leetCode: PlatformStats(
      platformId: 'leetcode', platformName: 'LeetCode', handle: 'dee-dev',
      totalSolved: 214, easySolved: 120, mediumSolved: 78, hardSolved: 16,
      rating: 1712, badgeOrRank: 'Knight · Rating 1712', lastActiveDate: ago(0),
      lastSyncedAt: synced, activityCalendar: lc,
      recentProblems: const ['Two Sum', 'LRU Cache', 'Merge Intervals'],
    ),
    codeChef: PlatformStats(
      platformId: 'codechef', platformName: 'CodeChef', handle: 'deedev',
      totalSolved: 61, rating: 1534, badgeOrRank: '2★ · Rating 1534', lastSyncedAt: synced,
      recentProblems: const ['Starters 150 (Rank #812)'],
    ),
    hackerRank: const PlatformStats(platformId: 'hackerrank', platformName: 'HackerRank'),
    github: GithubActivity(handle: 'dee-dev', calendar: gh, lastSyncedAt: synced),
    practiceLog: [
      PracticeEntry(platformId: 'leetcode', title: 'Word Break', difficulty: 'medium', at: ago(1)),
      PracticeEntry(platformId: 'codechef', title: 'Chef and Strings', difficulty: 'easy', at: ago(3)),
    ],
    history: {
      dayKey(ago(40)): {'leetcode': 180, 'codechef': 50},
      dayKey(ago(20)): {'leetcode': 198, 'codechef': 55},
      dayKey(ago(0)): {'leetcode': 214, 'codechef': 61},
    },
  );
}

Future<void> _loadFonts() async {
  final inter = FontLoader('Inter');
  for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    inter.addFont(File('assets/fonts/Inter-$f.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
  }
  await inter.load();
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    // Material buttons fall back to Roboto when no family is set.
    final roboto = FontLoader('Roboto');
    for (final f in ['regular', 'medium', 'bold']) {
      final file = File('$root/bin/cache/artifacts/material_fonts/roboto-$f.ttf');
      if (file.existsSync()) roboto.addFont(file.readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await roboto.load();
    final icons = File('$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf');
    if (icons.existsSync()) {
      final l = FontLoader('MaterialIcons')
        ..addFont(icons.readAsBytes().then((b) => ByteData.sublistView(b)));
      await l.load();
    }
  }
}

Future<void> _shot(WidgetTester tester, GlobalKey key, String name) async {
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/screenshots/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data!.buffer.asUint8List());
  });
}

void main() {
  late _Seed seed;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (call) async => Directory.systemTemp.path);
    messenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'), (call) async => null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'), (call) async => 1);
    PackageInfo.setMockInitialValues(
      appName: 'Flow', packageName: 'flow.todo', version: '1.0.1', buildNumber: '2', buildSignature: '',
    );
    await _loadFonts();
    seed = _Seed();
    await CodingStorageService.saveData(_coding());
  });

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget screen, {
    required Size size,
    required bool dark,
    required String shot,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        taskListProvider.overrideWith((ref) => _Tasks(seed.tasks)),
        categoryListProvider.overrideWith((ref) => _Cats(seed.cats)),
        projectListProvider.overrideWith((ref) => _Projects(ref, seed.projects)),
        commitLogProvider.overrideWith((ref) => _Commits(seed.commits)),
        projectSyncProvider.overrideWith((ref) => _NoSync(ref)),
        completionLogProvider.overrideWith((ref) async => seed.events),
        focusSessionsProvider.overrideWith((ref) async => []),
        userProfileProvider.overrideWith((ref) => _Profile()),
        themeProvider.overrideWith((ref) => _Theme(dark)),
      ],
      child: RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.build(isDark: dark),
          home: Container(
            color: dark ? FlowColors.darkCanvas : FlowColors.lightCanvas,
            child: screen,
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull, reason: '$shot threw (overflow or build error)');
    await _shot(tester, key, shot);
  }

  const desktop = Size(1440, 900);
  const mobile = Size(400, 860);

  testWidgets('Analytics desktop dark', (t) async {
    await pumpScreen(t, const AnalyticsScreen(), size: desktop, dark: true, shot: 'analytics_desktop_dark');
  });
  testWidgets('Analytics mobile light', (t) async {
    await pumpScreen(t, const AnalyticsScreen(showBack: true), size: mobile, dark: false, shot: 'analytics_mobile_light');
  });
  testWidgets('Projects desktop dark (master-detail)', (t) async {
    await pumpScreen(t, const ProjectsWorkspaceScreen(), size: desktop, dark: true, shot: 'projects_desktop_dark');
  });
  testWidgets('Projects mobile light', (t) async {
    await pumpScreen(t, const ProjectsWorkspaceScreen(), size: mobile, dark: false, shot: 'projects_mobile_light');
  });
  testWidgets('Coding desktop dark', (t) async {
    await pumpScreen(t, const CodingWorkspaceScreen(), size: desktop, dark: true, shot: 'coding_desktop_dark');
  });
  testWidgets('Coding mobile light', (t) async {
    await pumpScreen(t, const CodingWorkspaceScreen(), size: mobile, dark: false, shot: 'coding_mobile_light');
  });
  testWidgets('Settings desktop dark', (t) async {
    await pumpScreen(t, const SettingsScreen(), size: desktop, dark: true, shot: 'settings_desktop_dark');
  });
  testWidgets('Settings mobile light', (t) async {
    await pumpScreen(t, const SettingsScreen(), size: mobile, dark: false, shot: 'settings_mobile_light');
  });
}
