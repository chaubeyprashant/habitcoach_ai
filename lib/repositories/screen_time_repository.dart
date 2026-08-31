import 'dart:math' as math;

import '../core/constants/app_constants.dart';
import '../core/utils/app_logger.dart';
import '../models/screen_time.dart';
import '../services/firebase/user_sync_service.dart';
import '../services/notifications/notification_service.dart';
import '../services/screen_time/taper_service.dart';
import '../services/screen_time/usage_stats_service.dart';
import '../services/storage/hive_service.dart';

/// Single entry point for everything screen-time.
///
/// Reads live numbers from the OS, keeps a local history, runs the weekly
/// taper review, and fires the nudges. The UI never talks to
/// UsageStatsService directly.
class ScreenTimeRepository {
  ScreenTimeRepository({
    HiveService? hive,
    NotificationService? notifications,
    UserSyncService? sync,
    UsageStatsService? usage,
    TaperService? taper,
  })  : _hive = hive ?? HiveService.instance,
        _notifications = notifications ?? NotificationService.instance,
        _sync = sync ?? UserSyncService(),
        _usage = usage ?? UsageStatsService.instance,
        _taper = taper ?? const TaperService();

  final HiveService _hive;
  final NotificationService _notifications;
  final UserSyncService _sync;
  final UsageStatsService _usage;
  final TaperService _taper;

  TaperService get taper => _taper;

  bool get isAutoTrackingSupported => _usage.isSupported;

  Future<bool> hasTrackingPermission() => _usage.hasPermission();

  Future<bool> openTrackingSettings() => _usage.openPermissionSettings();

  // ---------------------------------------------------------------- plan

  TaperPlan getPlan() => _hive.getTaperPlan();

  Future<void> savePlan(TaperPlan plan) async {
    await _hive.saveTaperPlan(plan);
    await _pushSync();
  }

  NudgeSettings getNudgeSettings() => _hive.getNudgeSettings();

  Future<void> saveNudgeSettings(NudgeSettings settings) async {
    await _hive.saveNudgeSettings(settings);
    await _notifications.scheduleDailyRecap(settings);
  }

  List<DayUsage> getHistory() => _hive.getUsageHistory();

  /// Begin the plan. If we already backfilled enough real days we skip the
  /// measuring week entirely and set a target immediately — waiting a week
  /// to see a target is the fastest way to lose someone on day one.
  Future<TaperPlan> startPlan({
    required int estimatedBaselineMinutes,
    required int goalMinutes,
    required TaperPace pace,
  }) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final history = getHistory();
    final measured = history
        .where((d) => d.totalMinutes > 0 && d.source == UsageSource.automatic)
        .toList();

    final hasRealBaseline = measured.length >= TaperService.minBaselineDays;
    final baseline = hasRealBaseline
        ? _taper.averageMinutes(measured)
        : estimatedBaselineMinutes;

    // Guard against a goal that's already met — otherwise the plan is
    // "complete" before it starts and there is nothing to do.
    final safeGoal = baseline <= goalMinutes
        ? math.max(15, (baseline * 0.6).round())
        : goalMinutes;

    var plan = TaperPlan(
      baselineMinutes: math.max(baseline, 1),
      goalMinutes: safeGoal,
      pace: pace,
      startedAt: today,
      currentStep: hasRealBaseline ? 1 : 0,
      lastStepAt: today,
    );

