import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/app_utils.dart';
import '../../models/screen_time.dart';
import '../../services/screen_time/usage_stats_service.dart';

/// The real launcher icon for a package, loaded lazily off the platform
/// channel. Falls back to a coloured initial so the row never collapses.
class AppIcon extends StatelessWidget {
  const AppIcon({super.key, required this.usage, this.size = 40});

  final AppUsage usage;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: FutureBuilder(
        future: UsageStatsService.instance.appIcon(usage.packageName),
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (bytes == null || bytes.isEmpty) {
            return _Fallback(usage: usage, size: size);
          }
          return ClipRRect(
            borderRadius: BorderRadius.circular(size * 0.22),
            child: Image.memory(
              bytes,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => _Fallback(usage: usage, size: size),
            ),
          );
        },
      ),
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({required this.usage, required this.size});

  final AppUsage usage;
  final double size;

  @override
  Widget build(BuildContext context) {
    // Stable per-package colour so an app looks the same every time even
    // without its real icon.
    final hue = (usage.packageName.hashCode.abs() % 360).toDouble();
    final color = HSLColor.fromAHSL(1, hue, 0.45, 0.55).toColor();
    final letter = usage.appName.isNotEmpty
        ? usage.appName.substring(0, 1).toUpperCase()
        : '?';

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(size * 0.22),
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: size * 0.42,
        ),
      ),
    );
  }
}

/// One row in the "where your time went" list.
class AppUsageTile extends StatelessWidget {
  const AppUsageTile({
    super.key,
    required this.usage,
    required this.totalMinutes,
    this.rank,
  });

  final AppUsage usage;
  final int totalMinutes;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    final share = totalMinutes <= 0 ? 0.0 : usage.minutes / totalMinutes;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          AppIcon(usage: usage),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        usage.appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      AppUtils.formatMinutes(usage.minutes),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: share.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor:
                        theme.colorScheme.onSurface.withValues(alpha: 0.08),
                    valueColor: AlwaysStoppedAnimation(
                      rank == 0 ? AppColors.accent : AppColors.primary,
                    ),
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
