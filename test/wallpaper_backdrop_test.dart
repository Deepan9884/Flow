import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:flow_todo/core/theme/app_theme.dart';
import 'package:flow_todo/core/theme/theme_config.dart';
import 'package:flow_todo/core/theme/theme_provider.dart';
import 'package:flow_todo/features/categories/models/category.dart';
import 'package:flow_todo/features/categories/providers/category_provider.dart';
import 'package:flow_todo/features/profile/models/user_profile.dart';
import 'package:flow_todo/features/profile/providers/user_profile_provider.dart';
import 'package:flow_todo/features/tasks/models/task.dart';
import 'package:flow_todo/features/tasks/providers/task_provider.dart';
import 'package:flow_todo/features/tasks/screens/desktop_home_view.dart';
import 'package:flow_todo/features/tasks/screens/kanban_screen.dart';
import 'package:flow_todo/main_shell.dart';
import 'package:flow_todo/features/settings/screens/settings_screen.dart';
import 'package:flow_todo/features/profile/screens/profile_screen.dart';
import 'package:flow_todo/widgets/flow_glass.dart';
import 'package:flow_todo/widgets/wallpaper_contrast.dart';

/// Set FLOW_SHOTS_DIR to save preview PNGs.
final String? _shots = Platform.environment['FLOW_SHOTS_DIR'];

class _Theme extends StateNotifier<ThemeConfig> implements ThemeNotifier {
  _Theme(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Tasks extends StateNotifier<List<Task>> implements TaskNotifier {
  _Tasks(super.state);
  @override
  Future<void> reloadTasks() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Categories extends StateNotifier<List<Category>> implements CategoryNotifier {
  _Categories(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Profile extends StateNotifier<UserProfile> implements UserProfileNotifier {
  _Profile(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A dark, busy "city at night" picture: the hard case for readable text.
Future<String> _makeNightWallpaper() async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  const size = Size(1280, 800);
  c.drawRect(
    Offset.zero & size,
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(1280, 800),
          [const Color(0xFF1A1033), const Color(0xFF3B1E5E), const Color(0xFF120A1F)], [0, 0.55, 1]),
  );
  final rnd = math.Random(7);
  for (var i = 0; i < 260; i++) {
    final x = rnd.nextDouble() * 1280, y = rnd.nextDouble() * 520;
    c.drawRect(
      Rect.fromLTWH(x, y, 6 + rnd.nextDouble() * 10, 4 + rnd.nextDouble() * 8),
      Paint()
        ..color = Color.lerp(const Color(0xFFFFE9C4), const Color(0xFFB794F6), rnd.nextDouble())!
            .withValues(alpha: 0.85),
    );
  }
  c.drawOval(const Rect.fromLTWH(250, 430, 900, 360), Paint()..color = const Color(0xFF8B1E2D));
  final img = await rec.endRecording().toImage(1280, 800);
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  final f = File('${Directory.systemTemp.path}/flow_test_night_wallpaper.png');
  await f.writeAsBytes(png!.buffer.asUint8List());
  return f.path;
}

late String _wallpaper;

Widget _app(GlobalKey key, {required bool dark, required Widget home}) {
  final now = DateTime(2026, 11, 7);
  return ProviderScope(
    overrides: [
      themeProvider.overrideWith(
          (ref) => _Theme(ThemeConfig.flowDefault.copyWith(isDark: dark, appWallpaperPath: _wallpaper))),
      taskListProvider.overrideWith((ref) => _Tasks([
            Task(uuid: 't1', title: 'Fix auth race condition', priority: 0, categoryIds: const [], subtasks: const [], createdAt: now, updatedAt: now),
            Task(uuid: 't2', title: 'Ship v2', priority: 2, categoryIds: const [], subtasks: const [], createdAt: now, updatedAt: now),
          ])),
      categoryListProvider.overrideWith((ref) => _Categories(const [])),
      userProfileProvider.overrideWith((ref) => _Profile(const UserProfile(name: 'Deepan'))),
    ],
    child: RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(isDark: dark, onWallpaper: true),
        builder: (context, child) => FlowBackdrop(child: child!),
        home: home,
      ),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  // Image decoding and the brightness measurement run outside the fake clock.
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _snap(WidgetTester tester, GlobalKey key, String name) async {
  final dir = _shots;
  if (dir == null) return;
  await tester.runAsync(() async {
    final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage();
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$dir/$name.png').writeAsBytes(data!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      inter.addFont(File('assets/fonts/Inter-$f.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await inter.load();
    final icons = File(Platform.environment['FLOW_ICON_FONT'] ?? '');
    if (icons.existsSync()) {
      final l = FontLoader('MaterialIcons')..addFont(icons.readAsBytes().then((b) => ByteData.sublistView(b)));
      await l.load();
    }
    _wallpaper = await _makeNightWallpaper();
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    testWidgets('wallpaper shows behind screens with no wash ($mode)', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(_app(key, dark: dark, home: const KanbanScreen()));
      await _settle(tester);

      expect(tester.takeException(), isNull);
      // Drawn once, by the app backdrop.
      expect(
        find.byWidgetPredicate((w) => w is Image && w.image is FileImage && (w.image as FileImage).file.path == _wallpaper),
        findsOneWidget,
      );
      // No screen paints an opaque wash over it.
      final washes = tester.widgetList<Container>(find.byType(Container)).where((c) {
        final color = c.color ?? (c.decoration is BoxDecoration ? (c.decoration as BoxDecoration).color : null);
        final size = tester.getSize(find.byWidget(c));
        return color != null && color.a > 0.5 && size.width >= 1000 && size.height >= 700;
      });
      expect(washes, isEmpty);
      await _snap(tester, key, 'wallpaper_kanban_$mode');
    });
  }

  testWidgets('text on a dark wallpaper turns light, even in light mode', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(_app(key, dark: false, home: const KanbanScreen()));
    await _settle(tester);

    final scope = tester.widget<WallpaperScope>(find.byType(WallpaperScope));
    expect(scope.darkWallpaper, isTrue, reason: 'the night picture is measured as dark');
    final title = tester.widget<Text>(find.text('Kanban Board'));
    expect(title.style!.color, Colors.white, reason: 'dark photo => light text');
    expect(title.style!.shadows, isNotEmpty);
  });

  testWidgets('sidebar and task view stay readable on a dark wallpaper (light mode)', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(_app(
      key,
      dark: false,
      home: Scaffold(
        body: Row(children: [
          DesktopNavigationSidebar(
            selectedIndex: 0,
            workspaceMode: ActiveWorkspaceMode.normal,
            isDark: false,
            onTabSelected: (_) {},
            onWorkspaceSelected: (_) {},
          ),
          const Expanded(child: DesktopHomeView()),
        ]),
      ),
    ));
    await _settle(tester);
    expect(tester.takeException(), isNull);
    await _snap(tester, key, 'wallpaper_desktop_home_light');
  });

  for (final entry in {
    'settings': const SettingsScreen(),
    'profile': const ProfileScreen(),
  }.entries) {
    testWidgets('${entry.key} is readable on a dark wallpaper (light mode)', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(_app(key, dark: false, home: entry.value));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      await _snap(tester, key, 'wallpaper_${entry.key}_light');
    });
  }
}
