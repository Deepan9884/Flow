import 'dart:io';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:toastification/toastification.dart';
import 'main_shell.dart';
import 'core/theme/theme_provider.dart';
import 'core/theme/app_theme.dart';
import 'widgets/flow_glass.dart';
import 'features/cloud/auth_screen.dart';
import 'features/cloud/cloud_bootstrap.dart';

class FlowApp extends ConsumerWidget {
  const FlowApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    final isDark = theme.isDark;
    final wallpaper = theme.appWallpaperPath;
    final onWallpaper = wallpaper != null && wallpaper.isNotEmpty && File(wallpaper).existsSync();

    return ToastificationWrapper(
      child: MaterialApp(
        title: 'Flow',
        theme: AppTheme.build(isDark: false, onWallpaper: onWallpaper),
        darkTheme: AppTheme.build(isDark: true, onWallpaper: onWallpaper),
        themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
        themeAnimationDuration: FlowMotion.base,
        builder: (context, child) =>
            CloudBootstrap(child: FlowBackdrop(child: child ?? const SizedBox.shrink())),
        debugShowCheckedModeBanner: false,
        home: const AuthGate(child: MainShell()),
      ),
    );
  }
}
