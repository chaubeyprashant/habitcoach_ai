import 'package:flutter_test/flutter_test.dart';
import 'package:taper/models/screen_time.dart';
import 'package:taper/services/screen_time/taper_service.dart';

/// Days are built relative to today so the review-due logic (which reads the
/// wall clock) lines up with the fixtures.
DateTime _daysAgo(int days) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day).subtract(Duration(days: days));
}

DayUsage _day(int daysAgo, int minutes, {int? target}) => DayUsage(
      date: _daysAgo(daysAgo),
      totalMinutes: minutes,
      targetMinutes: target,
    );

void main() {
  const taper = TaperService();

  group('TaperPlan targets', () {
    const plan = TaperPlan(
      baselineMinutes: 300,
      goalMinutes: 120,
      pace: TaperPace.steady,
    );

    test('step 0 has no target — the baseline week cannot be failed', () {
      expect(plan.targetForStep(0), isNull);
    });

    test('each step compounds the reduction', () {
      expect(plan.targetForStep(1), 270); // 300 * 0.9
      expect(plan.targetForStep(2), 243); // 300 * 0.81
      expect(plan.targetForStep(3), 219);
    });

    test('targets never go below the goal', () {
      expect(plan.targetForStep(50), 120);
    });

    test('pace changes the slope', () {
      const fast = TaperPlan(
        baselineMinutes: 300,
        goalMinutes: 120,
        pace: TaperPace.fast,
      );
      expect(fast.targetForStep(1), 255); // 300 * 0.85
      expect(
        fast.estimatedWeeksRemaining,
        lessThan(plan.estimatedWeeksRemaining),
      );
    });

    test('a zero baseline yields no target rather than a divide-by-zero', () {
      const empty = TaperPlan(goalMinutes: 120);
      expect(empty.targetForStep(1), isNull);
      expect(empty.progressPercent, 0);
    });
  });

  group('weekly review', () {
    TaperPlan running({int step = 1, int daysIntoWeek = 7}) => TaperPlan(
          baselineMinutes: 300,
          goalMinutes: 120,
          startedAt: _daysAgo(daysIntoWeek + 7),
          currentStep: step,
          lastStepAt: _daysAgo(daysIntoWeek),
        );

    test('is not due mid-week', () {
      final plan = running(daysIntoWeek: 3);
      final review = taper.review(plan, const []);
      expect(review.outcome, WeeklyOutcome.notDue);
      expect(review.changed, isFalse);
    });

    test('steps down when the user met target on 4 of 7 days', () {
      final plan = running();
      final history = [
        for (var i = 6; i >= 0; i--) _day(i, i < 4 ? 250 : 320, target: 270),
      ];

      final review = taper.review(plan, history);

      expect(review.outcome, WeeklyOutcome.steppedDown);
      expect(review.plan.currentStep, 2);
      expect(review.previousTarget, 270);
      expect(review.newTarget, 243);
    });

    test('holds — not tightens — when the user missed the week', () {
      final plan = running();
      final history = [
        for (var i = 6; i >= 0; i--) _day(i, i < 2 ? 250 : 320, target: 270),
      ];

      final review = taper.review(plan, history);

      expect(review.outcome, WeeklyOutcome.held);
      expect(review.plan.currentStep, 1, reason: 'step must not advance');
      expect(review.newTarget, 270, reason: 'target must not get harder');
      expect(review.plan.holdWeeks, 1);
    });

    test('holds when there is too little data to judge', () {
      final plan = running();
      final history = [_day(1, 100, target: 270)];

      final review = taper.review(plan, history);

      expect(review.outcome, WeeklyOutcome.held);
      expect(review.plan.currentStep, 1);
    });

    test('completing the baseline week sets a measured baseline', () {
      final plan = TaperPlan(
        baselineMinutes: 200, // the user's guess
        goalMinutes: 120,
        startedAt: _daysAgo(7),
        lastStepAt: _daysAgo(7),
      );
      final history = [for (var i = 6; i >= 0; i--) _day(i, 400)];

      final review = taper.review(plan, history);

      expect(review.outcome, WeeklyOutcome.baselineComplete);
      expect(
        review.plan.baselineMinutes,
        400,
        reason: 'measurement should override the guess',
      );
      expect(review.plan.currentStep, 1);
      expect(review.newTarget, 360);
    });

    test('a goal already met is rescued into something achievable', () {
      final plan = TaperPlan(
        baselineMinutes: 200,
        goalMinutes: 180,
        startedAt: _daysAgo(7),
        lastStepAt: _daysAgo(7),
      );
      // The user actually averages well under the goal they picked.
      final history = [for (var i = 6; i >= 0; i--) _day(i, 100)];

      final review = taper.review(plan, history);

      expect(review.plan.baselineMinutes, 100);
      expect(
        review.plan.goalMinutes,
        lessThan(100),
        reason: 'goal must sit below the baseline or there is nothing to do',
      );
      expect(review.newTarget, isNotNull);
    });
  });

  group('streaks', () {
    test('counts back from the most recent completed day', () {
      final history = [
        _day(3, 400, target: 270),
        _day(2, 250, target: 270),
        _day(1, 240, target: 270),
      ];
      expect(taper.currentStreak(history), 2);
    });

    test('today being over target does not break an existing streak', () {
      final history = [
        _day(2, 250, target: 270),
        _day(1, 240, target: 270),
        _day(0, 500, target: 270),
      ];
      expect(taper.currentStreak(history), 2);
    });

    test('days without a target are ignored entirely', () {
      final history = [
        _day(2, 900),
        _day(1, 250, target: 270),
      ];
      expect(taper.currentStreak(history), 1);
    });

    test('longestStreak finds the best run anywhere in history', () {
      final history = [
        _day(6, 250, target: 270),
        _day(5, 250, target: 270),
        _day(4, 250, target: 270),
        _day(3, 400, target: 270),
        _day(2, 250, target: 270),
      ];
      expect(taper.longestStreak(history), 3);
    });
  });

  group('savings', () {
    test('sums only days below the baseline', () {
      const plan = TaperPlan(baselineMinutes: 300, goalMinutes: 120);
      final history = [
        _day(2, 240), // 60 saved
        _day(1, 350), // over baseline, contributes nothing
        _day(0, 200), // 100 saved
      ];
      expect(taper.totalMinutesSaved(plan, history), 160);
    });

    test('rollingAverage windows back from the most recent day', () {
      final history = [
        for (var i = 13; i >= 0; i--) _day(i, i < 7 ? 200 : 400),
      ];
      expect(taper.rollingAverage(history), 200);
      expect(taper.rollingAverage(history, days: 7, offset: 7), 400);
    });
  });
}
