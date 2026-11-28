import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Flow design tokens — one source of truth for color, spacing, radius and
/// motion so every screen feels like the same product.
class FlowColors {
  FlowColors._();

  static const brand = Color(0xFF0058BE);
  static const brandSoft = Color(0xFF3B82F6);
  static const violet = Color(0xFF7C3AED);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFEF4444);

  // Light surfaces
  static const lightCanvas = Color(0xFFF6F7FB);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceAlt = Color(0xFFF0F2F8);
  static const lightOutline = Color(0xFFE5E8F0);
  static const lightText = Color(0xFF12141C);
  static const lightTextMuted = Color(0xFF677084);

  // Dark surfaces
  static const darkCanvas = Color(0xFF0E1016);
  static const darkSurface = Color(0xFF171A23);
  static const darkSurfaceAlt = Color(0xFF1F2330);
  static const darkOutline = Color(0xFF2A2F3E);
  static const darkText = Color(0xFFF2F4FA);
  static const darkTextMuted = Color(0xFF9AA2B5);

  static const brandGradient = LinearGradient(
    colors: [brand, Color(0xFF003F8A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class FlowSpace {
  FlowSpace._();
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 28;
}

class FlowRadius {
  FlowRadius._();
  static const double sm = 6;
  static const double md = 10;
  static const double lg = 14;
  static const double xl = 18;
}

class FlowMotion {
  FlowMotion._();
  static const fast = Duration(milliseconds: 120);
  static const base = Duration(milliseconds: 200);
  static const slow = Duration(milliseconds: 320);
  static const curve = Curves.easeOutCubic;
  /// Tab / page crossfade.
  static const fade = Duration(milliseconds: 180);
}

/// Convenience lookups so widgets don't each re-derive "am I dark?" colors.
extension FlowThemeX on BuildContext {
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
  Color get flowSurface => isDarkMode ? FlowColors.darkSurface : FlowColors.lightSurface;
  Color get flowSurfaceAlt => isDarkMode ? FlowColors.darkSurfaceAlt : FlowColors.lightSurfaceAlt;
  Color get flowOutline => isDarkMode ? FlowColors.darkOutline : FlowColors.lightOutline;
  Color get flowText => isDarkMode ? FlowColors.darkText : FlowColors.lightText;
  Color get flowMuted => isDarkMode ? FlowColors.darkTextMuted : FlowColors.lightTextMuted;

  /// Soft, layered elevation that reads well on both themes.
  List<BoxShadow> get flowShadow => isDarkMode
      ? const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 6))]
      : const [
          BoxShadow(color: Color(0x0F101828), blurRadius: 3, offset: Offset(0, 1)),
          BoxShadow(color: Color(0x0F101828), blurRadius: 20, offset: Offset(0, 8)),
        ];
}

class AppTheme {
  AppTheme._();

