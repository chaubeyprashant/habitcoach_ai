/// Global constants for Taper.
class AppConstants {
  AppConstants._();

  static const String appName = 'Taper';
  static const String appTagline = 'Cut your screen time, one week at a time.';
  static const String appVersion = '2.0.0';
  static const String supportEmail = 'habitcoach.ai.support@gmail.com';

  /// One-line pitch reused on the splash, the store listing, and onboarding.
  /// Keeping a single copy of it stops the promise drifting between surfaces.
  static const String appPitch =
      'Most people reach for 5+ hours a day. Going cold turkey never sticks. '
      'Taper measures what you actually do, then lowers the bar a little every week.';

  // Hive box names. The legacy goal/habit/journal/task boxes are gone; any
  // data left in them from v1 is simply never opened again.
  static const String userBox = 'user_box';
  static const String settingsBox = 'settings_box';
  static const String usageBox = 'usage_box';

  // Taper defaults
  static const int defaultBaselineDays = 7;
  static const int defaultGoalMinutes = 120;
  static const int maxHistoryDays = 180;

  /// How far back UsageStatsManager's event stream stays reliable. Android
  /// keeps roughly a week of raw events, so backfilling further returns
  /// nothing and just slows onboarding down.
  static const int backfillDays = 7;

  // Phone-free session defaults
  static const int defaultSessionMinutes = 25;

  // XP values — every reward here is tied to being off the phone.
  static const int xpUnderTarget = 50;
  static const int xpStreakBonus = 10;
  static const int xpPhoneFreeSession = 30;
  static const int xpWeeklyStepDown = 150;

  // AI
  static const String defaultAiPersonality = 'supportive_coach';
}
