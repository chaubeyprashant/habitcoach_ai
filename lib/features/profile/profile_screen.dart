import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/constants/route_paths.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/app_utils.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_providers.dart';
import '../../shared/widgets/achievements_grid.dart';
import '../../shared/widgets/progress_ring.dart';
import '../../shared/widgets/xp_progress_bar.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final achievements = ref.watch(achievementsProvider);
    final stateAsync = ref.watch(screenTimeProvider);
    final sessions = ref.watch(sessionsProvider);
    final taper = ref.watch(taperServiceProvider);
    final user = ref.watch(authStateProvider).valueOrNull;

    final state = stateAsync.valueOrNull;
    final saved = state == null
        ? 0
        : taper.totalMinutesSaved(state.plan, state.history);
    final phoneFree = sessions
        .where((s) => s.completed)
        .fold<int>(0, (sum, s) => sum + s.actualMinutes);

    return Scaffold(
      appBar: AppBar(
        title: const Text('You'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(RoutePaths.settings),
          ),
        ],
      ),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                    child: Text(
                      (profile?.displayName?.isNotEmpty == true
                              ? profile!.displayName!.substring(0, 1)
                              : '?')
                          .toUpperCase(),
                      style: context.textTheme.headlineSmall?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    profile?.displayName ?? user?.email ?? 'Signed out',
                    style: context.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  if (profile != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '${profile.reason.icon}  ${profile.motivationLine}',
                      textAlign: TextAlign.center,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: context.colorScheme.onSurface
                            .withValues(alpha: 0.7),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    XpProgressBar(level: profile.level, xp: profile.xp),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          Row(
            children: [
              Expanded(
                child: StatCard(
                  label: 'Current streak',
                  value: '${profile?.currentStreak ?? 0}',
                  subtitle: 'days under target',
                  icon: Icons.local_fire_department_outlined,
                  color: AppColors.streakFire,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: StatCard(
                  label: 'Best streak',
                  value: '${profile?.longestStreak ?? 0}',
                  subtitle: 'days',
                  icon: Icons.emoji_events_outlined,
                  color: AppColors.xpGold,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: StatCard(
                  label: 'Time back',
                  value: AppUtils.formatMinutesLong(saved),
                  subtitle: 'vs your baseline',
                  icon: Icons.hourglass_bottom,
                  color: AppColors.success,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: StatCard(
                  label: 'Phone-free',
                  value: AppUtils.formatMinutesLong(phoneFree),
                  subtitle: 'in sessions',
                  icon: Icons.do_not_disturb_on_outlined,
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.lg),
          Text(
            'Achievements',
            style: context.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppSpacing.sm),
          AchievementsGrid(achievements: achievements),

          const SizedBox(height: AppSpacing.lg),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.settings_outlined),
                  title: const Text('Settings'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(RoutePaths.settings),
                ),
                ListTile(
                  leading: const Icon(Icons.feedback_outlined),
                  title: const Text('Send feedback'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(RoutePaths.feedback),
                ),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('Privacy policy'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(RoutePaths.privacyPolicy),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }
}
