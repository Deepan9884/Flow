import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Whether a wallpaper image is mostly dark (true) or light (false).
/// Decoded at a tiny size once per file, so it costs a few milliseconds.
final wallpaperIsDarkProvider = FutureProvider.family<bool, String>((ref, path) async {
  try {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 48);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    frame.image.dispose();
    if (data == null) return true;
    var sum = 0.0;
    var n = 0;
    for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
      final r = data.getUint8(i) / 255, g = data.getUint8(i + 1) / 255, b = data.getUint8(i + 2) / 255;
      sum += 0.2126 * r + 0.7152 * g + 0.0722 * b;
      n++;
    }
    // Lean towards "dark": white text with a shadow stays readable on mid tones.
    return n == 0 || sum / n < 0.6;
  } catch (_) {
    return true;
  }
});

/// Published by the app backdrop so any widget can tell whether it is drawn
/// on top of a wallpaper photo, and how bright that photo is.
class WallpaperScope extends InheritedWidget {
  final bool hasWallpaper;
  final bool darkWallpaper;

  const WallpaperScope({
    super.key,
    required this.hasWallpaper,
    required this.darkWallpaper,
    required super.child,
  });

  @override
  bool updateShouldNotify(WallpaperScope old) =>
      old.hasWallpaper != hasWallpaper || old.darkWallpaper != darkWallpaper;
}

/// Colours for text and controls painted directly on the page background.
///
/// Every helper takes the colour the widget used before ([fallback]); that is
/// returned unchanged when there is no wallpaper, so screens without one look
/// exactly as they always did.
extension WallpaperContrastX on BuildContext {
  WallpaperScope? get _scope => dependOnInheritedWidgetOfExactType<WallpaperScope>();

  bool get onWallpaper => _scope?.hasWallpaper ?? false;
  bool get _darkWp => _scope?.darkWallpaper ?? true;

  /// Titles and primary labels.
  Color backdropText(Color fallback) {
    if (!onWallpaper) return fallback;
    return _darkWp ? Colors.white : const Color(0xFF0B0D14);
  }

  /// Subtitles, counts, hints and section labels.
  Color backdropMuted(Color fallback) {
    if (!onWallpaper) return fallback;
    return _darkWp ? const Color(0xE6FFFFFF) : const Color(0xCC0B0D14);
  }

  /// Soft halo that lifts text off a busy photo. Null without a wallpaper.
  List<Shadow>? get backdropShadows {
    if (!onWallpaper) return null;
    return _darkWp
        ? const [Shadow(color: Color(0xB3000000), blurRadius: 10), Shadow(color: Color(0x66000000), blurRadius: 2)]
        : const [Shadow(color: Color(0xCCFFFFFF), blurRadius: 10)];
  }

  /// Translucent surfaces (glass, chips, search boxes, the sidebar) become
  /// nearly solid over a photo, so the text on them keeps its contrast.
  Color solidOnWallpaper(Color c, [double minAlpha = 0.92]) =>
      onWallpaper && c.a < minAlpha ? c.withValues(alpha: minAlpha) : c;

  /// Theme-coloured, nearly solid glass for chips, toolbars and the sidebar
  /// when a photo is behind them (light glass in light mode, dark in dark).
  Color glassOnWallpaper(Color fallback) {
    if (!onWallpaper) return fallback;
    return Theme.of(this).brightness == Brightness.dark ? const Color(0xE6171A23) : const Color(0xF2FFFFFF);
  }
}

/// Puts a screen's free-standing content on a near-solid panel, but only when
/// a wallpaper is behind it. Used by text-heavy screens (Profile, the Settings
/// menu) whose many labels were designed for a plain background.
class WallpaperPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry margin;
  final double radius;
  const WallpaperPanel({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.all(12),
    this.radius = 24,
  });

  @override
  Widget build(BuildContext context) {
    if (!context.onWallpaper) return child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: margin,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.glassOnWallpaper(Colors.transparent),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: dark ? const Color(0x22FFFFFF) : const Color(0x14000000)),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 30, offset: Offset(0, 12))],
      ),
      child: child,
    );
  }
}
