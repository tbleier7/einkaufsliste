// <module>
// The process entry point, and the only file that knows the order the app has
// to come up in: Firebase, logging, Supabase, then the widget tree and its
// recoverable session restoration — with every uncaught error
// Flutter reports one, pointed at Crashlytics before any of it runs.
// </module>

import 'dart:async';

import 'package:einkaufsliste/app/app.dart';
import 'package:einkaufsliste/core/crashlytics_reporter.dart';
import 'package:einkaufsliste/core/logger.dart';
import 'package:einkaufsliste/core/supabase_client.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:marionette_flutter/marionette_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

// <description>
// The process entry point: brings up Firebase, logging, Supabase and the
// widget tree in that order, points every uncaught error — framework,
// platform and zone alike — at Crashlytics, and only then runs the app.
// </description>
void main() {
  runZonedGuarded(() async {
    if (kDebugMode) {
      MarionetteBinding.ensureInitialized();
    } else {
      WidgetsFlutterBinding.ensureInitialized();
    }
    try {
      await Firebase.initializeApp();
    } catch (e, s) {
      debugPrint('Firebase.initializeApp failed: $e\n$s');
    }
    try {
      await initLogger();
    } catch (e, s) {
      debugPrint('initLogger failed: $e\n$s');
    }

    FlutterError.onError = (details) {
      log.e('FlutterError', error: details.exception, stackTrace: details.stack);
      unawaited(CrashlyticsReporter.recordError(
          details.exception, details.stack ?? StackTrace.empty));
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      log.e('PlatformDispatcher', error: error, stackTrace: stack);
      unawaited(CrashlyticsReporter.recordError(error, stack));
      return true;
    };

    await initSupabase();
    await SharedPreferences.getInstance();
    // Providers restore the session inside their loading/error state so an
    // outage cannot leave startup waiting off-screen without a retry action.
    final uid = supabase.auth.currentUser?.id;
    if (uid != null) {
      unawaited(FirebaseCrashlytics.instance.setUserIdentifier(uid));
    }
    log.i(
      'App starting — session=${supabase.auth.currentSession != null}',
    );
    runApp(const ProviderScope(child: App()));
  }, (error, stack) {
    debugPrint('Uncaught zone error: $error');
    log.f('Uncaught zone error', error: error, stackTrace: stack);
    unawaited(CrashlyticsReporter.recordError(error, stack));
  });
}