    await _hive.saveTaperPlan(plan);
    await refreshToday();
    await _pushSync();
    return plan;
  }

  Future<TaperPlan> resetPlan() async {
    const plan = TaperPlan();
    await _hive.saveTaperPlan(plan);
    return plan;
  }

  // ------------------------------------------------------------ tracking

  /// Pull today's numbers from the OS and persist them.
  ///
  /// Safe to call often — it's idempotent per day and cheap. Returns the
  /// stored day so callers don't have to re-read.
  Future<DayUsage> refreshToday() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final plan = getPlan();
    final existing = _hive.getDayUsage(today);

    // Never overwrite a manual entry with an automatic zero — that's what a
    // revoked permission looks like, and silently wiping the user's own
    // number is worse than being slightly stale.
    if (!await _usage.hasPermission()) {
      final fallback = existing ??
          DayUsage(
            date: today,
            totalMinutes: 0,
            targetMinutes: plan.currentTarget,
            source: UsageSource.manual,
          );
      await _hive.saveDayUsage(fallback);
      return fallback;
    }

    final apps = await _usage.usageForDay(today);
    final total = apps.fold<int>(0, (sum, a) => sum + a.minutes);

    if (total == 0 && existing != null && existing.source == UsageSource.manual) {
      return existing;
    }

    final day = DayUsage(
      date: today,
      totalMinutes: total,
      apps: apps,
      targetMinutes: plan.currentTarget,
      source: UsageSource.automatic,
    );

    await _hive.saveDayUsage(day);
    await _maybeNudge(day, plan);
    return day;
  }

  /// Import the last few days of real usage from the OS.
  ///
  /// Android keeps roughly a week of raw events, which is exactly enough to
  /// establish a baseline on the spot. Returns how many days landed.
  Future<int> backfillHistory() async {
    if (!await _usage.hasPermission()) return 0;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final imported = <DayUsage>[];

    for (var i = AppConstants.backfillDays; i >= 0; i--) {
      final day = today.subtract(Duration(days: i));
      try {
        final apps = await _usage.usageForDay(day);
        final total = apps.fold<int>(0, (sum, a) => sum + a.minutes);
        if (total <= 0) continue;

        // Don't clobber a day the user already has data for.
        final existing = _hive.getDayUsage(day);
        if (existing != null && existing.source == UsageSource.manual) continue;

        imported.add(
          DayUsage(
            date: day,
            totalMinutes: total,
            apps: apps,
            targetMinutes: existing?.targetMinutes,
            source: UsageSource.automatic,
          ),
        );
      } catch (e, stack) {
        AppLogger.error('ScreenTime', 'Backfill failed for $day', e, stack);
      }
    }

    if (imported.isNotEmpty) {
      await _hive.saveUsageHistory(imported);
      await _pushSync();
    }
    return imported.length;
  }

  /// Estimated daily average from whatever backfill found, or null when
  /// there isn't enough to be honest about.
  int? backfilledBaseline() {
    final measured = getHistory()
        .where((d) => d.totalMinutes > 0 && d.source == UsageSource.automatic)
        .toList();
    if (measured.length < TaperService.minBaselineDays) return null;
    return _taper.averageMinutes(measured);
  }

  /// Manual fallback for iOS and for users who won't grant usage access.
  Future<DayUsage> logManualMinutes(int minutes) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final plan = getPlan();

    final day = DayUsage(
      date: today,
      totalMinutes: math.max(0, minutes),
      apps: const [],
      targetMinutes: plan.currentTarget,
      source: UsageSource.manual,
    );

    await _hive.saveDayUsage(day);
    await _maybeNudge(day, plan);
    await _pushSync();
    return day;
  }

  /// Screen time inside an arbitrary window — used to verify that a
  /// phone-free session was actually phone-free.
  Future<int?> minutesUsedBetween(DateTime start, DateTime end) async {
    if (!await _usage.hasPermission()) return null;
    final apps = await _usage.usageForRange(start, end);
    return apps.fold<int>(0, (sum, a) => sum + a.minutes);
  }

  // -------------------------------------------------------------- review

  /// Run the weekly review if the step is over. Persists the new plan and
  /// backfills the target onto days that were recorded before it existed.
  Future<WeeklyReview> runReviewIfDue() async {
    final plan = getPlan();
    if (!plan.isStarted) {
      return WeeklyReview(outcome: WeeklyOutcome.notDue, plan: plan);
    }

    final review = _taper.review(plan, getHistory());
    if (!review.changed) return review;

    await _hive.saveTaperPlan(review.plan);
    await _applyTargetToUntargetedDays(review.plan);
    await _pushSync();
    return review;
  }

  /// True if the user hasn't been shown the outcome of this review yet.
  bool isReviewUnseen(WeeklyReview review) {
    if (!review.changed) return false;
    final shown = _hive.getLastReviewShownAt();
    final stepAt = review.plan.lastStepAt;
    if (stepAt == null) return true;
    return shown == null || shown.isBefore(stepAt);
  }

  Future<void> markReviewSeen() async {
    await _hive.setLastReviewShownAt(DateTime.now());
  }

  /// Days recorded during the baseline week have no target. Once the first
  /// one exists, stamp it on today only — backdating a target onto days the
  /// user was never told about would invent failures they never had.
  Future<void> _applyTargetToUntargetedDays(TaperPlan plan) async {
    final target = plan.currentTarget;
    if (target == null) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = _hive.getDayUsage(today);
    if (day == null || day.hasTarget) return;
    await _hive.saveDayUsage(day.copyWith(targetMinutes: target));
  }

  // -------------------------------------------------------------- nudges

  Future<void> _maybeNudge(DayUsage day, TaperPlan plan) async {
    final settings = getNudgeSettings();
    final target = day.targetMinutes;
    if (target == null || target <= 0) return;

    final percent = day.totalMinutes / target * 100;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (percent >= 100 && settings.limitReachedEnabled) {
      if (_alreadyNudgedToday('limit', today)) return;
      await _hive.setLastNudgeAt('limit', now);
      await _notifications.showTargetReached(
        usedMinutes: day.totalMinutes,
        targetMinutes: target,
      );
      return;
    }

    if (percent >= settings.warnAtPercent && settings.warnEnabled) {
      if (_alreadyNudgedToday('warn', today)) return;
      await _hive.setLastNudgeAt('warn', now);
      await _notifications.showApproachingTarget(
        usedMinutes: day.totalMinutes,
        targetMinutes: target,
      );
    }
  }

  bool _alreadyNudgedToday(String kind, DateTime today) {
    final last = _hive.getLastNudgeAt(kind);
    if (last == null) return false;
    return DateTime(last.year, last.month, last.day) == today;
  }

  Future<void> _pushSync() async {
    await _sync.syncScreenTime(
      plan: _hive.getTaperPlan(),
      history: _hive.getUsageHistory(),
    );
  }
}
