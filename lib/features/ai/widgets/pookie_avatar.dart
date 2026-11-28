import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A custom-designed, adorably cute "Pookie" avatar widget for Flow AI.
/// Features kawaii sparkling eyes, blush cheeks, a sweet smile, and glowing sparkles!
class PookieAvatar extends StatefulWidget {
  final double size;
  final bool isAnimated;
  final bool showBadge;

  const PookieAvatar({
    super.key,
    this.size = 44,
    this.isAnimated = true,
    this.showBadge = false,
  });

  @override
  State<PookieAvatar> createState() => _PookieAvatarState();
}

class _PookieAvatarState extends State<PookieAvatar>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    if (widget.isAnimated && !Platform.environment.containsKey('FLUTTER_TEST')) {
      _animController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animController,
      builder: (context, child) {
        final floatOffset = widget.isAnimated
            ? math.sin(_animController.value * 2 * math.pi) * 1.5
            : 0.0;

        return Transform.translate(
          offset: Offset(0, floatOffset),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Outer Soft Glowing Halo
              Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF8B5CF6).withOpacity(widget.isAnimated ? 0.35 + (_animController.value * 0.15) : 0.3),
                      blurRadius: widget.size * 0.35,
                      spreadRadius: widget.size * 0.05,
                    ),
                    BoxShadow(
                      color: const Color(0xFFEC4899).withOpacity(0.2),
                      blurRadius: widget.size * 0.25,
                      offset: const Offset(2, 2),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: CustomPaint(
                    size: Size(widget.size, widget.size),
                    painter: _PookieFacePainter(
                      blinkProgress: widget.isAnimated ? _animController.value : 0.5,
                    ),
                  ),
                ),
              ),

              // Online / Assistant Badge
              if (widget.showBadge)
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: widget.size * 0.28,
                    height: widget.size * 0.28,
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white,
                        width: widget.size * 0.04,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF10B981).withValues(alpha: 0.5),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PookieFacePainter extends CustomPainter {
  final double blinkProgress;

  _PookieFacePainter({required this.blinkProgress});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Beautiful Gradient Body: Kawaii violet-cotton-candy glow
    final bodyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFE9D5FF), // soft lilac
          Color(0xFFC084FC), // vibrant orchid
          Color(0xFF818CF8), // periwinkle
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    canvas.drawCircle(Offset(w / 2, h / 2), w / 2, bodyPaint);

    // Inner subtle light reflection on top
    final highlightPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.3, -0.4),
        radius: 0.6,
        colors: [
          Colors.white.withOpacity(0.45),
          Colors.white.withOpacity(0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawCircle(Offset(w / 2, h / 2), w / 2, highlightPaint);

    // 2. Rosy Blush Cheeks: soft kawaii pink glow
    final blushPaint = Paint()
      ..color = const Color(0xFFFF5277).withOpacity(0.45)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.08);

    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.23, h * 0.58), width: w * 0.22, height: h * 0.13),
      blushPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.77, h * 0.58), width: w * 0.22, height: h * 0.13),
      blushPaint,
    );

    // 3. Cute Kawaii Eyes (Big, sparkling pupils or happy blink)
    final eyeY = h * 0.44;
    final leftEyeX = w * 0.33;
    final rightEyeX = w * 0.67;
    final eyeRadius = w * 0.105;

    final isBlinking = blinkProgress > 0.88;

    if (isBlinking) {
      // Happy Kawaii Blinking Eyes (^ ^)
      final blinkPaint = Paint()
        ..color = const Color(0xFF1E1035)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.045
        ..strokeCap = StrokeCap.round;

      final leftEyePath = Path()
        ..moveTo(leftEyeX - eyeRadius * 0.85, eyeY)
        ..quadraticBezierTo(leftEyeX, eyeY - eyeRadius * 0.65, leftEyeX + eyeRadius * 0.85, eyeY);
      final rightEyePath = Path()
        ..moveTo(rightEyeX - eyeRadius * 0.85, eyeY)
        ..quadraticBezierTo(rightEyeX, eyeY - eyeRadius * 0.65, rightEyeX + eyeRadius * 0.85, eyeY);

      canvas.drawPath(leftEyePath, blinkPaint);
      canvas.drawPath(rightEyePath, blinkPaint);
    } else {
      final pupilPaint = Paint()..color = const Color(0xFF1E1035);

      // Left Pupil
      canvas.drawCircle(Offset(leftEyeX, eyeY), eyeRadius, pupilPaint);
      // Right Pupil
      canvas.drawCircle(Offset(rightEyeX, eyeY), eyeRadius, pupilPaint);

      // Sparkle Highlights in Eyes
      final sparklePaint = Paint()..color = Colors.white;

      // Big highlight upper-right in both eyes
      final bigSparkleR = eyeRadius * 0.46;
      canvas.drawCircle(Offset(leftEyeX + eyeRadius * 0.28, eyeY - eyeRadius * 0.28), bigSparkleR, sparklePaint);
      canvas.drawCircle(Offset(rightEyeX + eyeRadius * 0.28, eyeY - eyeRadius * 0.28), bigSparkleR, sparklePaint);

      // Small highlight lower-left in both eyes
      final smallSparkleR = eyeRadius * 0.22;
      canvas.drawCircle(Offset(leftEyeX - eyeRadius * 0.32, eyeY + eyeRadius * 0.32), smallSparkleR, sparklePaint);
      canvas.drawCircle(Offset(rightEyeX - eyeRadius * 0.32, eyeY + eyeRadius * 0.32), smallSparkleR, sparklePaint);
    }

    // 4. Sweet Pookie Smile (Happy curved arc :3)
    final mouthPaint = Paint()
      ..color = const Color(0xFF26123F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.045
      ..strokeCap = StrokeCap.round;

    final mouthPath = Path();
    mouthPath.moveTo(w * 0.41, h * 0.60);
    mouthPath.quadraticBezierTo(
      w * 0.50,
      h * 0.68,
      w * 0.59,
      h * 0.60,
    );
    canvas.drawPath(mouthPath, mouthPaint);
  }

  @override
  bool shouldRepaint(covariant _PookieFacePainter oldDelegate) {
    return oldDelegate.blinkProgress != blinkProgress;
  }
}
