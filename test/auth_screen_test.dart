import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:flow_todo/core/theme/app_theme.dart';
import 'package:flow_todo/features/cloud/auth_screen.dart';
import 'package:flow_todo/features/cloud/cloud_controller.dart';

/// Where preview PNGs go. Set FLOW_SHOTS_DIR to capture them; otherwise the
/// tests only check that the page lays out without errors.
final String? _shots = Platform.environment['FLOW_SHOTS_DIR'];

Future<void> _loadFonts() async {
  final inter = FontLoader('Inter');
  for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    inter.addFont(File('assets/fonts/Inter-$f.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
  }
  await inter.load();
  final mono = FontLoader('JetBrainsMono');
  for (final f in ['Regular', 'Medium', 'Bold']) {
    mono.addFont(File('assets/fonts/JetBrainsMono-$f.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
  }
  await mono.load();
  final icons = File(Platform.environment['FLOW_ICON_FONT'] ?? '');
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')..addFont(icons.readAsBytes().then((b) => ByteData.sublistView(b)));
    await l.load();
  }
}

Future<void> _snap(WidgetTester tester, GlobalKey key, String name) async {
  final dir = _shots;
  if (dir == null) return;
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$dir/$name.png').writeAsBytes(data!.buffer.asUint8List());
  });
}

Widget _app(GlobalKey key, {required bool dark, ProviderContainer? container}) {
  return UncontrolledProviderScope(
    container: container ?? ProviderContainer(),
    child: RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(isDark: dark),
        home: const AuthScreen(onSkip: _noop),
      ),
    ),
  );
}

void _noop() {}

/// The terminal cursor blinks forever, so "pump until settled" never ends.
/// Step through a fixed amount of time instead.
Future<void> _advance(WidgetTester tester, [int ms = 600]) async {
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Like testWidgets, but with real (blurred) shadows so previews look right.
/// The framework requires the flag to be restored before the test ends.
void shotTest(String name, Future<void> Function(WidgetTester tester) body) {
  testWidgets(name, (tester) async {
    debugDisableShadows = false;
    try {
      await body(tester);
    } finally {
      debugDisableShadows = true;
    }
  });
}

void main() {
  setUpAll(_loadFonts);


  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    shotTest('desktop layout renders ($mode)', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(_app(key, dark: dark));
      await _advance(tester, 7000); // terminal finishes typing
      expect(tester.takeException(), isNull);
      expect(find.text('Sign in'), findsWidgets);
      expect(find.text('for engineers.'), findsOneWidget);
      expect(find.text('FLOW'), findsOneWidget);
      await _snap(tester, key, 'desktop_$mode');
    });

    shotTest('phone layout renders ($mode)', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(_app(key, dark: dark));
      await _advance(tester, 7000); // terminal finishes typing
      expect(tester.takeException(), isNull);
      await _snap(tester, key, 'phone_$mode');
    });
  }

  shotTest('create-account mode shows confirm field, strength meter and checks the match', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(_app(key, dark: false));
    await _advance(tester, 7000); // terminal finishes typing

    await tester.tap(find.text('Create account').first);
    await _advance(tester);
    expect(find.text('Confirm password'), findsOneWidget);
    expect(find.text('Create your account'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Email'), 'me@example.com');
    await tester.enterText(find.widgetWithText(TextField, 'Password'), 'Str0ng!pass');
    await tester.enterText(find.widgetWithText(TextField, 'Confirm password'), 'different');
    await _advance(tester);
    expect(find.text('strong'), findsOneWidget);
    await _snap(tester, key, 'desktop_signup');

    await tester.tap(find.widgetWithText(InkWell, 'Create account').last);
    await _advance(tester);
    expect(find.text('The two passwords do not match.'), findsOneWidget);
    await _snap(tester, key, 'desktop_signup_error');
  });

  shotTest('invalid email is reported without calling the network', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final key = GlobalKey();
    await tester.pumpWidget(_app(key, dark: false, container: container));
    await _advance(tester, 7000); // terminal finishes typing

    await tester.enterText(find.widgetWithText(TextField, 'Email'), 'nope');
    await tester.enterText(find.widgetWithText(TextField, 'Password'), 'secret1');
    await tester.tap(find.widgetWithText(InkWell, 'Sign in').last);
    await _advance(tester);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(container.read(cloudProvider).busy, isFalse);
    await _snap(tester, key, 'phone_error');
  });
}
