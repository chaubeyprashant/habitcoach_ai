import 'dart:math' as math;

import '../../models/screen_time.dart';

/// Pure logic for the weekly taper. No I/O — every method takes the plan and
/// the history it needs and hands back a new plan, which makes the whole
/// reduction curve testable without Hive, Firebase, or a device.
class TaperService {
  const TaperService();

  /// A week counts as held if the user was under target on most days.
  /// Four of seven is deliberately forgiving: demanding 7/7 means one bad
  /// Saturday freezes the plan forever and the user quits.
  static const int daysNeededToStepDown = 4;

  /// Minimum days of data before a baseline is trustworthy. Below this we'd
  /// be extrapolating a habit from a single Sunday.
  static const int minBaselineDays = 3;

  /// Average daily minutes across [days], ignoring days with no data.
  int averageMinutes(List<DayUsage> days) {
    if (days.isEmpty) return 0;
    final total = days.fold<int>(0, (sum, d) => sum + d.totalMinutes);
    return (total / days.length).round();
  }

  /// The days belonging to the step that is currently running.
  List<DayUsage> daysInCurrentStep(TaperPlan plan, List<DayUsage> history) {
    final anchor = plan.lastStepAt ?? plan.startedAt;
    if (anchor == null) return const [];
    final from = DateTime(anchor.year, anchor.month, anchor.day);
    return history.where((d) => !d.date.isBefore(from)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  /// Is the current step over?
  bool isReviewDue(TaperPlan plan) {
    if (!plan.isStarted) return false;
    final due = plan.nextReviewDate;
    if (due == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return !today.isBefore(due);
  }

  /// Run the weekly review if it's due.
  ///
  /// Three outcomes:
  ///  - baselineComplete: the measuring week ended, we now know the real
  ///    number and the first target gets set from it.
  ///  - steppedDown: the user held the line, so the target tightens.
  ///  - held: they didn't, so the target repeats. The plan never punishes a
  ///    bad week by making the next one harder.
  WeeklyReview review(TaperPlan plan, List<DayUsage> history) {
    if (!isReviewDue(plan)) {
      return WeeklyReview(outcome: WeeklyOutcome.notDue, plan: plan);
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (plan.isMeasuringBaseline) {
      return _completeBaseline(plan, history, today);
    }

    final stepDays = daysInCurrentStep(plan, history);
    final target = plan.currentTarget;
    final counted = stepDays.where((d) => d.hasTarget).toList();
    final met = counted.where((d) => d.metTarget).length;

    // Not enough data to judge (permission revoked, phone off, fresh
    // install restoring). Hold rather than guess.
    if (counted.length < minBaselineDays) {
      return WeeklyReview(
        outcome: WeeklyOutcome.held,
        plan: plan.copyWith(lastStepAt: today, holdWeeks: plan.holdWeeks + 1),
        daysMetTarget: met,
        daysCounted: counted.length,
        previousTarget: target,
        newTarget: target,
      );
    }

    if (met >= daysNeededToStepDown) {
      final advanced = plan.copyWith(
        currentStep: plan.currentStep + 1,
        lastStepAt: today,
      );
      return WeeklyReview(
        outcome: WeeklyOutcome.steppedDown,
        plan: advanced,
        daysMetTarget: met,
        daysCounted: counted.length,
        previousTarget: target,
        newTarget: advanced.currentTarget,
      );
    }

    return WeeklyReview(
      outcome: WeeklyOutcome.held,
      plan: plan.copyWith(lastStepAt: today, holdWeeks: plan.holdWeeks + 1),
      daysMetTarget: met,
      daysCounted: counted.length,
      previousTarget: target,
      newTarget: target,
    );
  }

  WeeklyReview _completeBaseline(
    TaperPlan plan,
    List<DayUsage> history,
    DateTime today,
  ) {
    final measured = daysInCurrentStep(plan, history)
        .where((d) => d.totalMinutes > 0)
        .toList();

    // Fall back to whatever estimate onboarding captured if the week
    // produced nothing usable.
    final baseline = measured.length >= minBaselineDays
        ? averageMinutes(measured)
        : plan.baselineMinutes;

    // A baseline at or under the goal means they picked a goal they already
    // meet. Give them something to actually work toward rather than a plan
    // that's finished on day one.
    final rescuedGoal =
        math.min(plan.goalMinutes, math.max(15, (baseline * 0.4).round()));

    final started = plan.copyWith(
      baselineMinutes: math.max(baseline, 1),
      goalMinutes: baseline <= plan.goalMinutes ? rescuedGoal : plan.goalMinutes,
      currentStep: 1,
      lastStepAt: today,
    );

    return WeeklyReview(
      outcome: WeeklyOutcome.baselineComplete,
      plan: started,
      daysMetTarget: 0,
      daysCounted: measured.length,
      previousTarget: null,
      newTarget: started.currentTarget,
    );
  }

  /// Days in a row, counting back from the most recent day, where the user
  /// came in under target. The headline number on the home screen.
  int currentStreak(List<DayUsage> history) {
    final sorted = history.where((d) => d.hasTarget).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    if (sorted.isEmpty) return 0;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    var streak = 0;
    for (final day in sorted) {
      final d = DateTime(day.date.year, day.date.month, day.date.day);
      // Today is still in progress — being under target right now isn't a
      // win yet, but it shouldn't break the streak either.
      if (d == today) {
        if (day.metTarget) streak++;
        continue;
      }
      if (!day.metTarget) break;
      streak++;
    }
    return streak;
  }

  int longestStreak(List<DayUsage> history) {
    final sorted = history.where((d) => d.hasTarget).toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    var best = 0;
    var run = 0;
    for (final day in sorted) {
      if (day.metTarget) {
        run++;
        best = math.max(best, run);
      } else {
        run = 0;
      }
    }
    return best;
  }

  /// Minutes saved against the baseline across all tracked days. This is the
  /// number that makes the whole thing feel worth it.
  int totalMinutesSaved(TaperPlan plan, List<DayUsage> history) {
    if (plan.baselineMinutes <= 0) return 0;
    var saved = 0;
    for (final day in history) {
      if (day.totalMinutes <= 0) continue;
      final diff = plan.baselineMinutes - day.totalMinutes;
      if (diff > 0) saved += diff;
    }
    return saved;
  }

  /// Trailing average over a window, for "this week vs last week".
  int rollingAverage(List<DayUsage> history, {int days = 7, int offset = 0}) {
    final sorted = history.toList()..sort((a, b) => b.date.compareTo(a.date));
    final window = sorted.skip(offset).take(days).toList();
    return averageMinutes(window);
  }
}
