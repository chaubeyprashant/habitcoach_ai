import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/app_utils.dart';
import '../../models/screen_time.dart';
import '../../providers/app_providers.dart';

/// The taper itself: where you started, where you are, where it ends.
class PlanScreen extends ConsumerWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stateAsync = ref.watch(screenTimeProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Your plan')),
      body: stateAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (state) {
          final plan = state.plan;

          if (!plan.isStarted) {
            return const _NoPlan();
          }

          return ListView(
            padding: AppSpacing.pagePadding,
            children: [
              _JourneyCard(plan: plan),
              const SizedBox(height: AppSpacing.lg),
              _StatusCard(plan: plan),
              const SizedBox(height: AppSpacing.lg),
              _UpcomingSteps(plan: plan),
              const SizedBox(height: AppSpacing.lg),
              _PlanSettings(plan: plan),
              const SizedBox(height: AppSpacing.xl),
            ],
          );
        },
      ),
    );
  }
}

class _JourneyCard extends StatelessWidget {
  const _JourneyCard({required this.plan});

  final TaperPlan plan;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _Endpoint(
                  label: 'Started at',
                  value: AppUtils.formatMinutes(plan.baselineMinutes),
                  color: context.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
                _Endpoint(
                  label: 'Right now',
                  value: plan.currentTarget == null
                      ? 'measuring'
                      : AppUtils.formatMinutes(plan.currentTarget!),
                  color: AppColors.primary,
                  emphasise: true,
                ),
                _Endpoint(
                  label: 'Goal',
                  value: AppUtils.formatMinutes(plan.goalMinutes),
                  color: AppColors.success,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: (plan.progressPercent / 100).clamp(0.0, 1.0),
                minHeight: 10,
                backgroundColor:
                    context.colorScheme.onSurface.withValues(alpha: 0.08),
                valueColor: const AlwaysStoppedAnimation(AppColors.primary),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              plan.hasReachedGoal
                  ? 'You are at your goal. Holding it is the whole job now.'
                  : '${plan.progressPercent.round()}% of the way down. '
                      '${plan.estimatedWeeksRemaining} '
                      '${plan.estimatedWeeksRemaining == 1 ? 'week' : 'weeks'} '
                      'to go at this pace.',
              textAlign: TextAlign.center,
              style: context.textTheme.bodySmall?.copyWith(
                color: context.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Endpoint extends StatelessWidget {
  const _Endpoint({
    required this.label,
    required this.value,
    required this.color,
    this.emphasise = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool emphasise;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: context.textTheme.labelSmall?.copyWith(
            color: context.colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: (emphasise
                  ? context.textTheme.titleLarge
                  : context.textTheme.titleMedium)
              ?.copyWith(fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.plan});

  final TaperPlan plan;

  @override
  Widget build(BuildContext context) {
    final review = plan.nextReviewDate;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Row(
              icon: Icons.stairs_outlined,
              label: 'Week of the plan',
              value: plan.isMeasuringBaseline
                  ? 'Measuring'
                  : 'Week ${plan.currentStep}',
            ),
            _Row(
              icon: Icons.speed,
              label: 'Pace',
              value: '${plan.pace.label} — '
                  '${plan.pace.percentPerWeek}% a week',
            ),
            if (review != null)
              _Row(
                icon: Icons.event_outlined,
                label: 'Next review',
                value: DateFormat('EEE d MMM').format(review),
              ),
            if (plan.holdWeeks > 0)
              _Row(
                icon: Icons.pause_circle_outline,
                label: 'Weeks held',
                value: '${plan.holdWeeks}',
              ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Your target only drops on weeks you came in under it on at '
              'least 4 days. Miss a week and it simply repeats.',
              style: context.textTheme.bodySmall?.copyWith(
                color: context.colorScheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(label, style: context.textTheme.bodyMedium)),
          Text(
            value,
            style: context.textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// The next few weeks, laid out. Seeing that week 6 is 3h and not zero is
/// what makes the plan feel survivable.
class _UpcomingSteps extends StatelessWidget {
  const _UpcomingSteps({required this.plan});

  final TaperPlan plan;

  @override
  Widget build(BuildContext context) {
    final steps = <(int, int)>[];
    for (var i = 0; i < 8; i++) {
      final step = plan.currentStep + i;
      final target = plan.targetForStep(step);
      if (target == null) continue;
      steps.add((step, target));
      if (target <= plan.goalMinutes) break;
    }

    if (steps.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'What comes next',
              style: context.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final (step, target) in steps)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    SizedBox(
                      width: 70,
                      child: Text(
                        step == plan.currentStep ? 'Now' : 'Week $step',
                        style: context.textTheme.bodySmall?.copyWith(
                          fontWeight: step == plan.currentStep
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: step == plan.currentStep
                              ? AppColors.primary
                              : context.colorScheme.onSurface
                                  .withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: plan.baselineMinutes <= 0
                              ? 0
                              : (target / plan.baselineMinutes)
                                  .clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: context.colorScheme.onSurface
                              .withValues(alpha: 0.06),
                          valueColor: AlwaysStoppedAnimation(
                            step == plan.currentStep
                                ? AppColors.primary
                                : AppColors.primary.withValues(alpha: 0.35),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    SizedBox(
                      width: 56,
                      child: Text(
                        AppUtils.formatMinutes(target),
                        textAlign: TextAlign.right,
                        style: context.textTheme.bodySmall
                            ?.copyWith(fontWeight: FontWeight.w600),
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

class _PlanSettings extends ConsumerWidget {
  const _PlanSettings({required this.plan});

  final TaperPlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: const Text('Goal'),
            subtitle: Text(
              'Land at ${AppUtils.formatMinutes(plan.goalMinutes)} a day',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _editGoal(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.speed),
            title: const Text('Pace'),
            subtitle: Text(plan.pace.description),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _editPace(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.restart_alt),
            title: const Text('Restart the plan'),
            subtitle: const Text('Re-measure your baseline from scratch'),
            onTap: () => _confirmRestart(context, ref),
          ),
        ],
      ),
    );
  }

  Future<void> _editGoal(BuildContext context, WidgetRef ref) async {
    var minutes = plan.goalMinutes;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: AppSpacing.lg,
            right: AppSpacing.lg,
            top: AppSpacing.lg,
            bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Where do you want to end up?',
                style: context.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                AppUtils.formatMinutes(minutes),
                style: context.textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              Slider(
                value: minutes.toDouble(),
                min: 30,
                max: 480,
                divisions: 30,
                onChanged: (v) => setSheetState(() => minutes = v.round()),
              ),
              Text(
                'Most people who stick with this land somewhere between 2 and '
                '3 hours. Picking 30 minutes usually means quitting in week 3.',
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Save'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (saved == true) {
      await ref
          .read(screenTimeProvider.notifier)
          .savePlan(plan.copyWith(goalMinutes: minutes));
    }
  }

  Future<void> _editPace(BuildContext context, WidgetRef ref) async {
    final picked = await showModalBottomSheet<TaperPace>(
      context: context,
      builder: (context) => SafeArea(
        child: RadioGroup<TaperPace>(
          groupValue: plan.pace,
          onChanged: (v) => Navigator.of(context).pop(v),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: AppSpacing.md),
              for (final pace in TaperPace.values)
                RadioListTile<TaperPace>(
                  value: pace,
                  title: Text('${pace.label} — ${pace.percentPerWeek}% a week'),
                  subtitle: Text(pace.description),
                ),
              const SizedBox(height: AppSpacing.md),
            ],
          ),
        ),
      ),
    );

    if (picked != null) {
      await ref
          .read(screenTimeProvider.notifier)
          .savePlan(plan.copyWith(pace: picked));
    }
  }

  Future<void> _confirmRestart(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restart the plan?'),
        content: const Text(
          'Your history stays. The plan goes back to measuring your baseline '
          'for a week, then starts stepping down again from there.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Restart'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final now = DateTime.now();
    await ref.read(screenTimeProvider.notifier).savePlan(
          TaperPlan(
            goalMinutes: plan.goalMinutes,
            pace: plan.pace,
            startedAt: DateTime(now.year, now.month, now.day),
            lastStepAt: DateTime(now.year, now.month, now.day),
          ),
        );
  }
}

class _NoPlan extends StatelessWidget {
  const _NoPlan();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: AppSpacing.pagePadding,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.trending_down, size: 44),
            const SizedBox(height: AppSpacing.md),
            Text('No plan yet', style: context.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Finish setup and your taper will appear here.',
              textAlign: TextAlign.center,
              style: context.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
