import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';

/// Firebase initialization wrapper.
class FirebaseService {
  FirebaseService._();
  static final FirebaseService instance = FirebaseService._();

  bool _initialized = false;
  bool get isInitialized => _initialized;

  Future<void> init() async {
    if (_initialized) return;

    if (!DefaultFirebaseOptions.isConfigured) {
      debugPrint(
        'Firebase is not configured. Run `flutterfire configure` to set up.',
      );
      return;
    }

    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );

      if (!kDebugMode) {
        // Chain with the existing handler instead of overwriting it
        // so both AppLogger and Crashlytics receive errors.
        final existingHandler = FlutterError.onError;
        FlutterError.onError = (details) {
          existingHandler?.call(details);
          FirebaseCrashlytics.instance.recordFlutterFatalError(details);
        };
      }

      _initialized = true;
    } catch (e, stack) {
      // Log but do NOT throw — the app must start even if Firebase is
      // unavailable (e.g., Google Play automated testing, no network).
      debugPrint('Firebase init failed: $e\n$stack');
    }
  }
}
