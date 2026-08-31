import '../../core/constants/app_constants.dart';
import '../../core/utils/app_utils.dart';
import '../../models/gamification.dart';
import '../../models/screen_time.dart';
import '../../models/session.dart';
import '../../models/user_profile.dart';
import '../screen_time/taper_service.dart';
import '../storage/hive_service.dart';

/// XP, streaks, and achievements — all of them tied to being off the phone.
///
/// Nothing here rewards opening the app. The only ways to earn are ending a
/// day under target, finishing a verified phone-free session, and holding a
/// week well enough to earn a lower target.
class GamificationService {
  GamificationService({HiveService? hive})
      : _hive = hive ?? HiveService.instance;

  final HiveService _hive;

  static const achievements = <AchievementDefinition>[
    AchievementDefinition(
      id: 'first_day',
      title: 'Day One',
      description: 'Finish a day under your target',
      icon: '🌱',
      xpReward: 50,
    ),
    AchievementDefinition(
      id: 'streak_3',
      title: 'Three in a Row',
      description: 'Three straight days under target',
      icon: '🔥',
      xpReward: 75,
    ),
    AchievementDefinition(
      id: 'streak_7',
      title: 'A Full Week',
      description: 'Seven straight days under target',
      icon: '🗓️',
      xpReward: 150,
    ),
    AchievementDefinition(
      id: 'streak_30',
      title: 'A Whole Month',
      description: 'Thirty straight days under target',
      icon: '👑',
      xpReward: 500,
    ),
    AchievementDefinition(
      id: 'first_step_down',
      title: 'First Step Down',
      description: 'Earn your first lower weekly target',
      icon: '📉',
      xpReward: 150,
    ),
    AchievementDefinition(
      id: 'step_down_5',
      title: 'Five Steps Down',
      description: 'Earn five lower targets',
      icon: '🪜',
      xpReward: 400,
    ),
    AchievementDefinition(
      id: 'hour_saved',
      title: 'An Hour Back',
      description: 'Save an hour against your baseline',
      icon: '⏳',
      xpReward: 75,
    ),
    AchievementDefinition(
      id: 'day_saved',
      title: 'A Day Back',
      description: 'Save 24 hours against your baseline',
      icon: '🏆',
      xpReward: 400,
    ),
    AchievementDefinition(
      id: 'session_first',
      title: 'Put It Down',
      description: 'Finish a verified phone-free session',
      icon: '🤝',
      xpReward: 50,
    ),
    AchievementDefinition(
      id: 'session_25',
      title: 'Twenty-Five Sessions',
      description: 'Finish 25 phone-free sessions',
      icon: '🧘',
      xpReward: 300,
    ),
    AchievementDefinition(
      id: 'halfway',
      title: 'Halfway Down',
      description: 'Cut your baseline in half',
      icon: '⚖️',
      xpReward: 350,
    ),
    AchievementDefinition(
      id: 'goal_reached',
      title: 'Target Met',
      description: 'Reach the goal you set on day one',
      icon: '🎯',
      xpReward: 750,
    ),
  ];

  GamificationStats getStats() => _hive.getGamificationStats();

  Future<void> saveStats(GamificationStats stats) =>
      _hive.saveGamificationStats(stats);

  List<Achievement> getAllAchievements() {
    final stats = getStats();
    final now = DateTime.now();
    return achievements
        .map(
          (def) => def.toAchievement(
            unlockedAt:
                stats.unlockedAchievementIds.contains(def.id) ? now : null,
          ),
        )
        .toList();
  }

  /// Settle yesterday.
  ///
  /// The reward for a good day can only be handed out once the day is over,
  /// and the app can't count on running at midnight — so this runs on the
  /// first open of a new day and looks backwards. Guarded by
  /// [GamificationStats.dailyBonusDate] so reopening the app doesn't pay
  /// twice.
  Future<GamificationResult> settleCompletedDays({
    required UserProfile? profile,
    required List<DayUsage> history,
    required TaperPlan plan,
  }) async {
    if (profile == null) return const GamificationResult();

    final today = _dateOnly(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));

    if (_alreadySettled(yesterday)) return const GamificationResult();

    final day = history.cast<DayUsage?>().firstWhere(
          (d) => d != null && _dateOnly(d.date) == yesterday,
          orElse: () => null,
        );

    // Nothing tracked yesterday — mark it settled anyway so we don't
    // re-check on every open for the rest of the day.
    if (day == null || !day.hasTarget) {
      await saveStats(getStats().copyWith(dailyBonusDate: yesterday));
      return const GamificationResult();
    }

    var stats = getStats().copyWith(dailyBonusDate: yesterday);
    final messages = <String>[];
    var updatedProfile = profile;
    var xpEarned = 0;
    var streakUpdated = false;
    var currentStreak = profile.currentStreak;

    if (day.metTarget) {
      xpEarned += AppConstants.xpUnderTarget;
      messages.add('+${AppConstants.xpUnderTarget} XP for yesterday');

      final lastStreak = stats.lastStreakDate != null
          ? _dateOnly(stats.lastStreakDate!)
          : null;

      if (lastStreak != null && lastStreak == yesterday.subtract(const Duration(days: 1))) {
        currentStreak = profile.currentStreak + 1;
        xpEarned += AppConstants.xpStreakBonus;
        messages.add('+${AppConstants.xpStreakBonus} streak bonus');
      } else {
        currentStreak = 1;
      }

      streakUpdated = true;
      stats = stats.copyWith(
        lastStreakDate: yesterday,
        totalCompletions: stats.totalCompletions + 1,
        lastActiveDate: DateTime.now(),
      );
    } else {
      // Over target — the streak resets, but no XP is taken away. Losing
      // progress you already earned is the fastest way to make someone
      // uninstall.
      currentStreak = 0;
      streakUpdated = profile.currentStreak != 0;
    }

