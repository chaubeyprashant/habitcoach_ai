import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/app_utils.dart';
import '../../models/screen_time.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/progress_ring.dart';
import '../../shared/widgets/usage_chart.dart';

enum _Range {
  week('7 days', 7),
  month('30 days', 30),
  quarter('90 days', 90);

  const _Range(this.label, this.days);
  final String label;
  final int days;
}

class TrendsScreen extends ConsumerStatefulWidget {
  const TrendsScreen({super.key});

  @override
  ConsumerState<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends ConsumerState<TrendsScreen> {
  _Range _range = _Range.week;

  @override
  Widget build(BuildContext context) {
    final stateAsync = ref.watch(screenTimeProvider);
    final taper = ref.watch(taperServiceProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Trends')),
      body: stateAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (state) {
          final days = _daysInRange(state.history, _range.days);
          final average = taper.averageMinutes(
            days.where((d) => d.totalMinutes > 0).toList(),
          );
          final thisWeek = taper.rollingAverage(state.history);
          final lastWeek =
              taper.rollingAverage(state.history, days: 7, offset: 7);
          final saved = taper.totalMinutesSaved(state.plan, state.history);
          final daysUnder = days.where((d) => d.metTarget).length;
          final daysWithTarget = days.where((d) => d.hasTarget).length;

          return ListView(
            padding: AppSpacing.pagePadding,
            children: [
              SegmentedButton<_Range>(
                segments: [
                  for (final r in _Range.values)
                    ButtonSegment(value: r, label: Text(r.label)),
                ],
                selected: {_range},
                onSelectionChanged: (s) => setState(() => _range = s.first),
              ),
              const SizedBox(height: AppSpacing.lg),

              if (days.isEmpty)
                const _EmptyState()
              else ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Daily average',
                          style: context.textTheme.bodySmall?.copyWith(
                            color: context.colorScheme.onSurface
                                .withValues(alpha: 0.6),
                          ),
                        ),
                        Text(
                          AppUtils.formatMinutes(average),
                          style: context.textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        UsageBarChart(
                          days: days,
                          currentTarget: state.plan.currentTarget,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                _WeekComparison(thisWeek: thisWeek, lastWeek: lastWeek),
                const SizedBox(height: AppSpacing.lg),

                Row(
                  children: [
                    Expanded(
                      child: StatCard(
                        label: 'Days under target',
                        value: daysWithTarget == 0
                            ? '—'
                            : '$daysUnder/$daysWithTarget',
                        icon: Icons.check_circle_outline,
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: StatCard(
                        label: 'Time back vs baseline',
                        value: AppUtils.formatMinutesLong(saved),
                        icon: Icons.hourglass_bottom,
                        color: AppColors.xpGold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),

                Text(
                  'Day by day',
                  style: context.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final day in days.reversed) _DayRow(day: day),
              ],

              const SizedBox(height: AppSpacing.xl),
            ],
          );
        },
      ),
    );
  }

  List<DayUsage> _daysInRange(List<DayUsage> history, int days) {
    final now = DateTime.now();
    final cutoff = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: days - 1));
    return history.where((d) => !d.date.isBefore(cutoff)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }
}

/// The comparison that actually tells you whether this is working.
class _WeekComparison extends StatelessWidget {
  const _WeekComparison({required this.thisWeek, required this.lastWeek});

  final int thisWeek;
  final int lastWeek;

  @override
  Widget build(BuildContext context) {
    if (lastWeek <= 0) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Text(
            'Once you have two weeks of data, this is where you will see '
            'whether the number is actually moving.',
            style: context.textTheme.bodySmall,
          ),
        ),
      );
    }

    final diff = lastWeek - thisWeek;
    final improved = diff > 0;
    final percent = (diff.abs() / lastWeek * 100).round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Icon(
              improved ? Icons.trending_down : Icons.trending_up,
              color: improved ? AppColors.success : AppColors.warning,
              size: 32,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    improved
                        ? '${AppUtils.formatMinutes(diff)} less per day'
                        : '${AppUtils.formatMinutes(diff.abs())} more per day',
                    style: context.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: improved ? AppColors.success : AppColors.warning,
                    ),
                  ),
                  Text(
                    '$percent% ${improved ? 'down' : 'up'} on last week — '
                    '${AppUtils.formatMinutes(thisWeek)} vs '
                    '${AppUtils.formatMinutes(lastWeek)}',
                    style: context.textTheme.bodySmall?.copyWith(
                      color:
                          context.colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({required this.day});

  final DayUsage day;

  @override
  Widget build(BuildContext context) {
    final color = !day.hasTarget
        ? context.colorScheme.onSurface.withValues(alpha: 0.4)
        : day.metTarget
            ? AppColors.success
            : AppColors.warning;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            !day.hasTarget
                ? Icons.remove
                : day.metTarget
                    ? Icons.check_circle
                    : Icons.cancel_outlined,
            size: 18,
            color: color,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              DateFormat('EEE d MMM').format(day.date),
              style: context.textTheme.bodyMedium,
            ),
          ),
          if (day.source == UsageSource.manual)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: Tooltip(
                message: 'Entered by hand',
                child: Icon(
                  Icons.edit_note,
                  size: 16,
                  color:
                      context.colorScheme.onSurface.withValues(alpha: 0.45),
                ),
              ),
            ),
          Text(
            AppUtils.formatMinutes(day.totalMinutes),
            style: context.textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          if (day.hasTarget) ...[
            Text(
              ' / ${AppUtils.formatMinutes(day.targetMinutes!)}',
              style: context.textTheme.bodySmall?.copyWith(
                color: context.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
      child: Column(
        children: [
          const Icon(Icons.insights_outlined, size: 44),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Nothing to chart yet',
            style: context.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Come back tomorrow — one day is not a trend.',
            textAlign: TextAlign.center,
            style: context.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
