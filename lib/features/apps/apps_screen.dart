import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/app_utils.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/app_usage_tile.dart';

/// The full app breakdown for today. This is the screen that changes minds —
/// nobody guesses their own top app correctly.
class AppsScreen extends ConsumerWidget {
  const AppsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stateAsync = ref.watch(screenTimeProvider);
    final insightAsync = ref.watch(appInsightProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Where your time went')),
      body: stateAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (state) {
          final apps = state.today.apps;

          if (apps.isEmpty) {
            return Center(
              child: Padding(
                padding: AppSpacing.pagePadding,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.apps_outlined, size: 44),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      state.hasPermission
                          ? 'Nothing tracked yet today'
                          : 'Per-app data needs usage access',
                      style: context.textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      state.hasPermission
                          ? 'Check back after you have used your phone a while.'
                          : 'Turn on tracking to see which apps take your hours.',
                      textAlign: TextAlign.center,
                      style: context.textTheme.bodySmall,
                    ),
                    if (!state.hasPermission) ...[
                      const SizedBox(height: AppSpacing.lg),
                      FilledButton(
                        onPressed: () => ref
                            .read(screenTimeRepositoryProvider)
                            .openTrackingSettings(),
                        child: const Text('Turn on tracking'),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }

          return ListView(
            padding: AppSpacing.pagePadding,
            children: [
              Card(
                color: AppColors.primary.withValues(alpha: 0.08),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.lightbulb_outline,
                          color: AppColors.primary, size: 20),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: insightAsync.when(
                          loading: () => const SizedBox(
                            height: 20,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                          ),
                          error: (_, __) => const SizedBox.shrink(),
                          data: (insight) => Text(
                            insight,
                            style: context.textTheme.bodyMedium
                                ?.copyWith(height: 1.4),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Text(
                    AppUtils.formatMinutes(state.usedMinutes),
                    style: context.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'across ${apps.length} apps today',
                    style: context.textTheme.bodySmall?.copyWith(
                      color:
                          context.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              for (var i = 0; i < apps.length; i++)
                AppUsageTile(
                  usage: apps[i],
                  totalMinutes: state.usedMinutes,
                  rank: i,
                ),
              const SizedBox(height: AppSpacing.xl),
            ],
          );
        },
      ),
    );
  }
}