    updatedProfile = updatedProfile.copyWith(
      currentStreak: currentStreak,
      longestStreak: currentStreak > profile.longestStreak
          ? currentStreak
          : profile.longestStreak,
    );

    return _award(
      profile: updatedProfile,
      stats: stats,
      xpEarned: xpEarned,
      messages: messages,
      streakUpdated: streakUpdated,
      currentStreak: currentStreak,
      history: history,
      plan: plan,
    );
  }

  bool _alreadySettled(DateTime day) {
    final settled = getStats().dailyBonusDate;
    if (settled == null) return false;
    return !_dateOnly(settled).isBefore(day);
  }

  Future<GamificationResult> processPhoneFreeSession({
    required UserProfile? profile,
    required PhoneFreeSession session,
    required List<PhoneFreeSession> allSessions,
    required List<DayUsage> history,
    required TaperPlan plan,
  }) async {
    if (profile == null || !session.completed) {
      return const GamificationResult();
    }

    final messages = <String>['+${AppConstants.xpPhoneFreeSession} XP'];
    var xpEarned = AppConstants.xpPhoneFreeSession;

    if (session.stayedOff) {
      xpEarned += AppConstants.xpStreakBonus;
      messages.add('+${AppConstants.xpStreakBonus} verified phone-free');
    }

    final stats = getStats().copyWith(lastActiveDate: DateTime.now());

    return _award(
      profile: profile,
      stats: stats,
      xpEarned: xpEarned,
      messages: messages,
      history: history,
      plan: plan,
      sessionCount: allSessions.where((s) => s.completed).length,
    );
  }

  Future<GamificationResult> processStepDown({
    required UserProfile? profile,
    required WeeklyReview review,
    required List<DayUsage> history,
  }) async {
    if (profile == null || review.outcome != WeeklyOutcome.steppedDown) {
      return const GamificationResult();
    }

    return _award(
      profile: profile,
      stats: getStats(),
      xpEarned: AppConstants.xpWeeklyStepDown,
      messages: ['+${AppConstants.xpWeeklyStepDown} XP for a lower target'],
      history: history,
      plan: review.plan,
    );
  }

  /// Applies XP, recomputes level, unlocks whatever is newly earned, and
  /// persists. Every reward path funnels through here so levelling and
  /// achievement checks can't drift apart.
  Future<GamificationResult> _award({
    required UserProfile profile,
    required GamificationStats stats,
    required int xpEarned,
    required List<String> messages,
    required List<DayUsage> history,
    required TaperPlan plan,
    bool streakUpdated = false,
    int currentStreak = 0,
    int sessionCount = 0,
  }) async {
    var workingStats = stats;
    var updatedProfile = profile;
    var totalXp = xpEarned;

    final previousLevel = profile.level;
    var newXp = profile.xp + xpEarned;
    updatedProfile = updatedProfile.copyWith(
      xp: newXp,
      level: AppUtils.levelFromXp(newXp),
    );

    final unlocked = _checkAchievements(
      stats: workingStats,
      profile: updatedProfile,
      history: history,
      plan: plan,
      sessionCount: sessionCount,
    );

    for (final achievement in unlocked) {
      workingStats = workingStats.copyWith(
        unlockedAchievementIds: [
          ...workingStats.unlockedAchievementIds,
          achievement.id,
        ],
      );
      newXp += achievement.xpReward;
      totalXp += achievement.xpReward;
      messages.add('${achievement.icon} ${achievement.title}');
    }

    final newLevel = AppUtils.levelFromXp(newXp);
    final leveledUp = newLevel > previousLevel;
    updatedProfile = updatedProfile.copyWith(xp: newXp, level: newLevel);

    await _hive.saveUserProfile(updatedProfile);
    await saveStats(workingStats);

    if (leveledUp) {
      messages.add('Level $newLevel — ${AppUtils.rankTitle(newLevel)}');
    }

    return GamificationResult(
      xpEarned: totalXp,
      leveledUp: leveledUp,
      newLevel: newLevel,
      newAchievements: unlocked,
      streakUpdated: streakUpdated,
      currentStreak: currentStreak,
      messages: messages,
    );
  }

  List<Achievement> _checkAchievements({
    required GamificationStats stats,
    required UserProfile profile,
    required List<DayUsage> history,
    required TaperPlan plan,
    int sessionCount = 0,
  }) {
    final already = stats.unlockedAchievementIds.toSet();
    const taper = TaperService();

    final saved = taper.totalMinutesSaved(plan, history);
    final daysUnder = history.where((d) => d.metTarget).length;
    final target = plan.currentTarget ?? plan.baselineMinutes;

    final checks = <String, bool>{
      'first_day': daysUnder >= 1,
      'streak_3': profile.currentStreak >= 3,
      'streak_7': profile.currentStreak >= 7,
      'streak_30': profile.currentStreak >= 30,
      'first_step_down': plan.currentStep >= 2,
      'step_down_5': plan.currentStep >= 6,
      'hour_saved': saved >= 60,
      'day_saved': saved >= 60 * 24,
      'session_first': sessionCount >= 1,
      'session_25': sessionCount >= 25,
      'halfway': plan.baselineMinutes > 0 && target <= plan.baselineMinutes / 2,
      'goal_reached': plan.hasReachedGoal && daysUnder >= 3,
    };

    return achievements
        .where((def) => (checks[def.id] ?? false) && !already.contains(def.id))
        .map((def) => def.toAchievement(unlockedAt: DateTime.now()))
        .toList();
  }

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);
}
