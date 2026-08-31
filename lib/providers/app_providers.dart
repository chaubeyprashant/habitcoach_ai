import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/coach.dart';
import '../models/gamification.dart';
import '../models/screen_time.dart';
import '../models/session.dart';
import '../models/user_profile.dart';
import '../repositories/repositories.dart';
import '../repositories/screen_time_repository.dart';
import '../services/ai/ai_service.dart';
import '../services/ai/gemini_config.dart';
import '../services/feedback/feedback_service.dart';
import '../services/firebase/firestore_service.dart';
import '../services/firebase/user_sync_service.dart';
import '../services/gamification/gamification_service.dart';
import '../services/screen_time/taper_service.dart';
import '../services/storage/hive_service.dart';

// ── Services ───────────────────────────────────────────────────────────────

final hiveServiceProvider = Provider<HiveService>((ref) => HiveService.instance);

final taperServiceProvider = Provider<TaperService>((ref) => const TaperService());

final aiServiceProvider = Provider<AiService>((ref) => AiService());

final feedbackServiceProvider = Provider<FeedbackService>((ref) {
  return FeedbackService();
});

final firestoreServiceProvider = Provider<FirestoreService>((ref) {
  return FirestoreService();
});

final userSyncServiceProvider = Provider<UserSyncService>((ref) {
  return UserSyncService(
    hive: ref.watch(hiveServiceProvider),
    firestore: ref.watch(firestoreServiceProvider),
  );
});

final gamificationServiceProvider = Provider<GamificationService>((ref) {
  return GamificationService(hive: ref.watch(hiveServiceProvider));
});

final achievementsProvider = Provider<List<Achievement>>((ref) {
  return ref.watch(gamificationServiceProvider).getAllAchievements();
});

final geminiConfiguredProvider = FutureProvider<bool>((ref) async {
  return GeminiConfig.isConfigured;
});

// ── Repositories ───────────────────────────────────────────────────────────

final userRepositoryProvider = Provider<UserRepository>((ref) {
  return UserRepository(
    hive: ref.watch(hiveServiceProvider),
    sync: ref.watch(userSyncServiceProvider),
  );
});

final screenTimeRepositoryProvider = Provider<ScreenTimeRepository>((ref) {
  return ScreenTimeRepository(
    hive: ref.watch(hiveServiceProvider),
    sync: ref.watch(userSyncServiceProvider),
    taper: ref.watch(taperServiceProvider),
  );
});

final sessionRepositoryProvider = Provider<SessionRepository>((ref) {
  return SessionRepository(
    hive: ref.watch(hiveServiceProvider),
    sync: ref.watch(userSyncServiceProvider),
    screenTime: ref.watch(screenTimeRepositoryProvider),
  );
});

// ── User profile ───────────────────────────────────────────────────────────

final userProfileProvider =
    StateNotifierProvider<UserProfileNotifier, AsyncValue<UserProfile?>>((ref) {
  return UserProfileNotifier(ref.watch(userRepositoryProvider));
});

class UserProfileNotifier extends StateNotifier<AsyncValue<UserProfile?>> {
  UserProfileNotifier(this._repo) : super(const AsyncValue.loading()) {
    load();
  }

  final UserRepository _repo;

  Future<void> load() async {
    if (!mounted) return;
    final profile = await _repo.getProfile();
    if (!mounted) return;
    state = AsyncValue.data(profile);
  }

  Future<void> save(UserProfile profile) async {
    await _repo.saveProfile(profile);
    if (!mounted) return;
    state = AsyncValue.data(profile);
  }

  Future<void> completeOnboarding(UserProfile profile) async {
    await save(
      profile.copyWith(
        onboardingComplete: true,
        createdAt: profile.createdAt ?? DateTime.now(),
      ),
    );
  }
}

/// Draft profile built up across onboarding steps.
final onboardingDraftProvider =
    StateNotifierProvider<OnboardingDraftNotifier, UserProfile?>((ref) {
  return OnboardingDraftNotifier();
});

class OnboardingDraftNotifier extends StateNotifier<UserProfile?> {
  OnboardingDraftNotifier() : super(null);

  void update(UserProfile profile) => state = profile;

  void reset() => state = null;
}

// ── Screen time ────────────────────────────────────────────────────────────

/// Everything the home screen needs, resolved in one place so the UI never
/// has to stitch together four separate async values.
class ScreenTimeState {
  const ScreenTimeState({
    required this.plan,
    required this.today,
    required this.history,
    required this.hasPermission,
    required this.isTrackingSupported,
    this.pendingReview,
  });

  final TaperPlan plan;
  final DayUsage today;
  final List<DayUsage> history;
  final bool hasPermission;
  final bool isTrackingSupported;

