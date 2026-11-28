import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../core/theme/app_theme.dart';

/// Shared motion presets so every screen animates with the same feel.
/// Built on flutter_animate, tuned with the [FlowMotion] tokens.
extension FlowMotionX on Widget {
  /// Fade + slight rise for list rows. Only the first [maxStagger] rows are
  /// staggered so long lists never feel slow or janky.
  Animate flowEntrance(int index, {int maxStagger = 6}) {
    final i = index < maxStagger ? index : maxStagger;
    return animate(delay: Duration(milliseconds: 30 * i))
        .fadeIn(duration: FlowMotion.base, curve: FlowMotion.curve)
        .slideY(begin: 0.03, end: 0, duration: FlowMotion.base, curve: FlowMotion.curve);
  }

  /// Soft pop-in for hero elements such as empty-state art.
  Animate flowPopIn({Duration delay = Duration.zero}) {
    return animate(delay: delay)
        .fadeIn(duration: FlowMotion.slow, curve: FlowMotion.curve)
        .scale(
          begin: const Offset(0.9, 0.9),
          end: const Offset(1, 1),
          duration: FlowMotion.slow,
          curve: Curves.easeOutBack,
        );
  }
}
