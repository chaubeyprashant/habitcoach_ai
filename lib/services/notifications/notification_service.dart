import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../models/screen_time.dart';
import '../../core/utils/app_utils.dart';

/// Local notifications: the target nudges and the evening recap.
///
/// Deliberately quiet. An app about using your phone less should not be a
/// major source of reasons to pick your phone up.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const _nudgeChannelId = 'screen_time_nudges';
  static const _recapChannelId = 'daily_recap';
  static const _sessionChannelId = 'phone_free_sessions';

  static const _recapNotificationId = 9001;
  static const _sessionNotificationId = 9002;

  Future<void> init() async {
    if (_initialized) return;

    tz.initializeTimeZones();

    const androidSettings =
        AndroidInitializationSettings('@mipmap/launcher_icon');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    await _plugin.initialize(
      const InitializationSettings(android: androidSettings, iOS: iosSettings),
    );

    // Channel creation and permission prompts fail on some OEM builds and in
    // Play's automated test environment. Guard them so the app still starts.
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();

      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _nudgeChannelId,
          'Screen time nudges',
          description: 'Tells you when you are close to, or over, your target',
          importance: Importance.high,
        ),
      );

      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _recapChannelId,
          'Daily recap',
          description: 'One summary each evening of how the day went',
          importance: Importance.defaultImportance,
        ),
      );

      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _sessionChannelId,
          'Phone-free sessions',
          description: 'Tells you when a phone-free session is over',
          importance: Importance.high,
        ),
      );
    } catch (e) {
      debugPrint('Notification channel setup failed: $e');
    }

    _initialized = true;
  }

  NotificationDetails _details(String channelId, String channelName) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(),
      );

  Future<void> _show(
    int id,
    String title,
    String body,
    String channelId,
    String channelName,
  ) async {
    try {
      await _plugin.show(id, title, body, _details(channelId, channelName));
    } catch (e) {
      debugPrint('Failed to show notification: $e');
    }
  }

  /// Fired once, when the user crosses their warning threshold.
  Future<void> showApproachingTarget({
    required int usedMinutes,
    required int targetMinutes,
  }) async {
    final left = targetMinutes - usedMinutes;
    await _show(
      9010,
      'Getting close',
      "${AppUtils.formatMinutes(usedMinutes)} used. "
          "${AppUtils.formatMinutes(left)} left before you hit today's target.",
      _nudgeChannelId,
      'Screen time nudges',
    );
  }

  /// Fired once, when the day's target is passed.
  Future<void> showTargetReached({
    required int usedMinutes,
    required int targetMinutes,
  }) async {
    await _show(
      9011,
      "That's today's target",
      "${AppUtils.formatMinutes(usedMinutes)} of "
          "${AppUtils.formatMinutes(targetMinutes)}. "
          'Anything from here is borrowed against tomorrow.',
      _nudgeChannelId,
      'Screen time nudges',
    );
  }

  Future<void> showSessionComplete({
    required int minutes,
    required bool stayedOff,
  }) async {
    await _show(
      _sessionNotificationId,
      stayedOff ? 'Session complete' : 'Session over',
      stayedOff
          ? '$minutes phone-free minutes, verified. Nicely done.'
          : "$minutes minutes done, but the phone came out. Still counts as trying.",
      _sessionChannelId,
      'Phone-free sessions',
    );
  }

  Future<void> showWeeklyStepDown({
    required int previousTarget,
    required int newTarget,
  }) async {
    await _show(
      9012,
      'New week, lower target',
      'You held ${AppUtils.formatMinutes(previousTarget)}. '
          'This week it is ${AppUtils.formatMinutes(newTarget)}.',
      _recapChannelId,
      'Daily recap',
    );
  }

  /// A single repeating evening notification. Rescheduled whenever settings
  /// change so there's never more than one live.
  Future<void> scheduleDailyRecap(NudgeSettings settings) async {
    try {
      await _plugin.cancel(_recapNotificationId);
      if (!settings.dailyRecapEnabled) return;

      final now = tz.TZDateTime.now(tz.local);
      var when = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        settings.recapHour,
      );
      if (!when.isAfter(now)) {
        when = when.add(const Duration(days: 1));
      }

      await _plugin.zonedSchedule(
        _recapNotificationId,
        'How did today go?',
        'Open Taper to see where your hours went.',
        when,
        _details(_recapChannelId, 'Daily recap'),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (e) {
      debugPrint('Failed to schedule daily recap: $e');
    }
  }

  Future<void> cancelAll() async {
    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('Failed to cancel notifications: $e');
    }
  }
}
