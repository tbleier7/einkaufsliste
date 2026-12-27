// <module>
// Turns navigation into crash-report breadcrumbs: every push, pop and replace
// is recorded by route name, so a later crash carries the user's path through
// the app. Keeps the logging call injectable, so a test can watch it.
// </module>

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/widgets.dart';

// <description>
// Turns navigation into crash-report breadcrumbs: watches every push, pop
// and replace and records the route names so a later crash carries the
// user's path through the app. Owns the injectable logging seam.
// </description>
/// A [NavigatorObserver] that logs route transitions as Crashlytics breadcrumbs.
///
/// The [log] parameter is injectable so that unit tests can capture calls
/// without initializing Firebase. The default implementation guards against
/// Firebase not being initialized — this is required because integration tests
/// pump the real [App] widget without calling [Firebase.initializeApp()], and
/// navigation would otherwise throw "No Firebase App '[DEFAULT]' has been
/// created" on every route transition.
class CrashlyticsNavigatorObserver extends NavigatorObserver {
  CrashlyticsNavigatorObserver({void Function(String)? log})
      : _log = log ??
            ((String msg) {
              // Guard: only call the live SDK when Firebase is initialized.
              // Integration tests run without Firebase; this prevents a
              // "No Firebase App '[DEFAULT]'" crash on every navigation event.
              if (Firebase.apps.isNotEmpty) {
                FirebaseCrashlytics.instance.log(msg);
              }
            });

  final void Function(String) _log;

  static String _name(Route<dynamic>? route) =>
      route?.settings.name ?? 'unknown';

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _log('push: ${_name(route)}');
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // After a pop the user lands on previousRoute, so record the destination.
    _log('pop: ${_name(route)} -> ${_name(previousRoute)}');
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _log('replace: ${_name(oldRoute)} -> ${_name(newRoute)}');
  }
}
