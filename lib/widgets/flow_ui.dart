import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart' hide ShimmerEffect;
import 'package:skeletonizer/skeletonizer.dart';
import '../core/theme/app_theme.dart';
import 'flow_motion_ext.dart';
import 'wallpaper_contrast.dart';

/// Small, reusable building blocks shared by the mobile and desktop layouts.

class FlowSectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  const FlowSectionLabel(
    this.text, {
    super.key,
    this.trailing,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
                color: context.backdropMuted(context.flowMuted),
                shadows: context.backdropShadows,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Rounded elevated surface with an optional tap target and hover lift.
class FlowCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double radius;
  final bool elevated;

  const FlowCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(FlowSpace.lg),
    this.color,
    this.radius = FlowRadius.md,
    this.elevated = true,
  });

  @override
  State<FlowCard> createState() => _FlowCardState();
}

class _FlowCardState extends State<FlowCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(widget.radius);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: FlowMotion.fast,
        curve: FlowMotion.curve,
        decoration: BoxDecoration(
          color: widget.color ?? context.flowSurface,
          borderRadius: r,
          border: Border.all(
            color: _hover && widget.onTap != null
                ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.4)
                : context.flowOutline,
          ),
          boxShadow: widget.elevated && !context.isDarkMode ? context.flowShadow : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: r,
            onTap: widget.onTap,
            child: Padding(padding: widget.padding, child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// Animated circular checkbox used for task completion.
class FlowCheck extends StatelessWidget {
  final bool checked;
  final VoidCallback? onTap;
  final Color color;
  final double size;

  const FlowCheck({
    super.key,
    required this.checked,
    this.onTap,
    this.color = FlowColors.brand,
    this.size = 26,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(6), // larger touch target
        child: AnimatedContainer(
          duration: FlowMotion.base,
          curve: Curves.easeOut,
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: checked ? color : Colors.transparent,
            shape: BoxShape.circle,
            border: Border.all(
              color: checked ? color : context.flowMuted.withValues(alpha: 0.5),
              width: 2,
            ),
          ),
          child: AnimatedScale(
            scale: checked ? 1 : 0,
            duration: FlowMotion.base,
            curve: Curves.easeOut,
            child: Icon(Icons.check_rounded, size: size * 0.64, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// Compact tinted pill (priority, status, tags).
class FlowPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const FlowPill({super.key, required this.label, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDarkMode;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class FlowEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const FlowEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  primary.withValues(alpha: 0.18),
                  primary.withValues(alpha: 0.04),
                ]),
              ),
              child: Icon(icon, size: 40, color: primary),
            )
                .flowPopIn()
                .then()
                .shimmer(delay: 600.ms, duration: 1800.ms, color: primary.withValues(alpha: 0.18)),
            const SizedBox(height: 20),
            Text(title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: context.backdropText(context.flowText), shadows: context.backdropShadows),
                    textAlign: TextAlign.center)
                .flowPopIn(delay: 80.ms),
            const SizedBox(height: 6),
            Text(message,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: context.backdropMuted(context.flowMuted),
                        shadows: context.backdropShadows))
                .flowPopIn(delay: 140.ms),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(actionLabel!),
              ).flowPopIn(delay: 200.ms),
            ],
          ],
        ),
      ),
    );
  }
}

/// Circular progress ring with a centered label, used in headers.
class FlowProgressRing extends StatelessWidget {
  final double value; // 0..1
  final double size;
  final String label;
  final Color? color;
  final Color? backgroundColor;

  const FlowProgressRing({
    super.key,
    required this.value,
    this.size = 64,
    required this.label,
    this.color,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final ringColor = color ?? Colors.white;
    final ringBg = backgroundColor ?? (color != null ? color!.withValues(alpha: 0.15) : Colors.white.withValues(alpha: 0.25));
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value.clamp(0, 1)),
              duration: FlowMotion.slow,
              curve: FlowMotion.curve,
              builder: (_, v, __) => CircularProgressIndicator(
                value: v,
                strokeWidth: 6,
                strokeCap: StrokeCap.round,
                backgroundColor: ringBg,
                valueColor: AlwaysStoppedAnimation(ringColor),
              ),
            ),
          ),
          Text(label,
              style: TextStyle(
                  color: ringColor, fontSize: 14, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

/// Shimmering placeholder for the task list, shared by mobile and desktop.
/// [grid] lays the placeholders out as cards (desktop); otherwise as rows.
class FlowTaskSkeleton extends StatelessWidget {
  final bool grid;
  final int count;
  const FlowTaskSkeleton({super.key, this.grid = false, this.count = 4});

  Widget _card(BuildContext context) => FlowCard(
        child: Row(
          children: [
            const Icon(Icons.circle_outlined, size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Loading your task title here',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text('Today, 9:00 AM',
                      style: TextStyle(fontSize: 12, color: context.flowMuted)),
                ],
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Skeletonizer(
      enabled: true,
      effect: ShimmerEffect(
        baseColor: context.flowOutline.withValues(alpha: 0.5),
        highlightColor: context.flowSurface,
      ),
      child: grid
          ? LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth > 900 ? 3 : (c.maxWidth > 650 ? 2 : 1);
              final pad = c.maxWidth > 900 ? 36.0 : 20.0;
              return GridView.count(
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(pad, 10, pad, 32),
                crossAxisCount: cols,
                crossAxisSpacing: 18,
                mainAxisSpacing: 18,
                childAspectRatio: 3.4,
                children: List.generate(count, (_) => _card(context)),
              );
            })
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
              child: Column(
                children: List.generate(
                  count,
                  (_) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: _card(context),
                  ),
                ),
              ),
            ),
    );
  }
}
