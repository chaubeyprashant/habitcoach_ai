import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/constants/app_constants.dart';
import '../../models/gamification.dart';
import '../../models/screen_time.dart';
import '../../models/session.dart';
import '../../models/user_profile.dart';

/// Hive-backed local storage.
///
/// Local is the source of truth: the app must work fully offline and only
/// syncs to Firestore opportunistically.
class HiveService {
  HiveService._();
  static final HiveService instance = HiveService._();

  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) {
      return;
    }
    await Hive.initFlutter();

    try {
      await Future.wait([
        Hive.openBox(AppConstants.userBox),
        Hive.openBox(AppConstants.settingsBox),
        Hive.openBox(AppConstants.usageBox),
      ]);
    } catch (e, stack) {
      debugPrint('Error opening Hive boxes: $e');
      debugPrint(stack.toString());
    }
    _initialized = true;
  }

  Box get _userBox => Hive.box(AppConstants.userBox);
  Box get _settingsBox => Hive.box(AppConstants.settingsBox);
  Box get _usageBox => Hive.box(AppConstants.usageBox);

  // User profile
  Future<void> saveUserProfile(UserProfile profile) async {
    await _userBox.put('profile', jsonEncode(profile.toJson()));
  }

  UserProfile? getUserProfile() {
    final data = _userBox.get('profile') as String?;
    if (data == null) return null;
    try {
      return UserProfile.fromJson(jsonDecode(data) as Map<String, dynamic>);
    } catch (e) {
      // A v1 profile that can't be parsed shouldn't wedge the app on launch.
      debugPrint('Discarding unreadable profile: $e');
      return null;
    }
  }

  // Taper plan
  Future<void> saveTaperPlan(TaperPlan plan) async {
    await _usageBox.put('taper_plan', jsonEncode(plan.toJson()));
  }

  TaperPlan getTaperPlan() {
    final data = _usageBox.get('taper_plan') as String?;
    if (data == null) return const TaperPlan();
    try {
      return TaperPlan.fromJson(jsonDecode(data) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('Discarding unreadable taper plan: $e');
      return const TaperPlan();
    }
  }

  // Daily usage history, keyed by yyyy-MM-dd so writes are idempotent.
  Future<void> saveDayUsage(DayUsage day) async {
    await _usageBox.put(_dayKey(day.date), jsonEncode(day.toJson()));
  }

  Future<void> saveUsageHistory(List<DayUsage> days) async {
    await _usageBox.putAll({
      for (final day in days) _dayKey(day.date): jsonEncode(day.toJson()),
    });
  }

  DayUsage? getDayUsage(DateTime date) {
    final data = _usageBox.get(_dayKey(date)) as String?;
    if (data == null) return null;
    try {
      return DayUsage.fromJson(jsonDecode(data) as Map<String, dynamic>);
    } catch (e) {
      return null;
    }
  }

  List<DayUsage> getUsageHistory() {
    final days = <DayUsage>[];
    for (final key in _usageBox.keys) {
      if (key is! String || !key.startsWith('day_')) continue;
      final data = _usageBox.get(key) as String?;
      if (data == null) continue;
      try {
        days.add(DayUsage.fromJson(jsonDecode(data) as Map<String, dynamic>));
      } catch (e) {
        continue;
      }
    }
    days.sort((a, b) => a.date.compareTo(b.date));
    return days;
  }

  /// Drops days older than [AppConstants.maxHistoryDays] so the box doesn't
  /// grow without bound on a phone the user keeps for years.
  Future<void> pruneHistory() async {
    final cutoff = DateTime.now().subtract(
      const Duration(days: AppConstants.maxHistoryDays),
    );
    final stale = <String>[];
    for (final key in _usageBox.keys) {
      if (key is! String || !key.startsWith('day_')) continue;
      final data = _usageBox.get(key) as String?;
      if (data == null) continue;
      try {
        final day = DayUsage.fromJson(jsonDecode(data) as Map<String, dynamic>);
        if (day.date.isBefore(cutoff)) stale.add(key);
      } catch (e) {
        stale.add(key);
      }
    }
    if (stale.isNotEmpty) await _usageBox.deleteAll(stale);
  }

  String _dayKey(DateTime date) =>
      'day_${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  // Nudge settings
  Future<void> saveNudgeSettings(NudgeSettings settings) async {
    await _settingsBox.put('nudge_settings', jsonEncode(settings.toJson()));
  }

  NudgeSettings getNudgeSettings() {
    final data = _settingsBox.get('nudge_settings') as String?;
    if (data == null) return const NudgeSettings();
    try {
      return NudgeSettings.fromJson(jsonDecode(data) as Map<String, dynamic>);
    } catch (e) {
      return const NudgeSettings();
    }
  }

  // Phone-free sessions
  Future<void> savePhoneFreeSessions(List<PhoneFreeSession> sessions) async {
    await _settingsBox.put(
      'phone_free_sessions',
      jsonEncode(sessions.map((s) => s.toJson()).toList()),
    );
  }

  List<PhoneFreeSession> getPhoneFreeSessions() {
    final data = _settingsBox.get('phone_free_sessions') as String?;
    if (data == null) return [];
    try {
      final list = jsonDecode(data) as List<dynamic>;
      return list
          .map((s) => PhoneFreeSession.fromJson(Map<String, dynamic>.from(s as Map)))
          .toList();
    } catch (e) {
      return [];
    }
  }

  // Gamification
  Future<void> saveGamificationStats(GamificationStats stats) async {
    await _settingsBox.put('gamification_stats', jsonEncode(stats.toJson()));
  }

  GamificationStats getGamificationStats() {
    final data = _settingsBox.get('gamification_stats') as String?;
    if (data == null) return const GamificationStats();
    try {
      return GamificationStats.fromJson(
        jsonDecode(data) as Map<String, dynamic>,
      );
    } catch (e) {
      return const GamificationStats();
    }
  }

  /// Last weekly review the user was actually shown, so the step-down
  /// celebration fires once rather than on every app open.
  DateTime? getLastReviewShownAt() {
    final data = _settingsBox.get('last_review_shown') as String?;
    if (data == null) return null;
    return DateTime.tryParse(data);
  }

  Future<void> setLastReviewShownAt(DateTime at) async {
    await _settingsBox.put('last_review_shown', at.toIso8601String());
  }

  /// Last time a given nudge fired, so a warning at 80% doesn't re-fire on
  /// every refresh for the rest of the day.
  DateTime? getLastNudgeAt(String kind) {
    final data = _settingsBox.get('nudge_at_$kind') as String?;
    if (data == null) return null;
    return DateTime.tryParse(data);
  }

  Future<void> setLastNudgeAt(String kind, DateTime at) async {
    await _settingsBox.put('nudge_at_$kind', at.toIso8601String());
  }

  Future<void> clearAll() async {
    await Future.wait([
      _userBox.clear(),
      _settingsBox.clear(),
      _usageBox.clear(),
    ]);
  }
}
