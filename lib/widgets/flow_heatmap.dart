import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/theme/app_theme.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// GitHub-style calendar heatmap. [data] maps a calendar day to a count.
/// Shows [weeks] columns ending at [end] (default today), Monday-first rows.
class FlowHeatmap extends StatelessWidget {
  final Map<DateTime, int> data;
  final int weeks;
  final Color color;
  final DateTime? end;
  final String unit;

  const FlowHeatmap({
    super.key,
    required this.data,
    this.weeks = 26,
    this.color = FlowColors.success,
    this.end,
    this.unit = 'completions',
  });

  static const double cell = 13, gap = 3;

  @override
  Widget build(BuildContext context) {
    final normalized = <DateTime, int>{};
    data.forEach((k, v) => normalized[_day(k)] = (normalized[_day(k)] ?? 0) + v);
    final last = _day(end ?? DateTime.now());
    final start = last.subtract(Duration(days: (weeks - 1) * 7 + (last.weekday - 1)));
    final maxV = normalized.values.fold<int>(0, (a, b) => a > b ? a : b);
    final dark = context.isDarkMode;
    final empty = dark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFEBEDF3);

    Color levelColor(int v) {
      if (v <= 0 || maxV == 0) return empty;
      final r = v / maxV;
      final level = r > 0.75 ? 4 : r > 0.5 ? 3 : r > 0.25 ? 2 : 1;
      return color.withValues(alpha: 0.25 + 0.18 * level);
    }

    final columns = <Widget>[];
    String? lastMonth;
    for (var w = 0; w < weeks; w++) {
      final weekStart = start.add(Duration(days: w * 7));
      final month = DateFormat('MMM').format(weekStart);
      final showMonth = w == 0 || (month != lastMonth && weekStart.day <= 7);
      if (showMonth) lastMonth = month;
      columns.add(Padding(
        padding: const EdgeInsets.only(right: gap),
        child: Column(children: [
          SizedBox(
            height: 16,
            width: cell,
            child: showMonth
                ? OverflowBox(
                    maxWidth: 40,
                    alignment: Alignment.centerLeft,
                    child: Text(month,
                        style: TextStyle(fontSize: 10, color: context.flowMuted)))
                : null,
          ),
          for (var d = 0; d < 7; d++)
            Builder(builder: (_) {
              final date = weekStart.add(Duration(days: d));
              if (date.isAfter(last)) {
                return const SizedBox(width: cell, height: cell + gap);
              }
              final v = normalized[date] ?? 0;
              return Tooltip(
                waitDuration: const Duration(milliseconds: 150),
                message: '${v == 0 ? 'No' : v} $unit · ${DateFormat('EEE, MMM d').format(date)}',
                child: Container(
                  width: cell,
                  height: cell,
                  margin: const EdgeInsets.only(bottom: gap),
                  decoration: BoxDecoration(
                    color: levelColor(v),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              );
            }),
        ]),
      ));
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: columns),
    );
  }
}
