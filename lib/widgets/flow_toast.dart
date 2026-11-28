import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:toastification/toastification.dart';
import '../core/theme/app_theme.dart';

enum FlowToastType { info, success, warning, error }

/// App-wide glass toast. Context-free: `ToastificationWrapper` in `app.dart`
/// provides the overlay, so this can be called from anywhere (even after an
/// `await`, when the caller's context may be gone).
void flowToast(
  String message, {
  FlowToastType type = FlowToastType.info,
  IconData? icon,
  Duration duration = const Duration(seconds: 3),
}) {
  final (Color color, IconData defaultIcon) = switch (type) {
    FlowToastType.success => (FlowColors.success, Icons.check_circle_rounded),
    FlowToastType.warning => (FlowColors.warning, Icons.warning_amber_rounded),
    FlowToastType.error => (FlowColors.danger, Icons.error_rounded),
    FlowToastType.info => (FlowColors.brand, Icons.info_rounded),
  };

  toastification.dismissAll(delayForAnimation: false);
  toastification.showCustom(
    alignment: Alignment.bottomCenter,
    autoCloseDuration: duration,
    animationDuration: FlowMotion.slow,
    builder: (context, holder) => _FlowToastBody(
      message: message,
      color: color,
      icon: icon ?? defaultIcon,
      onClose: () => toastification.dismiss(holder),
    ),
  );
}

class _FlowToastBody extends StatelessWidget {
  final String message;
  final Color color;
  final IconData icon;
  final VoidCallback onClose;

  const _FlowToastBody({
    required this.message,
    required this.color,
    required this.icon,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(FlowRadius.md);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), // clears the floating nav pill
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Material(
                color: context.flowSurface.withValues(alpha: context.isDarkMode ? 0.78 : 0.86),
                child: InkWell(
                  onTap: onClose,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      border: Border.all(color: color.withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(icon, size: 18, color: color),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            message,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                              color: context.flowText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
