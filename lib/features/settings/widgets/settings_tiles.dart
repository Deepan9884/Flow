import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/flow_layout.dart';
import '../../../widgets/flow_ui.dart';
import '../../../widgets/wallpaper_contrast.dart';

/// A titled card of rows separated by hairline dividers.
class SettingsGroup extends StatelessWidget {
  final String? title;
  final String? footer;
  final List<Widget> children;
  const SettingsGroup({super.key, this.title, this.footer, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FlowSectionLabel(title!, padding: const EdgeInsets.symmetric(horizontal: 4)),
          ),
        FlowCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, indent: 60, endIndent: 0, color: context.flowOutline),
                children[i],
              ],
            ],
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
            child: Text(footer!,
                style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: context.backdropMuted(context.flowMuted),
                    shadows: context.backdropShadows)),
          ),
      ],
    );
  }
}

class _IconBox extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _IconBox(this.icon, this.color);
  @override
  Widget build(BuildContext context) => Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 18, color: color),
      );
}

/// Base row: tinted icon, title, optional subtitle, optional trailing.
/// The whole row is tappable when [onTap] is set.
class SettingsTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showChevron;

  const SettingsTile({
    super.key,
    required this.icon,
    this.color = FlowColors.brand,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.showChevron = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _IconBox(icon, color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(subtitle!,
                          style: TextStyle(fontSize: 12.5, height: 1.3, color: context.flowMuted)),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 10), trailing!],
            if (showChevron)
              Icon(Icons.chevron_right_rounded, size: 20, color: context.flowMuted),
          ],
        ),
      ),
    );
  }
}

class SettingsSwitchTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const SettingsSwitchTile({
    super.key,
    required this.icon,
    this.color = FlowColors.brand,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SettingsTile(
      icon: icon,
      color: color,
      title: title,
      subtitle: subtitle,
      onTap: () => onChanged(!value), // whole row toggles
      trailing: Switch(value: value, onChanged: onChanged),
    );
  }
}

/// Slider row that keeps a local value while dragging and only reports the
/// final value via [onChangeEnd] (so we write storage once, not per tick).
class SettingsSliderTile extends StatefulWidget {
  final IconData icon;
  final Color color;
  final String title;
  final double value;
  final double min, max;
  final int? divisions;
  final String Function(double) label;
  final ValueChanged<double> onChangeEnd;

  const SettingsSliderTile({
    super.key,
    required this.icon,
    this.color = FlowColors.brand,
    required this.title,
    required this.value,
    this.min = 0,
    this.max = 1,
    this.divisions,
    required this.label,
    required this.onChangeEnd,
  });

  @override
  State<SettingsSliderTile> createState() => _SettingsSliderTileState();
}

class _SettingsSliderTileState extends State<SettingsSliderTile> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final v = (_drag ?? widget.value).clamp(widget.min, widget.max);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      child: Column(
        children: [
          Row(children: [
            _IconBox(widget.icon, widget.color),
            const SizedBox(width: 12),
            Expanded(
                child: Text(widget.title,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600))),
            FlowPill(label: widget.label(v), color: widget.color),
          ]),
          Slider(
            value: v,
            min: widget.min,
            max: widget.max,
            divisions: widget.divisions,
            onChanged: (x) => setState(() => _drag = x),
            onChangeEnd: (x) {
              setState(() => _drag = null);
              widget.onChangeEnd(x);
            },
          ),
        ],
      ),
    );
  }
}

class SettingsSegmentedTile<T> extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  const SettingsSegmentedTile({
    super.key,
    required this.icon,
    this.color = FlowColors.brand,
    required this.title,
    this.subtitle,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            _IconBox(icon, color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                if (subtitle != null)
                  Text(subtitle!, style: TextStyle(fontSize: 12.5, color: context.flowMuted)),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FlowSegmented<T>(value: value, options: options, onChanged: onChanged),
          ),
        ],
      ),
    );
  }
}
