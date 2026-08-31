import 'dart:math' as math;

import 'package:equatable/equatable.dart';

/// Foreground time for a single app over some window.
class AppUsage extends Equatable {
  const AppUsage({
    required this.packageName,
    required this.appName,
    required this.minutes,
  });

  final String packageName;
  final String appName;
  final int minutes;

  Map<String, dynamic> toJson() => {
        'packageName': packageName,
        'appName': appName,
        'minutes': minutes,
      };

  factory AppUsage.fromJson(Map<String, dynamic> json) => AppUsage(
        packageName: json['packageName'] as String? ?? '',
        appName: json['appName'] as String? ?? '',
        minutes: json['minutes'] as int? ?? 0,
      );

  @override
  List<Object?> get props => [packageName, minutes];
}

/// Where a day's number came from. Manual days are shown differently because
/// they're self-reported and shouldn't carry the same weight in the taper.
enum UsageSource {
  automatic('Tracked automatically'),
  manual('Logged by you');

  const UsageSource(this.label);
  final String label;
}

/// One calendar day of screen time.
class DayUsage extends Equatable {
  const DayUsage({
    required this.date,
    required this.totalMinutes,
    this.apps = const [],
    this.targetMinutes,
    this.source = UsageSource.automatic,
  });

  final DateTime date;
  final int totalMinutes;
  final List<AppUsage> apps;

  /// The target in force on this day, snapshotted so history stays honest
  /// when the plan later steps down.
  final int? targetMinutes;
  final UsageSource source;

  bool get hasTarget => targetMinutes != null && targetMinutes! > 0;

  bool get metTarget => hasTarget && totalMinutes <= targetMinutes!;

  int get minutesOverTarget =>
      hasTarget ? math.max(0, totalMinutes - targetMinutes!) : 0;

  double get percentOfTarget {
    if (!hasTarget) return 0;
    return (totalMinutes / targetMinutes! * 100).clamp(0, 999);
  }

  DayUsage copyWith({
    DateTime? date,
    int? totalMinutes,
    List<AppUsage>? apps,
    int? targetMinutes,
    UsageSource? source,
  }) {
    return DayUsage(
      date: date ?? this.date,
      totalMinutes: totalMinutes ?? this.totalMinutes,
      apps: apps ?? this.apps,
      targetMinutes: targetMinutes ?? this.targetMinutes,
      source: source ?? this.source,
    );
  }

  Map<String, dynamic> toJson() => {
        'date': date.toIso8601String(),
        'totalMinutes': totalMinutes,
        'apps': apps.map((a) => a.toJson()).toList(),
        'targetMinutes': targetMinutes,
        'source': source.name,
      };

  factory DayUsage.fromJson(Map<String, dynamic> json) => DayUsage(
        date: DateTime.parse(json['date'] as String),
        totalMinutes: json['totalMinutes'] as int? ?? 0,
        apps: (json['apps'] as List<dynamic>?)
                ?.map((a) => AppUsage.fromJson(Map<String, dynamic>.from(a as Map)))
                .toList() ??
            const [],
        targetMinutes: json['targetMinutes'] as int?,
        source: UsageSource.values.byName(
          json['source'] as String? ?? 'automatic',
        ),
      );

  @override
  List<Object?> get props => [date, totalMinutes, targetMinutes];
}

/// How aggressively the daily target steps down each week.
enum TaperPace {
  gentle('Gentle', 5, 'Barely noticeable week to week. Hardest to quit.'),
  steady('Steady', 10, 'The default. Noticeable but livable.'),
  fast('Fast', 15, 'Aggressive. Higher chance you bounce off it.');

  const TaperPace(this.label, this.percentPerWeek, this.description);

  final String label;
  final int percentPerWeek;
  final String description;
}

/// The reduction plan.
///
/// Step 0 is the baseline week: the app only measures, it sets no target.
/// From step 1 onward the daily target is the baseline reduced by
/// [TaperPace.percentPerWeek] compounded once per completed step, floored at
/// [goalMinutes]. Steps advance only on weeks the user actually held the
/// line, so a bad week repeats rather than piling on a harder target.
class TaperPlan extends Equatable {
  const TaperPlan({
    this.baselineMinutes = 0,
    this.goalMinutes = 120,
    this.pace = TaperPace.steady,
    this.startedAt,
    this.currentStep = 0,
    this.lastStepAt,
    this.holdWeeks = 0,
    this.baselineDays = 7,
  });

