import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/utils/app_logger.dart';
import 'services/ai/gemini_config.dart';
import 'services/firebase/firebase_service.dart';
import 'services/notifications/notification_service.dart';
import 'services/storage/hive_service.dart';

Future<void> main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    FlutterError.onError = (details) {
      AppLogger.error(
        'Flutter',
        details.exceptionAsString(),
        details.exception,
        details.stack,
      );
      FlutterError.presentError(details);
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      AppLogger.error('Platform', 'Unhandled async error', error, stack);
      return true;
    };

    // Each service is independently guarded so one failure doesn't
    // block the others or crash the app before it can render.
    try {
      await HiveService.instance.init();
    } catch (e, stack) {
      AppLogger.error('App', 'Hive init failed — local cache unavailable', e, stack);
    }

    try {
      await FirebaseService.instance.init();
    } catch (e, stack) {
      AppLogger.error('App', 'Firebase init failed — cloud features unavailable', e, stack);
    }

    try {
      await NotificationService.instance.init();
    } catch (e, stack) {
      AppLogger.error('App', 'Notification init failed — reminders unavailable', e, stack);
    }

    try {
      await GeminiConfig.init();
    } catch (e, stack) {
      AppLogger.error('App', 'Gemini config failed — AI features unavailable', e, stack);
    }

    final aiReady = await GeminiConfig.isConfigured;
    AppLogger.info('App', 'Taper started (AI ${aiReady ? 'ready' : 'unavailable'})');

    runApp(
      const ProviderScope(
        child: TaperApp(),
      ),
    );
  }, (error, stack) {
    // Last-resort handler — prevents the OS from killing the process.
    AppLogger.error('App', 'Uncaught zone error', error, stack);
  });
}
