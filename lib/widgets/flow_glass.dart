import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/theme_provider.dart';
import 'wallpaper_contrast.dart';

/// "Liquid glass" surface: backdrop blur + saturation boost, a translucent
/// gradient body, a bright specular rim (lit from the top-left) and a soft
/// drop shadow. Presses spring in slightly, like the iOS controls.
///
/// [blur] = 0 skips the BackdropFilter entirely — use that for repeated list
/// rows, where there is nothing moving underneath to blur and the filter
/// would only cost frames.
class FlowGlass extends StatefulWidget {
  final Widget child;
  final double radius;
  final double blur;
  final Color? tint;
  final double tintAlpha;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double? width;
  final double? height;
  final bool shadow;

  const FlowGlass({
    super.key,
    required this.child,
    this.radius = 24,
    this.blur = 24,
    this.tint,
    this.tintAlpha = 0.8,
    this.padding = EdgeInsets.zero,
    this.onTap,
    this.onLongPress,
    this.width,
    this.height,
    this.shadow = true,
  });

  /// Perfectly round glass button.
  const FlowGlass.circle({
    super.key,
    required this.child,
    double size = 46,
    this.blur = 24,
    this.tint,
    this.tintAlpha = 0.8,
    this.onTap,
    this.onLongPress,
    this.shadow = true,
  })  : radius = 999,
        width = size,
        height = size,
        padding = EdgeInsets.zero;

  @override
  State<FlowGlass> createState() => _FlowGlassState();
}

class _FlowGlassState extends State<FlowGlass> {
  bool _down = false;

  static const _saturate = ColorFilter.matrix(<double>[
    1.45, -0.36, -0.04, 0, 0, //
    -0.11, 1.20, -0.04, 0, 0,
    -0.11, -0.36, 1.52, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final dark = context.isDarkMode;
    final r = BorderRadius.circular(widget.radius);
    final tint = widget.tint;

    final Color top;
    final Color bottom;
    if (tint != null) {
      final a = dark ? widget.tintAlpha * 0.72 : widget.tintAlpha;
      top = tint.withValues(alpha: a);
      bottom = tint.withValues(alpha: a * 0.55);
    } else if (context.onWallpaper) {
      // Over a photo, glass turns nearly solid so its text stays readable.
      final base = dark ? FlowColors.darkSurface : Colors.white;
      top = base.withValues(alpha: dark ? 0.88 : 0.94);
      bottom = base.withValues(alpha: dark ? 0.80 : 0.88);
    } else if (dark) {
      top = Colors.white.withValues(alpha: 0.17);
      bottom = Colors.white.withValues(alpha: 0.05);
    } else {
      top = Colors.white.withValues(alpha: 0.94);
      bottom = Colors.white.withValues(alpha: 0.85);
    }

    Widget body = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [top, bottom],
        ),
      ),
      child: Padding(padding: widget.padding, child: widget.child),
    );

    if (widget.blur > 0) {
      body = BackdropFilter(
        filter: ImageFilter.compose(
          outer: _saturate,
          inner: ImageFilter.blur(
              sigmaX: widget.blur, sigmaY: widget.blur, tileMode: TileMode.clamp),
        ),
        child: body,
      );
    }

    Widget glass = CustomPaint(
      foregroundPainter: _RimPainter(radius: widget.radius, dark: dark, tinted: tint != null),
      child: ClipRRect(borderRadius: r, child: body),
    );

    if (widget.shadow) {
      glass = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: r,
          boxShadow: [
            BoxShadow(
              color: (tint ?? Colors.black).withValues(alpha: dark ? (tint != null ? 0.18 : 0.35) : (tint != null ? 0.30 : 0.10)),
              blurRadius: 28,
              spreadRadius: -4,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: glass,
      );
    }

    if (widget.width != null || widget.height != null) {
      glass = SizedBox(width: widget.width, height: widget.height, child: glass);
    }

    if (widget.onTap == null && widget.onLongPress == null) return glass;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress != null
            ? () {
                setState(() => _down = false);
                widget.onLongPress!();
              }
            : null,
        child: AnimatedScale(
          scale: _down ? 0.98 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: glass,
        ),
      ),
    );
  }
}

