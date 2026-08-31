import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/utils/app_logger.dart';
import '../../models/screen_time.dart';
import '../../models/session.dart';
import '../../models/user_profile.dart';
import 'firebase_service.dart';

/// Firestore persistence for signed-in users.
///
/// Cloud storage is a backup, not the source of truth — everything works
/// offline and this layer is best-effort on top.
class FirestoreService {
  FirestoreService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  /// Usage history is capped on the way to Firestore. A document has a 1MB
  /// ceiling and a year of per-app breakdowns would blow through it.
  static const int _syncedHistoryDays = 90;

  bool get isAvailable =>
      FirebaseService.instance.isInitialized && _auth.currentUser != null;

  String? get userId => _auth.currentUser?.uid;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _firestore.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _sub(String uid, String name) =>
      _userDoc(uid).collection(name);

  // ── Profile ──────────────────────────────────────────────────────────────

  Future<void> saveUserProfile(UserProfile profile) async {
    if (!isAvailable) return;
    await _userDoc(userId!).set(
      _withTimestamps(profile.toJson()),
      SetOptions(merge: true),
    );
  }

  Future<UserProfile?> getUserProfile() async {
    if (!isAvailable) return null;
    final snap = await _userDoc(userId!).get();
    if (!snap.exists || snap.data() == null) return null;
    try {
      return UserProfile.fromJson(_fromFirestore(snap.data()!));
    } catch (e) {
      logError('getUserProfile', e);
      return null;
    }
  }

  // ── Taper plan + usage history ───────────────────────────────────────────

  Future<void> saveScreenTime({
    required TaperPlan plan,
    required List<DayUsage> history,
  }) async {
    if (!isAvailable) return;

    final recent = history.toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    await _userDoc(userId!).set(
      {
        'taperPlan': plan.toJson(),
        'usageHistory': recent
            .take(_syncedHistoryDays)
            // Per-app breakdowns stay local. They're the most sensitive part
            // of the dataset and nothing in the cloud needs them.
            .map((d) => d.copyWith(apps: const []).toJson())
            .toList(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  Future<({TaperPlan? plan, List<DayUsage> history})> getScreenTime() async {
    if (!isAvailable) return (plan: null, history: <DayUsage>[]);

    final snap = await _userDoc(userId!).get();
    final data = snap.data();
    if (data == null) return (plan: null, history: <DayUsage>[]);

    TaperPlan? plan;
    final planData = data['taperPlan'];
    if (planData is Map) {
      try {
        plan = TaperPlan.fromJson(
          _fromFirestore(Map<String, dynamic>.from(planData)),
        );
      } catch (e) {
        logError('getScreenTime.plan', e);
      }
    }

    final history = <DayUsage>[];
    final historyData = data['usageHistory'];
    if (historyData is List) {
      for (final entry in historyData) {
        if (entry is! Map) continue;
        try {
          history.add(
            DayUsage.fromJson(_fromFirestore(Map<String, dynamic>.from(entry))),
          );
        } catch (e) {
          continue;
        }
      }
    }

    return (plan: plan, history: history);
  }

  // ── Phone-free sessions ──────────────────────────────────────────────────

  Future<void> savePhoneFreeSessions(List<PhoneFreeSession> sessions) async {
    if (!isAvailable) return;
    final batch = _firestore.batch();
    final col = _sub(userId!, 'phone_free_sessions');
    for (final session in sessions.take(200)) {
      batch.set(
        col.doc(session.id),
        _withTimestamps(session.toJson()),
        SetOptions(merge: true),
      );
    }
    await batch.commit();
  }

  Future<List<PhoneFreeSession>> getPhoneFreeSessions() async {
    if (!isAvailable) return [];
    final snap = await _sub(userId!, 'phone_free_sessions').get();
    return snap.docs
        .map((d) {
          try {
            return PhoneFreeSession.fromJson(_fromFirestore(d.data()));
          } catch (e) {
            return null;
          }
        })
        .whereType<PhoneFreeSession>()
        .toList();
  }

  // ── Deletion ─────────────────────────────────────────────────────────────

  Future<void> deleteAllUserData() async {
    if (!isAvailable) return;
    final uid = userId!;
    // v1 collections are included so an upgrading user's old data goes too.
    const collections = [
      'phone_free_sessions',
      'roadmaps',
      'tasks',
      'habits',
      'accountability',
      'journal',
      'focus_sessions',
    ];
    for (final name in collections) {
      await _deleteCollection(_sub(uid, name));
    }
    await _userDoc(uid).delete();
  }

  Future<void> _deleteCollection(
    CollectionReference<Map<String, dynamic>> ref,
  ) async {
    final snap = await ref.limit(100).get();
    if (snap.docs.isEmpty) return;
    final batch = _firestore.batch();
    for (final doc in snap.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
    if (snap.docs.length == 100) await _deleteCollection(ref);
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  Map<String, dynamic> _withTimestamps(Map<String, dynamic> data) {
    return {...data, 'updatedAt': FieldValue.serverTimestamp()};
  }

  Map<String, dynamic> _fromFirestore(Map<String, dynamic> data) {
    final result = Map<String, dynamic>.from(data);
    for (final entry in result.entries.toList()) {
      final value = entry.value;
      if (value is Timestamp) {
        result[entry.key] = value.toDate().toIso8601String();
      } else if (value is Map) {
        result[entry.key] = _fromFirestore(Map<String, dynamic>.from(value));
      } else if (value is List) {
        result[entry.key] = value.map((item) {
          if (item is Timestamp) return item.toDate().toIso8601String();
          if (item is Map) return _fromFirestore(Map<String, dynamic>.from(item));
          return item;
        }).toList();
      }
    }
    result.remove('updatedAt');
    return result;
  }

  void logError(String action, Object error, [StackTrace? stack]) {
    AppLogger.error('Firestore', '$action failed', error, stack);
  }
}
