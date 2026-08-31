import '../../core/utils/app_logger.dart';
import '../../core/utils/app_utils.dart';
import '../../models/coach.dart';
import '../../models/screen_time.dart';
import '../../models/user_profile.dart';
import '../screen_time/taper_service.dart';
import 'adaptive_ai_provider.dart';
import 'ai_prompts.dart';
import 'ai_provider.dart';

/// The coach.
///
/// Every AI call has a hand-written fallback that uses the same numbers, so
/// the app reads identically with no API key, no network, or a failed
/// request. AI makes the wording better; it is never load-bearing.
class AiService {
  AiService({AiProvider? provider, TaperService? taper})
      : _provider = provider ?? AdaptiveAiProvider(),
        _taper = taper ?? const TaperService();

  final AiProvider _provider;
  final TaperService _taper;

  AiProvider get provider => _provider;

  /// The single line shown on the home screen each day.
  Future<CoachNote> dailyNote({
    required UserProfile profile,
    required TaperPlan plan,
    required DayUsage today,
    required List<DayUsage> history,
    WeeklyReview? review,
  }) async {
    final type = _noteType(plan: plan, today: today, review: review);
    final weekAverage = _taper.rollingAverage(history);
    final previousWeekAverage =
        _taper.rollingAverage(history, days: 7, offset: 7);
    final streak = _taper.currentStreak(history);

    final fallback = _fallbackNote(
      profile: profile,
      plan: plan,
      today: today,
      type: type,
      streak: streak,
      weekAverage: weekAverage,
      previousWeekAverage: previousWeekAverage,
      review: review,
    );

    // A milestone note states a fact the user must read correctly — the new
    // target. Don't let a model paraphrase that one.
    if (type == CoachNoteType.milestone) return fallback;

    try {
      final message = await _provider.complete(
        systemPrompt: AiPrompts.coachSystem(profile.coachTone),
        userPrompt: AiPrompts.dailyNote(
          profile: profile,
          plan: plan,
          today: today,
          weekAverage: weekAverage,
          previousWeekAverage: previousWeekAverage,
          streak: streak,
          topAppSummary: _topAppSummary(today.apps),
        ),
      );

      final cleaned = _clean(message);
      if (cleaned.isEmpty) return fallback;

      return CoachNote(
        message: cleaned,
        type: type,
        createdAt: DateTime.now(),
        isAiGenerated: true,
      );
    } catch (e, stack) {
      AppLogger.warning('AI', 'Daily note failed, using fallback', e, stack);
      return fallback;
    }
  }

  /// One observation about where today's time actually went.
  Future<String> appInsight({
    required List<AppUsage> apps,
    required int totalMinutes,
    required int? targetMinutes,
  }) async {
    final fallback = _fallbackAppInsight(apps, totalMinutes, targetMinutes);
    if (apps.isEmpty) return fallback;

    try {
      final response = await _provider.complete(
        systemPrompt: AiPrompts.appInsightSystem,
        userPrompt: AiPrompts.appInsight(
          apps: apps,
          totalMinutes: totalMinutes,
          targetMinutes: targetMinutes,
        ),
      );
      final cleaned = _clean(response);
      return cleaned.isEmpty ? fallback : cleaned;
    } catch (e, stack) {
      AppLogger.warning('AI', 'App insight failed, using fallback', e, stack);
      return fallback;
    }
  }

  // ── Fallbacks ────────────────────────────────────────────────────────────

  CoachNoteType _noteType({
    required TaperPlan plan,
    required DayUsage today,
    WeeklyReview? review,
  }) {
    if (review != null && review.outcome == WeeklyOutcome.steppedDown) {
      return CoachNoteType.milestone;
    }
    if (review != null && review.outcome == WeeklyOutcome.baselineComplete) {
      return CoachNoteType.milestone;
    }
    if (!today.hasTarget) return CoachNoteType.neutral;
    if (today.percentOfTarget >= 100) return CoachNoteType.warning;
    if (today.percentOfTarget >= 80) return CoachNoteType.insight;
    return CoachNoteType.praise;
  }

