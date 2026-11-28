import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:isar/isar.dart';
import 'theme_config.dart';
import '../db/app_database.dart';
import '../../services/notification_service.dart';

final themeProvider = StateNotifierProvider<ThemeNotifier, ThemeConfig>((ref) {
  return ThemeNotifier();
});

/// Holds the app theme. [ThemeConfig.isDark] is always the *effective*
/// brightness, so every widget that reads `themeProvider.isDark` keeps
/// working. With [ThemeConfig.followSystem] on, it tracks the OS setting
/// in memory (never persisted on OS changes).
class ThemeNotifier extends StateNotifier<ThemeConfig> with WidgetsBindingObserver {
  ThemeNotifier() : super(ThemeConfig.flowDefault) {
    WidgetsBinding.instance.addObserver(this);
    _loadTheme();
  }

  Isar? get _isar => AppDatabase.instanceOrNull;

  bool get _systemIsDark =>
      WidgetsBinding.instance.platformDispatcher.platformBrightness == ui.Brightness.dark;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    if (state.followSystem && state.isDark != _systemIsDark) {
      state = state.copyWith(isDark: _systemIsDark);
    }
  }

  /// Re-reads the saved theme in place (used after cloud sync). Unlike
  /// recreating the provider, this never flashes the default light theme.
  Future<void> reload() => _loadTheme();

  Future<void> _loadTheme() async {
    try {
      final db = _isar;
      if (db == null) return;
      final theme = await db.themeConfigs.where().findFirst();
      if (theme != null) {
        final effective = theme.followSystem ? theme.copyWith(isDark: _systemIsDark) : theme;
        if (state != effective) {
          state = effective;
        }
      }
    } catch (e) {
      debugPrint('Flow ThemeNotifier load failed: $e');
    }
  }

  /// Applies [newTheme] to state and persists it (best effort).
  Future<void> _apply(ThemeConfig newTheme) async {
    state = newTheme;
    try {
      final db = _isar;
      if (db == null) return;
      await db.writeTxn(() async {
        await db.themeConfigs.put(newTheme);
      });
    } catch (e) {
      debugPrint('Flow ThemeNotifier write failed: $e');
    }
  }

  /// Picks light or dark explicitly. This turns follow-system off.
  Future<void> toggleDarkMode(bool isDark) =>
      _apply(state.copyWith(isDark: isDark, followSystem: false));

  /// Follow the OS light/dark setting.
  Future<void> setFollowSystem(bool follow) => _apply(
        follow ? state.copyWith(followSystem: true, isDark: _systemIsDark) : state.copyWith(followSystem: false),
      );

  Future<void> toggleNotifications(bool enabled) async {
    await _apply(state.copyWith(notificationsEnabled: enabled));
    if (!enabled) {
      // Turning notifications off cancels everything already scheduled.
      await NotificationService.cancelAllReminders();
    }
  }

  /// Sets (or clears, when null) the global app wallpaper shown behind lists.
  Future<void> updateAppWallpaper(String? path) =>
      _apply(state.copyWith(appWallpaperPath: path));
}