/// Specular edge: bright where light hits (top-left / bottom-right), nearly
/// clear in between, plus a hairline inner highlight along the top.
class _RimPainter extends CustomPainter {
  final double radius;
  final bool dark;
  final bool tinted;
  const _RimPainter({required this.radius, required this.dark, required this.tinted});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect.deflate(0.6), Radius.circular(radius));

    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: dark ? 0.60 : 0.95),
          Colors.white.withValues(alpha: dark ? 0.04 : 0.10),
          Colors.white.withValues(alpha: dark ? 0.04 : 0.10),
          Colors.white.withValues(alpha: dark ? 0.38 : 0.70),
        ],
        stops: const [0, 0.38, 0.62, 1],
      ).createShader(rect);
    canvas.drawRRect(rr, rim);

    // Faint dark keyline on light mode so white glass doesn't dissolve.
    if (!dark && !tinted) {
      canvas.drawRRect(
        rr.inflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6
          ..color = const Color(0x14101828),
      );
    }

    // Inner top highlight (the "wet" glint).
    final glint = RRect.fromRectAndRadius(
      Rect.fromLTWH(radius * 0.55, 1.6, size.width - radius * 1.1, 1.4),
      const Radius.circular(2),
    );
    if (size.width > radius * 1.2) {
      canvas.drawRRect(
        glint,
        Paint()
          ..shader = LinearGradient(colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: dark ? 0.35 : 0.9),
            Colors.white.withValues(alpha: 0),
          ]).createShader(glint.outerRect),
      );
    }
  }

  @override
  bool shouldRepaint(_RimPainter old) =>
      old.radius != radius || old.dark != dark || old.tinted != tinted;
}

/// Ambient colour field that sits behind the whole app. Glass needs
/// something vivid to refract. It is static on purpose: no ambient motion.
/// App-wide background, drawn once behind every screen: the user's wallpaper
/// when one is set (shown as-is, no wash), otherwise soft colour blobs.
/// Screens keep their scaffolds transparent so this shows everywhere.
class FlowBackdrop extends ConsumerWidget {
  final Widget child;
  const FlowBackdrop({super.key, required this.child});

  Widget _blob(Alignment a, Color color, double size) => Align(
        alignment: a,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallpaper = ref.watch(themeProvider.select((t) => t.appWallpaperPath));
    final hasWallpaper = wallpaper != null && wallpaper.isNotEmpty && File(wallpaper).existsSync();
    // Until the brightness is measured, assume a dark photo (the common case).
    final darkWallpaper =
        hasWallpaper ? (ref.watch(wallpaperIsDarkProvider(wallpaper)).valueOrNull ?? true) : context.isDarkMode;
    final dark = context.isDarkMode;
    final base = dark ? FlowColors.darkCanvas : FlowColors.lightCanvas;
    final blue = dark ? const Color(0x732A4FB8) : const Color(0x144F9BFF);
    final violet = dark ? const Color(0x595B33B8) : const Color(0x109B7BFF);
    final cyan = dark ? const Color(0x3D1F6F85) : const Color(0x0C22D3EE);
    final pink = dark ? const Color(0x33A33A72) : const Color(0x0AF472B6);

    return ColoredBox(
      color: base,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: LayoutBuilder(builder: (_, c) {
              final s = c.biggest.shortestSide.clamp(360.0, 900.0);
              return Stack(
                fit: StackFit.expand,
                children: [
                  _blob(const Alignment(-0.85, -0.85), blue, s * 1.25),
                  _blob(const Alignment(0.85, -0.2), violet, s * 1.1),
                  _blob(const Alignment(-0.5, 0.6), cyan, s * 1.0),
                  _blob(const Alignment(0.75, 0.9), pink, s * 0.9),
                ],
              );
            }),
          ),
          if (hasWallpaper)
            RepaintBoundary(
              child: Image.file(
                File(wallpaper),
                key: ValueKey(wallpaper),
                fit: BoxFit.cover,
                gaplessPlayback: true, // no blank frame when it changes
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          WallpaperScope(hasWallpaper: hasWallpaper, darkWallpaper: darkWallpaper, child: child),
        ],
      ),
    );
  }
}

/// Cheap glass look for dense surfaces (cards, pills) — gradient body, bright
/// edge and soft shadow, without the cost of a live backdrop blur.
BoxDecoration flowGlassDecoration(BuildContext context, {double radius = 18}) {
  final dark = context.isDarkMode;
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: context.onWallpaper
          ? (dark
              ? [FlowColors.darkSurface.withValues(alpha: 0.88), FlowColors.darkSurface.withValues(alpha: 0.80)]
              : [Colors.white.withValues(alpha: 0.94), Colors.white.withValues(alpha: 0.88)])
          : dark
              ? [Colors.white.withValues(alpha: 0.15), Colors.white.withValues(alpha: 0.05)]
              : [Colors.white.withValues(alpha: 0.80), Colors.white.withValues(alpha: 0.38)],
    ),
    border: Border.all(
      color: Colors.white.withValues(alpha: dark ? 0.20 : 0.90),
      width: 1.1,
    ),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: dark ? 0.30 : 0.08),
        blurRadius: 24,
        spreadRadius: -4,
        offset: const Offset(0, 10),
      ),
    ],
  );
}