  CoachNote _fallbackNote({
    required UserProfile profile,
    required TaperPlan plan,
    required DayUsage today,
    required CoachNoteType type,
    required int streak,
    required int weekAverage,
    required int previousWeekAverage,
    WeeklyReview? review,
  }) {
    final used = AppUtils.formatMinutes(today.totalMinutes);
    final target = today.targetMinutes;

    final message = switch (type) {
      CoachNoteType.milestone => _milestoneMessage(plan, review),
      CoachNoteType.neutral => plan.isMeasuringBaseline
          ? 'Still measuring. ${plan.baselineDaysRemaining} more '
              '${plan.baselineDaysRemaining == 1 ? 'day' : 'days'} '
              'and you get a real target instead of a guess.'
          : 'Tracking today. $used so far.',
      CoachNoteType.warning => target == null
          ? '$used today.'
          : "You're ${AppUtils.formatMinutes(today.minutesOverTarget)} over "
              'target. Tomorrow resets — this is one day, not the plan.',
      CoachNoteType.insight => target == null
          ? '$used today.'
          : '$used used, ${AppUtils.formatMinutes(target - today.totalMinutes)} '
              'left. Worth spending it on purpose.',
      CoachNoteType.praise => _praiseMessage(
          used: used,
          target: target,
          streak: streak,
          weekAverage: weekAverage,
          previousWeekAverage: previousWeekAverage,
          profile: profile,
        ),
    };

    return CoachNote(
      message: message,
      type: type,
      createdAt: DateTime.now(),
    );
  }

  String _milestoneMessage(TaperPlan plan, WeeklyReview? review) {
    if (review?.outcome == WeeklyOutcome.baselineComplete) {
      return 'Baseline set: ${AppUtils.formatMinutes(plan.baselineMinutes)} a '
          'day. Your first target is '
          '${AppUtils.formatMinutes(plan.currentTarget ?? 0)}.';
    }
    final previous = review?.previousTarget;
    final next = review?.newTarget ?? plan.currentTarget;
    if (previous != null && next != null) {
      return 'You held ${AppUtils.formatMinutes(previous)}. '
          'This week the target is ${AppUtils.formatMinutes(next)}.';
    }
    return 'New week, new target: '
        '${AppUtils.formatMinutes(plan.currentTarget ?? 0)}.';
  }

  String _praiseMessage({
    required String used,
    required int? target,
    required int streak,
    required int weekAverage,
    required int previousWeekAverage,
    required UserProfile profile,
  }) {
    if (streak >= 3) {
      return '$streak days under target. $used so far today — '
          'well inside the line.';
    }
    if (previousWeekAverage > 0 && weekAverage < previousWeekAverage) {
      final diff = previousWeekAverage - weekAverage;
      return 'You are averaging ${AppUtils.formatMinutes(diff)} less a day '
          'than last week. $used so far today.';
    }
    if (target != null) {
      return '$used so far, target ${AppUtils.formatMinutes(target)}. '
          'Plenty of room.';
    }
    return '$used so far today.';
  }

  String _fallbackAppInsight(
    List<AppUsage> apps,
    int totalMinutes,
    int? targetMinutes,
  ) {
    if (apps.isEmpty || totalMinutes <= 0) {
      return 'No app data yet today.';
    }

    final top = apps.first;
    final share = (top.minutes / totalMinutes * 100).round();

    if (targetMinutes != null && totalMinutes > targetMinutes) {
      final over = totalMinutes - targetMinutes;
      if (top.minutes >= over) {
        return '${top.appName} alone is '
            '${AppUtils.formatMinutes(top.minutes)}. Cutting it by '
            '${AppUtils.formatMinutes(over)} would have put you under target.';
      }
    }

    return '${top.appName} is $share% of your screen time today — '
        '${AppUtils.formatMinutes(top.minutes)}.';
  }

  String _topAppSummary(List<AppUsage> apps) {
    if (apps.isEmpty) return 'no app data';
    return apps
        .take(3)
        .map((a) => '${a.appName} ${AppUtils.formatMinutes(a.minutes)}')
        .join(', ');
  }

  /// Models like to wrap short answers in quotes or prefix them with a
  /// label. Strip that before it reaches the UI.
  String _clean(String raw) {
    var text = raw.trim();
    if (text.isEmpty) return '';

    text = text.replaceAll(RegExp(r'^["“]|["”]$'), '').trim();
    text = text.replaceFirst(RegExp(r'^(note|message|coach)\s*:\s*', caseSensitive: false), '');

    // Anything long enough to be a paragraph isn't following the brief.
    if (text.length > 220) {
      final firstStop = text.indexOf(RegExp(r'(?<=[.!?])\s'));
      if (firstStop > 0) text = text.substring(0, firstStop).trim();
    }
    return text.trim();
  }
}