  /// Measured average daily minutes before the taper started.
  final int baselineMinutes;

  /// Where the user wants to land.
  final int goalMinutes;

  final TaperPace pace;

  /// When the baseline week began. Null means the plan hasn't started.
  final DateTime? startedAt;

  /// 0 = measuring baseline. 1+ = number of reductions banked.
  final int currentStep;

  /// When the plan last advanced or held. Drives the weekly review.
  final DateTime? lastStepAt;

  /// Weeks the plan repeated instead of stepping down.
  final int holdWeeks;

  final int baselineDays;

  bool get isStarted => startedAt != null;

  bool get isMeasuringBaseline => currentStep == 0;

  /// Days since the plan began, 0 on day one.
  int get daysSinceStart {
    if (startedAt == null) return 0;
    final start = DateTime(startedAt!.year, startedAt!.month, startedAt!.day);
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day).difference(start).inDays;
  }

  int get baselineDaysRemaining => math.max(0, baselineDays - daysSinceStart);

  /// Daily target for a given step. Step 0 has none — you can't fail a week
  /// you were only measuring.
  int? targetForStep(int step) {
    if (step <= 0 || baselineMinutes <= 0) return null;
    final factor = math.pow(1 - pace.percentPerWeek / 100, step).toDouble();
    final raw = (baselineMinutes * factor).round();
    return math.max(goalMinutes, raw);
  }

  int? get currentTarget => targetForStep(currentStep);

  int? get nextTarget => targetForStep(currentStep + 1);

  /// True once the target has been ground all the way down to the goal.
  bool get hasReachedGoal =>
      currentStep > 0 && (currentTarget ?? 0) <= goalMinutes;

  /// Minutes cut from the baseline so far.
  int get minutesReduced {
    final target = currentTarget;
    if (target == null) return 0;
    return math.max(0, baselineMinutes - target);
  }

  /// How far along the baseline -> goal journey the current target sits.
  double get progressPercent {
    final target = currentTarget;
    if (target == null || baselineMinutes <= goalMinutes) return 0;
    final span = baselineMinutes - goalMinutes;
    final done = baselineMinutes - target;
    return (done / span * 100).clamp(0, 100);
  }

  /// Weeks left at the current pace, assuming no more holds.
  ///
  /// Counts forward from step 1 when the plan hasn't started, so the
  /// onboarding preview can quote a real number before there is a baseline
  /// week behind it.
  int get estimatedWeeksRemaining {
    if (baselineMinutes <= 0 || baselineMinutes <= goalMinutes) return 0;
    var step = currentStep < 1 ? 1 : currentStep;
    var weeks = 0;
    while (weeks < 260) {
      final target = targetForStep(step);
      if (target == null || target <= goalMinutes) break;
      step++;
      weeks++;
    }
    return weeks;
  }

  /// The day the current step ends and the weekly review runs.
  DateTime? get nextReviewDate {
    final anchor = lastStepAt ?? startedAt;
    if (anchor == null) return null;
    final base = DateTime(anchor.year, anchor.month, anchor.day);
    return base.add(Duration(days: currentStep == 0 ? baselineDays : 7));
  }

  TaperPlan copyWith({
    int? baselineMinutes,
    int? goalMinutes,
    TaperPace? pace,
    DateTime? startedAt,
    int? currentStep,
    DateTime? lastStepAt,
    int? holdWeeks,
    int? baselineDays,
  }) {
    return TaperPlan(
      baselineMinutes: baselineMinutes ?? this.baselineMinutes,
      goalMinutes: goalMinutes ?? this.goalMinutes,
      pace: pace ?? this.pace,
      startedAt: startedAt ?? this.startedAt,
      currentStep: currentStep ?? this.currentStep,
      lastStepAt: lastStepAt ?? this.lastStepAt,
      holdWeeks: holdWeeks ?? this.holdWeeks,
      baselineDays: baselineDays ?? this.baselineDays,
    );
  }

  Map<String, dynamic> toJson() => {
        'baselineMinutes': baselineMinutes,
        'goalMinutes': goalMinutes,
        'pace': pace.name,
        'startedAt': startedAt?.toIso8601String(),
        'currentStep': currentStep,
        'lastStepAt': lastStepAt?.toIso8601String(),
        'holdWeeks': holdWeeks,
        'baselineDays': baselineDays,
      };

  factory TaperPlan.fromJson(Map<String, dynamic> json) => TaperPlan(
        baselineMinutes: json['baselineMinutes'] as int? ?? 0,
        goalMinutes: json['goalMinutes'] as int? ?? 120,
        pace: TaperPace.values.byName(json['pace'] as String? ?? 'steady'),
        startedAt: json['startedAt'] != null
            ? DateTime.parse(json['startedAt'] as String)
            : null,
        currentStep: json['currentStep'] as int? ?? 0,
        lastStepAt: json['lastStepAt'] != null
            ? DateTime.parse(json['lastStepAt'] as String)
            : null,
        holdWeeks: json['holdWeeks'] as int? ?? 0,
        baselineDays: json['baselineDays'] as int? ?? 7,
      );

  @override
  List<Object?> get props =>
      [baselineMinutes, goalMinutes, pace, startedAt, currentStep, lastStepAt];
}

