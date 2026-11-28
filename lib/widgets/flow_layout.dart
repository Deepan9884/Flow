import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/theme/app_theme.dart';
import 'flow_toast.dart';
import 'flow_ui.dart';
import 'wallpaper_contrast.dart';

/// Opens [url] in the external browser; shows a snackbar if it fails.
Future<void> openExternal(BuildContext context, String url) async {
  try {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok) flowToast('Could not open $url', type: FlowToastType.error);
  } catch (_) {
    flowToast('Could not open $url', type: FlowToastType.error);
  }
}

/// Transparent page scaffold: title, optional leading/actions, centred
/// max-width content. Lets the global backdrop and wallpaper show through.
class FlowPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;
  final List<Widget> children;
  final double maxWidth;

  const FlowPage({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    required this.children,
    this.maxWidth = 1200,
  });

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final pad = wide ? 32.0 : FlowSpace.lg;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pad, wide ? 28 : 12, pad, FlowSpace.lg),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (leading != null) ...[leading!, const SizedBox(width: FlowSpace.md)],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title,
                                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                      color: context.backdropText(context.flowText),
                                      shadows: context.backdropShadows)),
                              if (subtitle != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(subtitle!,
                                      style: TextStyle(
                                          fontSize: 13.5,
                                          color: context.backdropMuted(context.flowMuted),
                                          shadows: context.backdropShadows)),
                                ),
                            ],
                          ),
                        ),
                        ...actions,
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pad, 0, pad, 120),
                  sliver: SliverList.separated(
                    itemCount: children.length,
                    separatorBuilder: (_, __) => const SizedBox(height: FlowSpace.lg),
                    itemBuilder: (_, i) => children[i],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Marks a grid child as spanning several columns.
class FlowGridSpan extends StatelessWidget {
  final int span;
  final Widget child;
  const FlowGridSpan({super.key, this.span = 2, required this.child});
  @override
  Widget build(BuildContext context) => child;
}

/// Lays children out in 1/2/3 columns by available width.
class FlowResponsiveGrid extends StatelessWidget {
  final List<Widget> children;
  final double spacing;
  final int maxColumns;

  const FlowResponsiveGrid({
    super.key,
    required this.children,
    this.spacing = FlowSpace.lg,
    this.maxColumns = 3,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final cols = (w >= 1000 ? 3 : (w >= 640 ? 2 : 1)).clamp(1, maxColumns);
      final colW = (w - spacing * (cols - 1)) / cols;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final ch in children)
            SizedBox(
              width: ch is FlowGridSpan
                  ? colW * ch.span.clamp(1, cols) + spacing * (ch.span.clamp(1, cols) - 1)
                  : colW,
              child: ch,
            ),
        ],
      );
    });
  }
}

/// Flow-styled single-select segmented control.
class FlowSegmented<T> extends StatelessWidget {
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  const FlowSegmented({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final control = SegmentedButton<T>(
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      segments: [
        for (final e in options.entries) ButtonSegment<T>(value: e.key, label: Text(e.value)),
      ],
      selected: {value},
      onSelectionChanged: (s) => onChanged(s.first),
    );
    if (!context.onWallpaper) return control;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.flowSurface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
      ),
      child: control,
    );
  }
}

/// KPI tile: icon, label, big value, optional delta chip and caption.
class FlowStatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final double? delta; // fractional change vs previous period, e.g. 0.12
  final String? caption;
  final VoidCallback? onTap;

  const FlowStatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.color = FlowColors.brand,
    this.delta,
    this.caption,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final d = delta;
    return FlowCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(FlowRadius.sm),
              ),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600, color: context.flowMuted)),
            ),
          ]),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(value,
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                      color: context.flowText)),
              const SizedBox(width: 8),
              if (d != null && d.isFinite)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: FlowPill(
                    label: '${d >= 0 ? '+' : ''}${(d * 100).round()}%',
                    color: d >= 0 ? FlowColors.success : FlowColors.danger,
                    icon: d >= 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                  ),
                ),
            ],
          ),
          if (caption != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(caption!, style: TextStyle(fontSize: 12, color: context.flowMuted)),
            ),
        ],
      ),
    );
  }
}
