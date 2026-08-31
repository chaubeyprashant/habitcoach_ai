import 'dart:io';

import 'package:flutter/services.dart';

import '../../core/utils/app_logger.dart';
import '../../models/screen_time.dart';

/// Bridge to Android's UsageStatsManager.
///
/// Android is the only platform with a public per-app usage API. On iOS,
/// Screen Time data is sealed behind the FamilyControls entitlement and is
/// not readable by a normal app, so every method here degrades to
/// "unsupported" and the UI falls back to manual logging.
class UsageStatsService {
  UsageStatsService._();
  static final UsageStatsService instance = UsageStatsService._();

  static const _channel = MethodChannel('io.habitcoach.ai/usage_stats');

  /// Packages that are "the phone working", not "you on your phone".
  /// Counting these makes every total look inflated and untrustworthy.
  static const _excludedPackages = {
    'com.android.systemui',
    'com.android.settings',
    'com.google.android.inputmethod.latin',
    'com.android.inputmethod.latin',
    'com.samsung.android.honeyboard',
    'com.google.android.apps.nexuslauncher',
    'com.android.launcher',
    'com.android.launcher3',
    'com.sec.android.app.launcher',
    'com.miui.home',
    'com.google.android.permissioncontroller',
    'com.android.permissioncontroller',
    'com.android.packageinstaller',
  };

  bool get isSupported => Platform.isAndroid;

  final Map<String, Uint8List?> _iconCache = {};

  Future<bool> hasPermission() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('hasPermission') ?? false;
    } on PlatformException catch (e) {
      AppLogger.error('UsageStats', 'hasPermission failed', e);
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Sends the user to Settings > Usage access. There is no in-app dialog for
  /// this permission — the user has to flip the switch themselves, so the
  /// caller should re-check [hasPermission] when the app resumes.
  Future<bool> openPermissionSettings() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('openPermissionSettings') ?? false;
    } on PlatformException catch (e) {
      AppLogger.error('UsageStats', 'openPermissionSettings failed', e);
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Per-app foreground time between [start] and [end].
  ///
  /// Returns an empty list when unsupported or ungranted — callers treat that
  /// the same as "no data yet" rather than as an error state.
  Future<List<AppUsage>> usageForRange(DateTime start, DateTime end) async {
    if (!isSupported) return const [];

    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'usageForRange',
        {
          'startMillis': start.millisecondsSinceEpoch,
          'endMillis': end.millisecondsSinceEpoch,
        },
      );
      if (raw == null) return const [];

      final result = <AppUsage>[];
      for (final entry in raw) {
        final map = Map<String, dynamic>.from(entry as Map);
        final package = map['packageName'] as String? ?? '';
        if (package.isEmpty || _excludedPackages.contains(package)) continue;

        // System apps without a launcher icon are background services the
        // user never chose to open. Keep updated system apps (a stock
        // browser or dialer is still screen time).
        final isSystem = map['isSystemApp'] as bool? ?? false;
        final isLaunchable = map['isLaunchable'] as bool? ?? false;
        if (isSystem && !isLaunchable) continue;

        final millis = (map['milliseconds'] as num?)?.toInt() ?? 0;
        final minutes = millis ~/ 60000;
        if (minutes < 1) continue;

        result.add(
          AppUsage(
            packageName: package,
            appName: map['appName'] as String? ?? package,
            minutes: minutes,
          ),
        );
      }

      result.sort((a, b) => b.minutes.compareTo(a.minutes));
      return result;
    } on PlatformException catch (e) {
      AppLogger.error('UsageStats', 'usageForRange failed', e);
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  /// Total foreground minutes for the calendar day containing [day].
  Future<int> totalMinutesForDay(DateTime day) async {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    final usage = await usageForRange(start, end);
    return usage.fold<int>(0, (sum, a) => sum + a.minutes);
  }

  Future<List<AppUsage>> usageForDay(DateTime day) {
    final start = DateTime(day.year, day.month, day.day);
    return usageForRange(start, start.add(const Duration(days: 1)));
  }

  /// App icon as PNG bytes. Cached — icons never change while the app runs.
  Future<Uint8List?> appIcon(String packageName, {int size = 96}) async {
    if (!isSupported) return null;
    if (_iconCache.containsKey(packageName)) return _iconCache[packageName];

    try {
      final bytes = await _channel.invokeMethod<Uint8List>(
        'appIcon',
        {'packageName': packageName, 'size': size},
      );
      _iconCache[packageName] = bytes;
      return bytes;
    } on PlatformException {
      _iconCache[packageName] = null;
      return null;
    } on MissingPluginException {
      _iconCache[packageName] = null;
      return null;
    }
  }
}
