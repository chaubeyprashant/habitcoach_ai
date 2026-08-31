import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/app_utils.dart';
import '../../models/screen_time.dart';

/// Daily screen time as bars, with the target drawn across as a line.
///
/// Bars are coloured against the target that was in force on that day, so a
/// day that was a win at the time keeps reading as a win after the target
/// steps down.
class UsageBarChart extends StatelessWidget {
  const UsageBarChart({
    super.key,
    required this.days,
    this.currentTarget,
    this.height = 200,
  });

  final List<DayUsage> days;
  final int? currentTarget;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            'No data yet',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      );
    }

    final maxUsage = days.fold<int>(
      0,
      (max, d) => d.totalMinutes > max ? d.totalMinutes : max,
    );
    final ceiling = [
      maxUsage.toDouble(),
      (currentTarget ?? 0).toDouble(),
      60.0,
    ].reduce((a, b) => a > b ? a : b);

    // Headroom so the tallest bar doesn't touch the top of the chart.
    final maxY = ceiling * 1.2;

    return SizedBox(
      height: height,
      child: BarChart(
        BarChartData(
          maxY: maxY,
          alignment: BarChartAlignment.spaceAround,
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final day = days[group.x];
                return BarTooltipItem(
                  '${AppUtils.formatMinutes(day.totalMinutes)}\n',
                  TextStyle(
                    color: Theme.of(context).colorScheme.onInverseSurface,
                    fontWeight: FontWeight.bold,
                  ),
                  children: [
                    TextSpan(
                      text: day.hasTarget
                          ? 'target ${AppUtils.formatMinutes(day.targetMinutes!)}'
                          : 'no target',
                      style: TextStyle(
                        color: Theme.of(context)
                            .colorScheme
                            .onInverseSurface
                            .withValues(alpha: 0.7),
                        fontSize: 11,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: maxY / 3,
            getDrawingHorizontalLine: (value) => FlLine(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.06),
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                interval: maxY / 3,
                getTitlesWidget: (value, meta) {
                  if (value <= 0) return const SizedBox.shrink();
                  return Text(
                    AppUtils.formatMinutes(value.round()),
                    style: Theme.of(context).textTheme.labelSmall,
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= days.length) {
                    return const SizedBox.shrink();
                  }
                  // Crowded ranges get every other label.
                  if (days.length > 10 && index.isOdd) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _dayLabel(days[index].date),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  );
                },
              ),
            ),
          ),
          extraLinesData: currentTarget != null && currentTarget! > 0
              ? ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: currentTarget!.toDouble(),
                      color: AppColors.secondary,
                      strokeWidth: 2,
                      dashArray: [6, 4],
                    ),
                  ],
                )
              : null,
          barGroups: [
            for (var i = 0; i < days.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: days[i].totalMinutes.toDouble(),
                    width: days.length > 14 ? 8 : 14,
                    borderRadius: BorderRadius.circular(4),
                    color: _barColor(days[i]),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Color _barColor(DayUsage day) {
    if (!day.hasTarget) return AppColors.primary.withValues(alpha: 0.4);
    return day.metTarget ? AppColors.success : AppColors.warning;
  }

  static const _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  String _dayLabel(DateTime date) => _weekdays[date.weekday - 1];
}