/// Nudge settings. Deliberately small — every extra toggle is a chance for
/// the user to switch the whole thing off.
class NudgeSettings extends Equatable {
  const NudgeSettings({
    this.warnAtPercent = 80,
    this.warnEnabled = true,
    this.limitReachedEnabled = true,
    this.dailyRecapEnabled = true,
    this.recapHour = 21,
  });

  final int warnAtPercent;
  final bool warnEnabled;
  final bool limitReachedEnabled;
  final bool dailyRecapEnabled;
  final int recapHour;

  NudgeSettings copyWith({
    int? warnAtPercent,
    bool? warnEnabled,
    bool? limitReachedEnabled,
    bool? dailyRecapEnabled,
    int? recapHour,
  }) {
    return NudgeSettings(
      warnAtPercent: warnAtPercent ?? this.warnAtPercent,
      warnEnabled: warnEnabled ?? this.warnEnabled,
      limitReachedEnabled: limitReachedEnabled ?? this.limitReachedEnabled,
      dailyRecapEnabled: dailyRecapEnabled ?? this.dailyRecapEnabled,
      recapHour: recapHour ?? this.recapHour,
    );
  }

  Map<String, dynamic> toJson() => {
        'warnAtPercent': warnAtPercent,
        'warnEnabled': warnEnabled,
        'limitReachedEnabled': limitReachedEnabled,
        'dailyRecapEnabled': dailyRecapEnabled,
        'recapHour': recapHour,
      };

  factory NudgeSettings.fromJson(Map<String, dynamic> json) => NudgeSettings(
        warnAtPercent: json['warnAtPercent'] as int? ?? 80,
        warnEnabled: json['warnEnabled'] as bool? ?? true,
        limitReachedEnabled: json['limitReachedEnabled'] as bool? ?? true,
        dailyRecapEnabled: json['dailyRecapEnabled'] as bool? ?? true,
        recapHour: json['recapHour'] as int? ?? 21,
      );

  @override
  List<Object?> get props => [
        warnAtPercent,
        warnEnabled,
        limitReachedEnabled,
        dailyRecapEnabled,
        recapHour,
      ];
}

/// Outcome of a weekly review, surfaced to the user as "what just happened".
enum WeeklyOutcome { steppedDown, held, baselineComplete, notDue }

class WeeklyReview extends Equatable {
  const WeeklyReview({
    required this.outcome,
    required this.plan,
    this.daysMetTarget = 0,
    this.daysCounted = 0,
    this.previousTarget,
    this.newTarget,
  });

  final WeeklyOutcome outcome;
  final TaperPlan plan;
  final int daysMetTarget;
  final int daysCounted;
  final int? previousTarget;
  final int? newTarget;

  bool get changed => outcome != WeeklyOutcome.notDue;

  @override
  List<Object?> get props => [outcome, daysMetTarget, newTarget];
}
