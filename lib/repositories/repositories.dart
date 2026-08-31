import 'package:uuid/uuid.dart';

import '../models/session.dart';
import '../models/user_profile.dart';
import '../services/firebase/user_sync_service.dart';
import '../services/storage/hive_service.dart';
import 'screen_time_repository.dart';

/// User profile — Hive cache with Firestore sync.
class UserRepository {
  UserRepository({
    HiveService? hive,
    UserSyncService? sync,
  })  : _hive = hive ?? HiveService.instance,
        _sync = sync ?? UserSyncService();

  final HiveService _hive;
  final UserSyncService _sync;

  Future<UserProfile?> getProfile() async => _hive.getUserProfile();

  Future<void> saveProfile(UserProfile profile) async {
    await _hive.saveUserProfile(profile);
    await _sync.syncProfile(profile);
  }

  Future<bool> isOnboardingComplete() async {
    final profile = await getProfile();
    return profile?.onboardingComplete ?? false;
  }
}

/// Phone-free sessions.
///
/// Sessions are verified after the fact against real usage data, which is
/// what separates this from a plain timer.
class SessionRepository {
  SessionRepository({
    HiveService? hive,
    UserSyncService? sync,
    ScreenTimeRepository? screenTime,
  })  : _hive = hive ?? HiveService.instance,
        _sync = sync ?? UserSyncService(),
        _screenTime = screenTime ?? ScreenTimeRepository();

  final HiveService _hive;
  final UserSyncService _sync;
  final ScreenTimeRepository _screenTime;
  final _uuid = const Uuid();

  List<PhoneFreeSession> getSessions() => _hive.getPhoneFreeSessions();

  List<PhoneFreeSession> getTodaySessions() {
    final now = DateTime.now();
    return getSessions()
        .where((s) =>
            s.startedAt.year == now.year &&
            s.startedAt.month == now.month &&
            s.startedAt.day == now.day)
        .toList();
  }

  PhoneFreeSession start({required int minutes, String? activityTitle}) {
    return PhoneFreeSession(
      id: _uuid.v4(),
      startedAt: DateTime.now(),
      plannedMinutes: minutes,
      activityTitle: activityTitle,
    );
  }

  /// Close out a session and check whether it was actually phone-free.
  ///
  /// [completed] is false when the user bailed early; those are still saved,
  /// because a partial attempt is data and hiding it would flatter the
  /// stats.
  Future<PhoneFreeSession> finish(
    PhoneFreeSession session, {
    required bool completed,
  }) async {
    final endedAt = DateTime.now();

    final minutesOnPhone = await _screenTime.minutesUsedBetween(
      session.startedAt,
      endedAt,
    );

    final finished = session.copyWith(
      endedAt: endedAt,
      completed: completed,
      minutesOnPhoneDuring: minutesOnPhone,
    );

    final sessions = getSessions()
      ..removeWhere((s) => s.id == finished.id)
      ..add(finished);

    // Keep the list bounded; nothing in the UI looks past a few months.
    sessions.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final trimmed = sessions.take(300).toList();

    await _hive.savePhoneFreeSessions(trimmed);
    await _sync.syncPhoneFreeSessions(trimmed);
    return finished;
  }

  int totalPhoneFreeMinutes() {
    return getSessions()
        .where((s) => s.completed)
        .fold<int>(0, (sum, s) => sum + s.actualMinutes);
  }
}
