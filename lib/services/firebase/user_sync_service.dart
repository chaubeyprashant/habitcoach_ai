import '../../core/utils/app_logger.dart';
import '../../models/screen_time.dart';
import '../../models/session.dart';
import '../../models/user_profile.dart';
import '../storage/hive_service.dart';
import 'firestore_service.dart';

/// Moves data between Hive (source of truth) and Firestore (backup).
class UserSyncService {
  UserSyncService({
    HiveService? hive,
    FirestoreService? firestore,
  })  : _hive = hive ?? HiveService.instance,
        _firestore = firestore ?? FirestoreService();

  final HiveService _hive;
  final FirestoreService _firestore;

  bool get canSync => _firestore.isAvailable;

  /// Restore a signed-in user's data onto a new device.
  ///
  /// Cloud history is merged rather than replacing local: the local copy has
  /// per-app breakdowns the cloud deliberately doesn't store.
  Future<void> pullFromCloud() async {
    if (!canSync) return;

    try {
      final results = await Future.wait([
        _firestore.getUserProfile(),
        _firestore.getScreenTime(),
        _firestore.getPhoneFreeSessions(),
      ]);

      final profile = results[0] as UserProfile?;
      final screenTime =
          results[1] as ({TaperPlan? plan, List<DayUsage> history});
      final sessions = results[2] as List<PhoneFreeSession>;

      if (profile != null) await _hive.saveUserProfile(profile);
      if (screenTime.plan != null) {
        await _hive.saveTaperPlan(screenTime.plan!);
      }

      final incoming = screenTime.history
          .where((day) => _hive.getDayUsage(day.date) == null)
          .toList();
      if (incoming.isNotEmpty) {
        await _hive.saveUsageHistory(incoming);
      }

      if (sessions.isNotEmpty) {
        await _hive.savePhoneFreeSessions(sessions);
      }

      AppLogger.info('Firestore', 'Pulled user data from cloud');
    } catch (e, stack) {
      AppLogger.error('Firestore', 'pullFromCloud failed', e, stack);
    }
  }

  Future<void> pushToCloud() async {
    if (!canSync) return;

    try {
      final profile = _hive.getUserProfile();
      if (profile != null) await _firestore.saveUserProfile(profile);

      await _firestore.saveScreenTime(
        plan: _hive.getTaperPlan(),
        history: _hive.getUsageHistory(),
      );

      final sessions = _hive.getPhoneFreeSessions();
      if (sessions.isNotEmpty) {
        await _firestore.savePhoneFreeSessions(sessions);
      }

      AppLogger.info('Firestore', 'Pushed user data to cloud');
    } catch (e, stack) {
      AppLogger.error('Firestore', 'pushToCloud failed', e, stack);
    }
  }

  Future<void> syncProfile(UserProfile profile) async {
    if (!canSync) return;
    try {
      await _firestore.saveUserProfile(profile);
    } catch (e) {
      _firestore.logError('syncProfile', e);
    }
  }

  Future<void> syncScreenTime({
    required TaperPlan plan,
    required List<DayUsage> history,
  }) async {
    if (!canSync) return;
    try {
      await _firestore.saveScreenTime(plan: plan, history: history);
    } catch (e) {
      _firestore.logError('syncScreenTime', e);
    }
  }

  Future<void> syncPhoneFreeSessions(List<PhoneFreeSession> sessions) async {
    if (!canSync) return;
    try {
      await _firestore.savePhoneFreeSessions(sessions);
    } catch (e) {
      _firestore.logError('syncPhoneFreeSessions', e);
    }
  }

  Future<void> deleteCloudData() async {
    if (!canSync) return;
    await _firestore.deleteAllUserData();
  }
}