  /// A step-down or hold the user hasn't been told about yet.
  final WeeklyReview? pendingReview;

  int get usedMinutes => today.totalMinutes;

  int? get targetMinutes => today.targetMinutes;

  bool get hasTarget => today.hasTarget;

  int get remainingMinutes =>
      hasTarget ? (targetMinutes! - usedMinutes).clamp(0, targetMinutes!) : 0;

  /// 0-100 for the ring. Over-target days clamp at 100 and recolour rather
  /// than overflowing the arc.
  double get percentUsed =>
      hasTarget ? (usedMinutes / targetMinutes! * 100).clamp(0, 100) : 0;

  bool get isOverTarget => hasTarget && usedMinutes > targetMinutes!;

  /// True when we can't measure anything and have nothing stored.
  bool get needsSetup => !hasPermission && history.isEmpty;
}

final screenTimeProvider =
    StateNotifierProvider<ScreenTimeNotifier, AsyncValue<ScreenTimeState>>(
        (ref) {
  return ScreenTimeNotifier(
    ref.watch(screenTimeRepositoryProvider),
    ref.watch(gamificationServiceProvider),
    ref.watch(userRepositoryProvider),
  );
});

class ScreenTimeNotifier extends StateNotifier<AsyncValue<ScreenTimeState>> {
  ScreenTimeNotifier(this._repo, this._gamification, this._userRepo)
      : super(const AsyncValue.loading()) {
    load();
  }

  final ScreenTimeRepository _repo;
  final GamificationService _gamification;
  final UserRepository _userRepo;

  /// Rewards produced by the last load, for the UI to show once.
  GamificationResult? lastRewards;

  Future<void> load() async {
    if (!mounted) return;
    try {
      final hasPermission = await _repo.hasTrackingPermission();

      // Order matters: refresh today first so the review sees today's
      // number, then review, then re-read history.
      await _repo.refreshToday();
      final review = await _repo.runReviewIfDue();
      final today = await _repo.refreshToday();

      final plan = _repo.getPlan();
      final history = _repo.getHistory();

      final rewards = await _settleRewards(plan, history, review);

      if (!mounted) return;
      lastRewards = rewards;
      state = AsyncValue.data(
        ScreenTimeState(
          plan: plan,
          today: today,
          history: history,
          hasPermission: hasPermission,
          isTrackingSupported: _repo.isAutoTrackingSupported,
          pendingReview: _repo.isReviewUnseen(review) ? review : null,
        ),
      );
    } catch (e, stack) {
      if (!mounted) return;
      state = AsyncValue.error(e, stack);
    }
  }

  /// Hand out anything earned since the last open: yesterday's result and
  /// the weekly step-down.
  Future<GamificationResult?> _settleRewards(
    TaperPlan plan,
    List<DayUsage> history,
    WeeklyReview review,
  ) async {
    final profile = await _userRepo.getProfile();
    if (profile == null) return null;

    final daily = await _gamification.settleCompletedDays(
      profile: profile,
      history: history,
      plan: plan,
    );

    if (review.outcome != WeeklyOutcome.steppedDown) {
      return daily.hasRewards ? daily : null;
    }

    final refreshed = await _userRepo.getProfile();
    final step = await _gamification.processStepDown(
      profile: refreshed,
      review: review,
      history: history,
    );

    if (!daily.hasRewards) return step.hasRewards ? step : null;
    if (!step.hasRewards) return daily;

    return GamificationResult(
      xpEarned: daily.xpEarned + step.xpEarned,
      leveledUp: daily.leveledUp || step.leveledUp,
      newLevel: step.newLevel > daily.newLevel ? step.newLevel : daily.newLevel,
      newAchievements: [...daily.newAchievements, ...step.newAchievements],
      streakUpdated: daily.streakUpdated,
      currentStreak: daily.currentStreak,
      messages: [...daily.messages, ...step.messages],
    );
  }

  /// Cheap refresh for app-resume: re-reads today's number without rerunning
  /// the weekly review or handing out rewards.
  Future<void> refreshUsageOnly() async {
    if (!mounted) return;
    final current = state.valueOrNull;
    if (current == null) return load();

    final hasPermission = await _repo.hasTrackingPermission();
    final today = await _repo.refreshToday();
    if (!mounted) return;

    state = AsyncValue.data(
      ScreenTimeState(
        plan: current.plan,
        today: today,
        history: _repo.getHistory(),
        hasPermission: hasPermission,
        isTrackingSupported: current.isTrackingSupported,
        pendingReview: current.pendingReview,
      ),
    );
  }

