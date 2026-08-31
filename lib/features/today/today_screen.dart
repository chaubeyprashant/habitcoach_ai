import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/route_paths.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/app_utils.dart';
import '../../models/coach.dart';
import '../../models/screen_time.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/achievements_grid.dart';
import '../../shared/widgets/app_usage_tile.dart';
import '../../shared/widgets/progress_ring.dart';

/// The home screen: one number, one target, one thing to do about it.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _drainRewards());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from another app is exactly when the number has changed,
    // and it's also how we learn the user granted usage access in Settings.
    if (state == AppLifecycleState.resumed) {
      ref.read(screenTimeProvider.notifier).refreshUsageOnly();
      ref.invalidate(trackingPermissionProvider);
    }
  }

  /// Show anything earned since the last open, once.
  void _drainRewards() {
    final notifier = ref.read(screenTimeProvider.notifier);
    final rewards = notifier.lastRewards;
    if (rewards == null || !rewards.hasRewards || !mounted) return;

    notifier.clearRewards();
    showGamificationReward(
      context,
      xpEarned: rewards.xpEarned,
      leveledUp: rewards.leveledUp,
      newLevel: rewards.newLevel,
      achievements: rewards.newAchievements,
      messages: rewards.messages,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(screenTimeProvider, (_, __) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _drainRewards());
    });

    final stateAsync = ref.watch(screenTimeProvider);
    final profile = ref.watch(userProfileProvider).valueOrNull;

    return Scaffold(
      body: SafeArea(
        child: stateAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => _ErrorView(
            error: e,
            onRetry: () => ref.read(screenTimeProvider.notifier).load(),
          ),
          data: (state) => RefreshIndicator(
            onRefresh: () => ref.read(screenTimeProvider.notifier).load(),
            child: ListView(
              padding: AppSpacing.pagePadding,
              children: [
                _Header(name: profile?.displayName, streak: profile?.currentStreak ?? 0),
                const SizedBox(height: AppSpacing.lg),

                if (state.pendingReview != null) ...[
                  _ReviewBanner(
                    review: state.pendingReview!,
                    onDismiss: () =>
                        ref.read(screenTimeProvider.notifier).dismissReview(),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],

                if (!state.hasPermission && state.isTrackingSupported) ...[
                  const _PermissionCard(),
                  const SizedBox(height: AppSpacing.lg),
                ],

                _TodayDial(state: state)
                    .animate()
                    .fadeIn(duration: 400.ms)
                    .slideY(begin: 0.04),

                const SizedBox(height: AppSpacing.lg),
                const _CoachCard(),

                const SizedBox(height: AppSpacing.lg),
                _TopApps(state: state),

                const SizedBox(height: AppSpacing.lg),
                const _SessionCta(),

                if (!state.hasPermission) ...[
                  const SizedBox(height: AppSpacing.lg),
                  const _ManualLogCard(),
                ],

                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.name, required this.streak});

  final String? name;
  final int streak;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppUtils.greeting(),
                style: context.textTheme.bodyMedium?.copyWith(
                  color: context.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              Text(
                name?.isNotEmpty == true ? name! : 'Today',
                style: context.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        if (streak > 0) _StreakBadge(streak: streak),
      ],
    );
  }
}

class _StreakBadge extends StatelessWidget {
  const _StreakBadge({required this.streak});

  final int streak;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.streakFire.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('🔥', style: TextStyle(fontSize: 15)),
          const SizedBox(width: 6),
          Text(
            '$streak day${streak == 1 ? '' : 's'}',
            style: context.textTheme.labelLarge?.copyWith(
              color: AppColors.streakFire,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

/// The one number that matters, and what it's measured against.
class _TodayDial extends StatelessWidget {
  const _TodayDial({required this.state});

  final ScreenTimeState state;

  @override
  Widget build(BuildContext context) {
    final ringColor = !state.hasTarget
        ? AppColors.primary
        : state.isOverTarget
            ? AppColors.warning
            : AppColors.success;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            ProgressRing(
              percent: state.hasTarget ? state.percentUsed : 100,
              size: 176,
              strokeWidth: 14,
              color: ringColor,
              center: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    AppUtils.formatMinutes(state.usedMinutes),
                    style: context.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'on screen today',
                    style: context.textTheme.bodySmall?.copyWith(
                      color:
                          context.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            _DialCaption(state: state),
          ],
        ),
      ),
    );
  }
}

class _DialCaption extends StatelessWidget {
  const _DialCaption({required this.state});

  final ScreenTimeState state;

  @override
  Widget build(BuildContext context) {
    if (state.plan.isMeasuringBaseline) {
      final left = state.plan.baselineDaysRemaining;
      return _CaptionText(
        headline: 'Measuring your normal',
        detail: left > 0
            ? '$left more ${left == 1 ? 'day' : 'days'} before your first target. '
                'Use your phone exactly as you would anyway.'
            : 'Your first target arrives on your next open.',
      );
    }

    if (!state.hasTarget) {
      return const _CaptionText(
        headline: 'No target set',
        detail: 'Set up your plan to start bringing this number down.',
      );
    }

    final target = state.targetMinutes!;

    if (state.isOverTarget) {
      final over = state.usedMinutes - target;
      return _CaptionText(
        headline: '${AppUtils.formatMinutes(over)} over target',
        detail: "Today's target was ${AppUtils.formatMinutes(target)}. "
            'One day over does not reset your plan.',
        color: AppColors.warning,
      );
    }

    return _CaptionText(
      headline: '${AppUtils.formatMinutes(state.remainingMinutes)} left',
      detail: "Today's target is ${AppUtils.formatMinutes(target)}.",
      color: AppColors.success,
    );
  }
}

class _CaptionText extends StatelessWidget {
  const _CaptionText({
    required this.headline,
    required this.detail,
    this.color,
  });

  final String headline;
  final String detail;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          headline,
          textAlign: TextAlign.center,
          style: context.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          detail,
          textAlign: TextAlign.center,
          style: context.textTheme.bodySmall?.copyWith(
            color: context.colorScheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }
}

class _CoachCard extends ConsumerWidget {
  const _CoachCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final noteAsync = ref.watch(coachNoteProvider);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: noteAsync.when(
          loading: () => const SizedBox(
            height: 44,
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
          error: (_, __) => const SizedBox.shrink(),
          data: (note) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _tint(note.type).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Icon(_icon(note.type), size: 19, color: _tint(note.type)),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  note.message,
                  style: context.textTheme.bodyMedium?.copyWith(height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _tint(CoachNoteType type) => switch (type) {
        CoachNoteType.praise => AppColors.success,
        CoachNoteType.warning => AppColors.warning,
        CoachNoteType.milestone => AppColors.xpGold,
        CoachNoteType.insight => AppColors.primary,
        CoachNoteType.neutral => AppColors.info,
      };

  IconData _icon(CoachNoteType type) => switch (type) {
        CoachNoteType.praise => Icons.trending_down,
        CoachNoteType.warning => Icons.error_outline,
        CoachNoteType.milestone => Icons.flag_outlined,
        CoachNoteType.insight => Icons.lightbulb_outline,
        CoachNoteType.neutral => Icons.access_time,
      };
}

class _TopApps extends StatelessWidget {
  const _TopApps({required this.state});

  final ScreenTimeState state;

  @override
  Widget build(BuildContext context) {
    final apps = state.today.apps.take(3).toList();

    if (apps.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Where it went',
                    style: context.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => context.push(RoutePaths.apps),
                  child: const Text('All apps'),
                ),
              ],
            ),
            for (var i = 0; i < apps.length; i++)
              AppUsageTile(
                usage: apps[i],
                totalMinutes: state.usedMinutes,
                rank: i,
              ),
          ],
        ),
      ),
    );
  }
}