  /// [onWallpaper]: a photo is behind every screen, so text and outlined
  /// buttons get a near-solid fill to stay readable wherever they sit.
  static ThemeData build({required bool isDark, bool onWallpaper = false}) {
    final canvas = isDark ? FlowColors.darkCanvas : FlowColors.lightCanvas;
    final surface = isDark ? FlowColors.darkSurface : FlowColors.lightSurface;
    final surfaceAlt = isDark ? FlowColors.darkSurfaceAlt : FlowColors.lightSurfaceAlt;
    final outline = isDark ? FlowColors.darkOutline : FlowColors.lightOutline;
    final text = isDark ? FlowColors.darkText : FlowColors.lightText;
    final muted = isDark ? FlowColors.darkTextMuted : FlowColors.lightTextMuted;
    final brightness = isDark ? Brightness.dark : Brightness.light;

    final scheme = ColorScheme.fromSeed(
      seedColor: FlowColors.brand,
      brightness: brightness,
    ).copyWith(
      primary: isDark ? FlowColors.brandSoft : FlowColors.brand,
      onPrimary: Colors.white,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: muted,
      surfaceContainerLowest: canvas,
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surfaceAlt,
      surfaceContainerHighest: surfaceAlt,
      outline: muted,
      outlineVariant: outline,
      error: FlowColors.danger,
    );

    const fontFallback = ['Segoe UI', 'SF Pro Text', 'Helvetica Neue', 'Arial', 'sans-serif'];
    final baseText = ThemeData(brightness: brightness, fontFamily: 'Inter').textTheme;
    final textTheme = baseText
        .apply(
          fontFamily: 'Inter',
          bodyColor: text,
          displayColor: text,
        )
        .copyWith(
          displayLarge: baseText.displayLarge?.copyWith(
              fontFamily: 'Inter',
              fontFamilyFallback: fontFallback,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.6,
              color: text),
          headlineMedium: baseText.headlineMedium?.copyWith(
              fontFamily: 'Inter',
              fontFamilyFallback: fontFallback,
              fontSize: 22,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
              color: text),
          headlineSmall: baseText.headlineSmall?.copyWith(
              fontFamily: 'Inter',
              fontFamilyFallback: fontFallback,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
              color: text),
          titleLarge: baseText.titleLarge?.copyWith(
              fontFamily: 'Inter',
              fontFamilyFallback: fontFallback,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
              color: text),
          titleMedium: baseText.titleMedium?.copyWith(
              fontFamily: 'Inter',
              fontFamilyFallback: fontFallback,
              fontSize: 14,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.1,
              color: text),
          titleSmall: baseText.titleSmall?.copyWith(
              fontFamily: 'Inter',
              fontFamilyFallback: fontFallback,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.0,
              color: text),
          bodyLarge: baseText.bodyLarge?.copyWith(
              fontFamily: 'Inter',
              fontFamilyFallback: fontFallback,
              fontSize: 14,
              fontWeight: FontWeight.w400,
              letterSpacing: 0.0,
              height: 1.45,
              color: text),
          bodyMedium: baseText.bodyMedium?.copyWith(
              fontFamily: 'Inter',
              fontFamilyFallback: fontFallback,
              fontSize: 13,
              fontWeight: FontWeight.w400,
              letterSpacing: 0.0,
              height: 1.4,
              color: text),
          bodySmall: baseText.bodySmall?.copyWith(
              fontFamily: 'Inter',
              fontFamilyFallback: fontFallback,
              fontSize: 12,
              fontWeight: FontWeight.w400,
              letterSpacing: 0.0,
              height: 1.35,
              color: muted),
          labelLarge: baseText.labelLarge?.copyWith(
              fontFamily: 'Inter',
              fontFamilyFallback: fontFallback,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.0,
              color: text),
          labelMedium: baseText.labelMedium?.copyWith(
              fontFamily: 'Inter',
              fontFamilyFallback: fontFallback,
              fontSize: 12,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.0,
              color: muted),
          labelSmall: baseText.labelSmall?.copyWith(
              fontFamily: 'Inter',
              fontFamilyFallback: fontFallback,
              fontSize: 11,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.0,
              color: muted),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: 'Inter',
      textTheme: textTheme,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: canvas,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: text,
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FlowRadius.md),
          side: BorderSide(color: outline),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: scheme.primary,
        side: BorderSide(color: outline),
        labelStyle: textTheme.labelLarge?.copyWith(fontSize: 13),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FlowRadius.sm)),
        showCheckmark: false,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: Colors.white,
        elevation: 4,
        highlightElevation: 8,
        extendedTextStyle: textTheme.labelLarge
            ?.copyWith(fontWeight: FontWeight.w700, fontSize: 14, letterSpacing: 0.2),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FlowRadius.lg)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 46),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(FlowRadius.sm + 2)),
          textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: onWallpaper ? surface.withValues(alpha: 0.92) : null,
          minimumSize: const Size(64, 46),
          side: BorderSide(color: outline),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(FlowRadius.sm + 2)),
          textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          backgroundColor: onWallpaper ? surface.withValues(alpha: 0.92) : null,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(FlowRadius.sm)),
          textStyle: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: 0.25),
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: TextStyle(color: muted.withValues(alpha: 0.7)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? Colors.white : muted),
        trackColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? scheme.primary : surfaceAlt),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? Colors.transparent : outline),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FlowRadius.lg + 4)),
        titleTextStyle: textTheme.titleLarge,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(FlowRadius.xl)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? FlowColors.darkSurfaceAlt : const Color(0xFF1B1E2A),
        contentTextStyle: const TextStyle(
            color: Colors.white, fontWeight: FontWeight.w500, fontSize: 13.5),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FlowRadius.md)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FlowRadius.md),
          side: BorderSide(color: outline),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? FlowColors.darkSurfaceAlt : const Color(0xFF1B1E2A),
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(color: Colors.white, fontSize: 12),
        waitDuration: const Duration(milliseconds: 500),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStateProperty.all(6),
        radius: const Radius.circular(8),
        thumbColor: WidgetStateProperty.all(muted.withValues(alpha: 0.35)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 64,
        indicatorColor: isDark
            ? Colors.white.withValues(alpha: 0.16)
            : scheme.primary.withValues(alpha: 0.14),
        indicatorShape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FlowRadius.md)),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontSize: 11,
              fontWeight:
                  s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
              color: s.contains(WidgetState.selected) ? scheme.primary : muted,
            )),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              size: 24,
              color: s.contains(WidgetState.selected) ? scheme.primary : muted,
            )),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      }),
    );
  }
}