  Future<void> savePlan(TaperPlan plan) async {
    await _repo.savePlan(plan);
    await load();
  }

  Future<void> startPlan({
    required int estimatedBaselineMinutes,
    required int goalMinutes,
    required TaperPace pace,
  }) async {
    await _repo.startPlan(
      estimatedBaselineMinutes: estimatedBaselineMinutes,
      goalMinutes: goalMinutes,
      pace: pace,
    );
    await load();
  }

  Future<void> logManualMinutes(int minutes) async {
    await _repo.logManualMinutes(minutes);
    await load();
  }

  Future<int> backfill() async {
    final imported = await _repo.backfillHistory();
    await load();
    return imported;
  }

  Future<void> dismissReview() async {
    await _repo.markReviewSeen();
    final current = state.valueOrNull;
    if (current == null || !mounted) return;
    state = AsyncValue.data(
      ScreenTimeState(
        plan: current.plan,
        today: current.today,
        history: current.history,
        hasPermission: current.hasPermission,
        isTrackingSupported: current.isTrackingSupported,
      ),
    );
  }

  void clearRewards() => lastRewards = null;
}

/// Live permission check, invalidated when the user comes back from Settings.
final trackingPermissionProvider = FutureProvider<bool>((ref) async {
  return ref.watch(screenTimeRepositoryProvider).hasTrackingPermission();
});

final nudgeSettingsProvider =
    StateNotifierProvider<NudgeSettingsNotifier, NudgeSettings>((ref) {
  return NudgeSettingsNotifier(ref.watch(screenTimeRepositoryProvider));
});

class NudgeSettingsNotifier extends StateNotifier<NudgeSettings> {
  NudgeSettingsNotifier(this._repo) : super(_repo.getNudgeSettings());

  final ScreenTimeRepository _repo;

  Future<void> save(NudgeSettings settings) async {
    state = settings;
    await _repo.saveNudgeSettings(settings);
  }
}

// ── Coach ──────────────────────────────────────────────────────────────────

final coachNoteProvider = FutureProvider<CoachNote>((ref) async {
  final screenTime = ref.watch(screenTimeProvider).valueOrNull;
  final profile = ref.watch(userProfileProvider).valueOrNull;

  if (screenTime == null || profile == null) {
    return CoachNote(
      message: 'Setting things up.',
      type: CoachNoteType.neutral,
      createdAt: DateTime.now(),
    );
  }

  return ref.watch(aiServiceProvider).dailyNote(
        profile: profile,
        plan: screenTime.plan,
        today: screenTime.today,
        history: screenTime.history,
        review: screenTime.pendingReview,
      );
});

final appInsightProvider = FutureProvider<String>((ref) async {
  final screenTime = ref.watch(screenTimeProvider).valueOrNull;
  if (screenTime == null) return '';

  return ref.watch(aiServiceProvider).appInsight(
        apps: screenTime.today.apps,
        totalMinutes: screenTime.today.totalMinutes,
        targetMinutes: screenTime.today.targetMinutes,
      );
});

// ── Phone-free sessions ────────────────────────────────────────────────────

final sessionsProvider =
    StateNotifierProvider<SessionsNotifier, List<PhoneFreeSession>>((ref) {
  return SessionsNotifier(
    ref.watch(sessionRepositoryProvider),
    ref.watch(gamificationServiceProvider),
    ref.watch(userRepositoryProvider),
    ref.watch(screenTimeRepositoryProvider),
  );
});

class SessionsNotifier extends StateNotifier<List<PhoneFreeSession>> {
  SessionsNotifier(this._repo, this._gamification, this._userRepo, this._screenTime)
      : super(_repo.getSessions());

  final SessionRepository _repo;
  final GamificationService _gamification;
  final UserRepository _userRepo;
  final ScreenTimeRepository _screenTime;

  PhoneFreeSession start({required int minutes, String? activityTitle}) {
    return _repo.start(minutes: minutes, activityTitle: activityTitle);
  }

  Future<({PhoneFreeSession session, GamificationResult rewards})> finish(
    PhoneFreeSession session, {
    required bool completed,
  }) async {
    final finished = await _repo.finish(session, completed: completed);
    state = _repo.getSessions();

    if (!completed) {
      return (session: finished, rewards: const GamificationResult());
    }

    final profile = await _userRepo.getProfile();
    final rewards = await _gamification.processPhoneFreeSession(
      profile: profile,
      session: finished,
      allSessions: state,
      history: _screenTime.getHistory(),
      plan: _screenTime.getPlan(),
    );

    return (session: finished, rewards: rewards);
  }

  int get totalMinutes => _repo.totalPhoneFreeMinutes();
}
