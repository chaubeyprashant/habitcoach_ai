import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/route_paths.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/app_utils.dart';
import '../../models/screen_time.dart';
import '../../models/user_profile.dart';
import '../../providers/app_providers.dart';

/// Setup, in the order that earns trust.
///
/// The pitch comes first, then we ask for tracking, then — critically — we
/// show the user their own real number before asking them to commit to
/// anything. Someone who has just seen "you averaged 6h 12m" is a different
/// person from someone who hasn't.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen>
    with WidgetsBindingObserver {
  final _controller = PageController();
  final _detailController = TextEditingController();

  int _page = 0;
  bool _checkingPermission = false;

  /// Real measured average once backfill lands, otherwise null.
  int? _measuredBaseline;

  /// What the user says they do, used only when we cannot measure.
  int _estimatedBaseline = 300;

  int _goalMinutes = AppConstants.defaultGoalMinutes;
  TaperPace _pace = TaperPace.steady;
  ReductionReason _reason = ReductionReason.time;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    _detailController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The permission is granted in Settings, not in a dialog, so returning
    // to the app is the only signal we get.
    if (state == AppLifecycleState.resumed && _page == 1) {
      _checkPermissionAndBackfill();
    }
  }

  int get _baseline => _measuredBaseline ?? _estimatedBaseline;

  Future<void> _checkPermissionAndBackfill() async {
    if (_checkingPermission) return;
    setState(() => _checkingPermission = true);

    final repo = ref.read(screenTimeRepositoryProvider);
    final granted = await repo.hasTrackingPermission();

    if (granted) {
      await repo.backfillHistory();
      final measured = repo.backfilledBaseline();
      if (mounted && measured != null) {
        setState(() {
          _measuredBaseline = measured;
          // Default the goal to something that is actually a reduction for
          // this person, not a generic two hours.
          _goalMinutes = math.max(45, (measured * 0.45).round());
        });
      }
    }

    if (!mounted) return;
    setState(() => _checkingPermission = false);
    ref.invalidate(trackingPermissionProvider);

    if (granted) _next();
  }

  void _next() {
    if (_page >= 4) return;
    _controller.nextPage(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
    );
  }

  Future<void> _finish() async {
    if (_saving) return;
    setState(() => _saving = true);

    final profile = UserProfile(
      id: const Uuid().v4(),
      reason: _reason,
      reasonDetail: _detailController.text.trim().isEmpty
          ? null
          : _detailController.text.trim(),
      createdAt: DateTime.now(),
    );

    await ref.read(userProfileProvider.notifier).completeOnboarding(profile);

    await ref.read(screenTimeProvider.notifier).startPlan(
          estimatedBaselineMinutes: _baseline,
          goalMinutes: _goalMinutes,
          pace: _pace,
        );

    if (!mounted) return;
    context.go(RoutePaths.today);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  for (var i = 0; i < 5; i++)
                    Expanded(
                      child: Container(
                        height: 3,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: i <= _page
                              ? AppColors.primary
                              : context.colorScheme.onSurface
                                  .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _controller,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  _PitchPage(onNext: _next),
                  _PermissionPage(
                    checking: _checkingPermission,
                    onGrant: () async {
                      await ref
                          .read(screenTimeRepositoryProvider)
                          .openTrackingSettings();
                    },
                    onSkip: _next,
                  ),
                  _BaselinePage(
                    measured: _measuredBaseline,
                    estimated: _estimatedBaseline,
                    onEstimateChanged: (v) =>
                        setState(() => _estimatedBaseline = v),
                    onNext: _next,
                  ),
                  _ReasonPage(
                    selected: _reason,
                    detailController: _detailController,
                    onSelected: (r) => setState(() => _reason = r),
                    onNext: _next,
                  ),
                  _PlanPage(
                    baseline: _baseline,
                    goalMinutes: _goalMinutes,
                    pace: _pace,
                    saving: _saving,
                    onGoalChanged: (v) => setState(() => _goalMinutes = v),
                    onPaceChanged: (p) => setState(() => _pace = p),
                    onFinish: _finish,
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

class _Page extends StatelessWidget {
  const _Page({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      children: children,
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: context.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.bold,
        height: 1.2,
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: context.textTheme.bodyMedium?.copyWith(
        height: 1.5,
        color: context.colorScheme.onSurface.withValues(alpha: 0.75),
      ),
    );
  }
}

class _PitchPage extends StatelessWidget {
  const _PitchPage({required this.onNext});

  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return _Page(
      children: [
        const SizedBox(height: AppSpacing.xl),
        Text(
          AppConstants.appName,
          style: context.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        _Title(AppConstants.appTagline),
        const SizedBox(height: AppSpacing.lg),
        _Body(AppConstants.appPitch),
        const SizedBox(height: AppSpacing.xl),
        const _Bullet(
          icon: Icons.query_stats,
          title: 'It measures, you do not',
          body: 'Real per-app screen time straight from Android. No logging, '
              'no guessing.',
        ),
        const _Bullet(
          icon: Icons.stairs_outlined,
          title: 'One small step a week',
          body: 'Your target drops by a few percent each week from wherever '
              'you actually are. Not from zero.',
        ),
        const _Bullet(
          icon: Icons.pause_circle_outline,
          title: 'A bad week just repeats',
          body: 'Miss your target and nothing gets harder. The plan waits.',
        ),
        const SizedBox(height: AppSpacing.xl),
        FilledButton(
          onPressed: onNext,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
          child: const Text('Get started'),
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
    ).animate().fadeIn(duration: 400.ms);
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.primary, size: 22),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.textTheme.bodyLarge
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: context.textTheme.bodySmall?.copyWith(
                    height: 1.4,
                    color:
                        context.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionPage extends ConsumerWidget {
  const _PermissionPage({
    required this.checking,
    required this.onGrant,
    required this.onSkip,
  });

  final bool checking;
  final Future<void> Function() onGrant;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supported =
        ref.watch(screenTimeRepositoryProvider).isAutoTrackingSupported;

    if (!supported) {
      // iOS has no readable screen-time API for third-party apps, so don't
      // pretend otherwise — go straight to the manual path.
      return _Page(
        children: [
          const SizedBox(height: AppSpacing.xl),
          const _Title('We will need your help on this device'),
          const SizedBox(height: AppSpacing.md),
          const _Body(
            'This platform does not let apps read your screen time, so you '
            'will enter it yourself each day. Everything else works the same.',
          ),
          const SizedBox(height: AppSpacing.xl),
          FilledButton(
            onPressed: onSkip,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: const Text('Continue'),
          ),
        ],
      );
    }

    return _Page(
      children: [
        const SizedBox(height: AppSpacing.xl),
        const _Title('Let it see your screen time'),
        const SizedBox(height: AppSpacing.md),
        const _Body(
          'Android keeps a record of how long each app is open. Give '
          'Taper access to it and your numbers fill in on their own — '
          'including the last week, so you get a real baseline today rather '
          'than in seven days.',
        ),
        const SizedBox(height: AppSpacing.lg),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.lock_outline, size: 18),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      'Where this data goes',
                      style: context.textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Which apps you use, and for how long, stays on this phone. '
                  'If you sign in, only your daily totals sync — never the '
                  'per-app breakdown.',
                  style: context.textTheme.bodySmall?.copyWith(height: 1.4),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          "You'll land on Android's Usage access list. Find Taper and turn "
          'the switch on, then come back here.',
          style: context.textTheme.bodySmall?.copyWith(
            color: context.colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          onPressed: checking ? null : onGrant,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
          child: checking
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Open Settings'),
        ),
        TextButton(
          onPressed: onSkip,
          child: const Text('Skip — I will log it myself'),
        ),
      ],
    );
  }
}

/// The moment that sells the app: their own number, measured.
class _BaselinePage extends StatelessWidget {
  const _BaselinePage({
    required this.measured,
    required this.estimated,
    required this.onEstimateChanged,
    required this.onNext,
  });

  final int? measured;
  final int estimated;
  final ValueChanged<int> onEstimateChanged;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    if (measured != null) {
      final perYear = (measured! * 365) / (60 * 24);

      return _Page(
        children: [
          const SizedBox(height: AppSpacing.xl),
          const _Title('Here is your actual number'),
          const SizedBox(height: AppSpacing.lg),
          Center(
            child: Column(
              children: [
                Text(
                  AppUtils.formatMinutes(measured!),
                  style: context.textTheme.displayMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  'a day, on average',
                  style: context.textTheme.bodyMedium?.copyWith(
                    color:
                        context.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ).animate().fadeIn(duration: 500.ms).scale(begin: const Offset(0.9, 0.9)),
          const SizedBox(height: AppSpacing.lg),
          _Body(
            'At this rate that is ${perYear.toStringAsFixed(0)} days a year. '
            'This is your baseline — everything from here is measured against '
            'it, and nothing about it is a failure. It is just where you '
            'start.',
          ),
          const SizedBox(height: AppSpacing.xl),
          FilledButton(
            onPressed: onNext,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: const Text('Continue'),
          ),
        ],
      );
    }

    return _Page(
      children: [
        const SizedBox(height: AppSpacing.xl),
        const _Title('Roughly how long are you on your phone?'),
        const SizedBox(height: AppSpacing.md),
        const _Body(
          'A guess is fine. We will replace it with the real figure once '
          'there are a few days of data.',
        ),
        const SizedBox(height: AppSpacing.xl),
        Center(
          child: Text(
            AppUtils.formatMinutes(estimated),
            style: context.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
            ),
          ),
        ),
        Slider(
          value: estimated.toDouble(),
          min: 60,
          max: 720,
          divisions: 44,
          onChanged: (v) => onEstimateChanged(v.round()),
        ),
        const SizedBox(height: AppSpacing.xl),
        FilledButton(
          onPressed: onNext,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
          child: const Text('Continue'),
        ),
      ],
    );
  }
}

class _ReasonPage extends StatelessWidget {
  const _ReasonPage({
    required this.selected,
    required this.detailController,
    required this.onSelected,
    required this.onNext,
  });

  final ReductionReason selected;
  final TextEditingController detailController;
  final ValueChanged<ReductionReason> onSelected;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return _Page(
      children: [
        const SizedBox(height: AppSpacing.xl),
        const _Title('What do you want the time for?'),
        const SizedBox(height: AppSpacing.md),
        const _Body(
          'We will put this in front of you on the days you are drifting. It '
          'works better than a number does.',
        ),
        const SizedBox(height: AppSpacing.lg),
        for (final reason in ReductionReason.values)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => onSelected(reason),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: selected == reason
                        ? AppColors.primary
                        : context.colorScheme.onSurface.withValues(alpha: 0.12),
                    width: selected == reason ? 2 : 1,
                  ),
                  color: selected == reason
                      ? AppColors.primary.withValues(alpha: 0.06)
                      : null,
                ),
                child: Row(
                  children: [
                    Text(reason.icon, style: const TextStyle(fontSize: 20)),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        reason.label,
                        style: context.textTheme.bodyLarge,
                      ),
                    ),
                    if (selected == reason)
                      const Icon(Icons.check_circle,
                          color: AppColors.primary, size: 20),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: detailController,
          maxLength: 90,
          decoration: const InputDecoration(
            labelText: 'In your own words (optional)',
            hintText: 'e.g. read to my kid at bedtime',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          onPressed: onNext,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
          child: const Text('Continue'),
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
    );
  }
}

class _PlanPage extends StatelessWidget {
  const _PlanPage({
    required this.baseline,
    required this.goalMinutes,
    required this.pace,
    required this.saving,
    required this.onGoalChanged,
    required this.onPaceChanged,
    required this.onFinish,
  });

  final int baseline;
  final int goalMinutes;
  final TaperPace pace;
  final bool saving;
  final ValueChanged<int> onGoalChanged;
  final ValueChanged<TaperPace> onPaceChanged;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final preview = TaperPlan(
      baselineMinutes: baseline,
      goalMinutes: math.min(goalMinutes, baseline),
      pace: pace,
    );

    final firstTarget = preview.targetForStep(1);
    final weeks = preview.estimatedWeeksRemaining;

    return _Page(
      children: [
        const SizedBox(height: AppSpacing.lg),
        const _Title('Where should this end up?'),
        const SizedBox(height: AppSpacing.md),
        Center(
          child: Text(
            AppUtils.formatMinutes(goalMinutes),
            style: context.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.success,
            ),
          ),
        ),
        Slider(
          value: goalMinutes.toDouble().clamp(30, 480),
          min: 30,
          max: 480,
          divisions: 30,
          onChanged: (v) => onGoalChanged(v.round()),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'How fast?',
          style: context.textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: AppSpacing.sm),
        RadioGroup<TaperPace>(
          groupValue: pace,
          onChanged: (v) => v == null ? null : onPaceChanged(v),
          child: Column(
            children: [
              for (final option in TaperPace.values)
                RadioListTile<TaperPace>(
                  value: option,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${option.label} — ${option.percentPerWeek}% a week',
                  ),
                  subtitle: Text(option.description),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Card(
          color: AppColors.primary.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'What that looks like',
                  style: context.textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  firstTarget == null
                      ? 'Your first target arrives once we have measured you.'
                      : 'Week one asks for '
                          '${AppUtils.formatMinutes(firstTarget)} a day — '
                          '${AppUtils.formatMinutes(baseline - firstTarget)} '
                          'less than you do now. Reaching '
                          '${AppUtils.formatMinutes(math.min(goalMinutes, baseline))} '
                          'takes about $weeks weeks.',
                  style: context.textTheme.bodySmall?.copyWith(height: 1.45),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          onPressed: saving ? null : onFinish,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
          child: saving
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Start'),
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
    );
  }
}