class _SessionCta extends StatelessWidget {
  const _SessionCta();

  @override
  Widget build(BuildContext context) {
    return Card(
      color: AppColors.primary.withValues(alpha: 0.08),
      child: InkWell(
        onTap: () => context.push(RoutePaths.session),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              const Icon(Icons.do_not_disturb_on_outlined,
                  color: AppColors.primary),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Put it down for a bit',
                      style: context.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Start a phone-free stretch. We check it actually was.',
                      style: context.textTheme.bodySmall?.copyWith(
                        color: context.colorScheme.onSurface
                            .withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown until usage access is granted. This is the single most important
/// conversion in the app — without it every number is a guess.
class _PermissionCard extends ConsumerWidget {
  const _PermissionCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      color: AppColors.warning.withValues(alpha: 0.1),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.visibility_off_outlined,
                    color: AppColors.warning),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Tracking is off',
                    style: context.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Without usage access we cannot see your screen time, so you '
              'would have to type it in yourself every day. One switch in '
              'Settings fixes that.',
              style: context.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              onPressed: () async {
                await ref
                    .read(screenTimeRepositoryProvider)
                    .openTrackingSettings();
              },
              child: const Text('Turn on tracking'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ManualLogCard extends ConsumerStatefulWidget {
  const _ManualLogCard();

  @override
  ConsumerState<_ManualLogCard> createState() => _ManualLogCardState();
}

class _ManualLogCardState extends ConsumerState<_ManualLogCard> {
  late int _minutes;

  @override
  void initState() {
    super.initState();
    _minutes =
        ref.read(screenTimeProvider).valueOrNull?.usedMinutes ?? 180;
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Log today by hand',
              style: context.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            Text(
              "Check your phone's own Digital Wellbeing screen and enter the "
              'total.',
              style: context.textTheme.bodySmall?.copyWith(
                color: context.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              AppUtils.formatMinutes(_minutes),
              style: context.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            Slider(
              value: _minutes.toDouble(),
              min: 0,
              max: 900,
              divisions: 60,
              label: AppUtils.formatMinutes(_minutes),
              onChanged: (v) => setState(() => _minutes = v.round()),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: () async {
                  await ref
                      .read(screenTimeProvider.notifier)
                      .logManualMinutes(_minutes);
                  if (context.mounted) {
                    context.showSnackBar('Logged for today');
                  }
                },
                child: const Text('Save'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewBanner extends StatelessWidget {
  const _ReviewBanner({required this.review, required this.onDismiss});

  final WeeklyReview review;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final (title, body, color) = switch (review.outcome) {
      WeeklyOutcome.steppedDown => (
          'Target lowered',
          'You came in under ${AppUtils.formatMinutes(review.previousTarget ?? 0)} on '
              '${review.daysMetTarget} of ${review.daysCounted} days. '
              'This week it is ${AppUtils.formatMinutes(review.newTarget ?? 0)}.',
          AppColors.success,
        ),
      WeeklyOutcome.held => (
          'Holding this week',
          'You hit target on ${review.daysMetTarget} of ${review.daysCounted} days, '
              'so the target stays at '
              '${AppUtils.formatMinutes(review.newTarget ?? 0)}. '
              'No penalty — the plan waits for you.',
          AppColors.info,
        ),
      WeeklyOutcome.baselineComplete => (
          'Baseline set',
          'Your normal is ${AppUtils.formatMinutes(review.plan.baselineMinutes)} a day. '
              'First target: ${AppUtils.formatMinutes(review.newTarget ?? 0)}.',
          AppColors.primary,
        ),
      WeeklyOutcome.notDue => ('', '', AppColors.primary),
    };

    if (title.isEmpty) return const SizedBox.shrink();

    return Card(
      color: color.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: context.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold, color: color),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: onDismiss,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            Text(body, style: context.textTheme.bodySmall),
          ],
        ),
      ),
    ).animate().fadeIn().slideY(begin: -0.06);
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: AppSpacing.pagePadding,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 40),
            const SizedBox(height: AppSpacing.md),
            Text(
              "${AppConstants.appName} could not read your screen time.",
              textAlign: TextAlign.center,
              style: context.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '$error',
              textAlign: TextAlign.center,
              style: context.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
