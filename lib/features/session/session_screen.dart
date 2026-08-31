import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/app_utils.dart';
import '../../models/session.dart';
import '../../providers/app_providers.dart';
import '../../services/notifications/notification_service.dart';
import '../../shared/widgets/achievements_grid.dart';
import '../../shared/widgets/progress_ring.dart';

/// A committed stretch away from the phone.
///
/// The timer is the boring half. The interesting half is that when it ends
/// we ask the OS how much screen time actually happened during the window,
/// so "phone-free" is a measurement rather than a promise.
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key});

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen> {
  static const _durations = [15, 25, 45, 60, 90];

  int _minutes = AppConstants.defaultSessionMinutes;
  OfflineActivity? _activity;

  PhoneFreeSession? _active;
  Timer? _ticker;
  Duration _elapsed = Duration.zero;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _start() {
    final session = ref.read(sessionsProvider.notifier).start(
          minutes: _minutes,
          activityTitle: _activity?.title,
        );

    setState(() {
      _active = session;
      _elapsed = Duration.zero;
    });

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final elapsed = DateTime.now().difference(session.startedAt);
      setState(() => _elapsed = elapsed);
      if (elapsed.inMinutes >= session.plannedMinutes) {
        _finish(completed: true);
      }
    });
  }

  Future<void> _finish({required bool completed}) async {
    final session = _active;
    if (session == null) return;

    _ticker?.cancel();
    _ticker = null;

    final result = await ref
        .read(sessionsProvider.notifier)
        .finish(session, completed: completed);

    if (!mounted) return;
    setState(() {
      _active = null;
      _elapsed = Duration.zero;
    });

    if (completed) {
      await NotificationService.instance.showSessionComplete(
        minutes: result.session.actualMinutes,
        stayedOff: result.session.stayedOff,
      );
    }

    if (!mounted) return;

    if (completed) {
      await _showOutcome(result.session);
      if (!mounted) return;
      if (result.rewards.hasRewards) {
        showGamificationReward(
          context,
          xpEarned: result.rewards.xpEarned,
          leveledUp: result.rewards.leveledUp,
          newLevel: result.rewards.newLevel,
          achievements: result.rewards.newAchievements,
          messages: result.rewards.messages,
        );
      }
    } else {
      context.showSnackBar('Session ended early. It still counts as data.');
    }

    // The session's own screen time lands in today's total.
    ref.read(screenTimeProvider.notifier).refreshUsageOnly();
  }

  Future<void> _showOutcome(PhoneFreeSession session) {
    final verified = session.isVerified;
    final clean = session.stayedOff;

    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(clean ? 'Clean session' : 'Session done'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${AppUtils.formatMinutes(session.actualMinutes)} away from '
              'your phone.',
              style: context.textTheme.bodyLarge,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              !verified
                  ? 'We could not verify this one — usage access is off, so '
                      'we are taking your word for it.'
                  : clean
                      ? 'Verified: no meaningful screen time during the '
                          'window.'
                      : 'Your phone recorded '
                          '${AppUtils.formatMinutes(session.minutesOnPhoneDuring!)} '
                          'of use during the session. Worth knowing.',
              style: context.textTheme.bodySmall?.copyWith(
                color: context.colorScheme.onSurface.withValues(alpha: 0.75),
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessions = ref.watch(sessionsProvider);
    final todayCount = sessions
        .where((s) =>
            s.completed &&
            s.startedAt.day == DateTime.now().day &&
            s.startedAt.month == DateTime.now().month)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Phone-free'),
        automaticallyImplyLeading: _active == null,
      ),
      body: SafeArea(
        child: _active == null
            ? _setup(todayCount)
            : _running(_active!),
      ),
    );
  }

  Widget _setup(int todayCount) {
    return ListView(
      padding: AppSpacing.pagePadding,
      children: [
        Text(
          'How long?',
          style:
              context.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final d in _durations)
              ChoiceChip(
                label: Text('$d min'),
                selected: _minutes == d,
                onSelected: (_) => setState(() => _minutes = d),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Doing what instead?',
          style:
              context.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        Text(
          'Optional, but a stretch with a plan beats a stretch of willpower.',
          style: context.textTheme.bodySmall?.copyWith(
            color: context.colorScheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final activity in OfflineActivity.suggestions)
              ChoiceChip(
                label: Text('${activity.icon}  ${activity.title}'),
                selected: _activity?.id == activity.id,
                onSelected: (selected) => setState(() {
                  _activity = selected ? activity : null;
                  if (selected) _minutes = activity.minutes;
                }),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _start,
            icon: const Icon(Icons.play_arrow),
            label: Text('Start $_minutes minutes'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
        ),
        if (todayCount > 0) ...[
          const SizedBox(height: AppSpacing.lg),
          Center(
            child: Text(
              '$todayCount session${todayCount == 1 ? '' : 's'} done today',
              style: context.textTheme.bodySmall?.copyWith(
                color: context.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        _RecentSessions(sessions: ref.watch(sessionsProvider)),
      ],
    );
  }

  Widget _running(PhoneFreeSession session) {
    final total = Duration(minutes: session.plannedMinutes);
    final remaining = total - _elapsed;
    final percent = total.inSeconds == 0
        ? 0.0
        : (_elapsed.inSeconds / total.inSeconds * 100).clamp(0.0, 100.0);

    return Padding(
      padding: AppSpacing.pagePadding,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ProgressRing(
            percent: percent,
            size: 220,
            strokeWidth: 12,
            color: AppColors.secondary,
            center: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _format(remaining.isNegative ? Duration.zero : remaining),
                  style: context.textTheme.displaySmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                Text(
                  'remaining',
                  style: context.textTheme.bodySmall?.copyWith(
                    color:
                        context.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          if (session.activityTitle != null)
            Text(
              session.activityTitle!,
              textAlign: TextAlign.center,
              style: context.textTheme.titleMedium,
            ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Now put the phone face down and walk away. We are watching the '
            'clock, not you.',
            textAlign: TextAlign.center,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          TextButton(
            onPressed: () => _finish(completed: false),
            child: const Text('End early'),
          ),
        ],
      ),
    );
  }

  String _format(Duration d) {
    final minutes = d.inMinutes.toString().padLeft(2, '0');
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}

class _RecentSessions extends StatelessWidget {
  const _RecentSessions({required this.sessions});

  final List<PhoneFreeSession> sessions;

  @override
  Widget build(BuildContext context) {
    final recent = sessions.where((s) => s.completed).take(5).toList();
    if (recent.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recent sessions',
              style: context.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final session in recent)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      session.stayedOff
                          ? Icons.verified_outlined
                          : Icons.remove_circle_outline,
                      size: 16,
                      color: session.stayedOff
                          ? AppColors.success
                          : context.colorScheme.onSurface
                              .withValues(alpha: 0.4),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        session.activityTitle ?? 'Phone-free',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.bodySmall,
                      ),
                    ),
                    Text(
                      AppUtils.formatMinutes(session.actualMinutes),
                      style: context.textTheme.bodySmall
                          ?.copyWith(fontWeight: FontWeight.w600),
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
