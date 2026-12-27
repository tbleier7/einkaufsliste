// <module>
// The app's single seam to crash reporting: the one route a caught error or a
// forced fatal crash takes to Crashlytics, and the one place that knows
// Firebase can be absent, so reporting stays inert in tests instead of
// erupting.
// </module>

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

// <description>
// The app's single seam to crash reporting: owns how a caught error or a
// forced fatal crash reaches Crashlytics, and knows when Firebase is absent
// so reporting stays inert in tests instead of erupting into an error storm.
// </description>
/// Thin facade over [FirebaseCrashlytics.instance.recordError].
///
/// The [recordError] field is a mutable static — tests replace it with a
/// collecting stub and restore it in [tearDown]. Production code always uses
/// the [defaultRecordError] which delegates to the live Crashlytics SDK.
class CrashlyticsReporter {
  CrashlyticsReporter._();

  /// The real implementation that calls the Firebase SDK.
  ///
  /// Guards on [Firebase.apps] so that accessing
  /// [FirebaseCrashlytics.instance] before Firebase is initialized cannot throw
  /// `[core/no-app]`. Without this guard the throw would surface as an unhandled
  /// async error (every caller invokes via `unawaited`), be routed back into the
  /// global error hooks, and re-invoke this method — an error storm. This is the
  /// same guard the [CrashlyticsNavigatorObserver] applies. Integration tests
  /// pump `App()` without calling `Firebase.initializeApp()`.
  static Future<void> defaultRecordError(
    Object error,
    StackTrace stack, {
    bool fatal = false,
  }) {
    if (Firebase.apps.isEmpty) return Future<void>.value();
    return FirebaseCrashlytics.instance.recordError(error, stack, fatal: fatal);
  }

  /// Overridable reference used by all callers. Replace in tests with a stub;
  /// restore to [defaultRecordError] in tearDown.
  static Future<void> Function(Object, StackTrace, {bool fatal})
      recordError = defaultRecordError;

  /// The real fatal-crash implementation.
  ///
  /// Guards on [Firebase.apps] — the same guard as [defaultRecordError] — so
  /// that calling this before Firebase is initialized does not throw
  /// `[core/no-app]`. Integration tests pump `App()` without calling
  /// `Firebase.initializeApp()`, and the UI test replaces [crash] with a
  /// collecting stub anyway; the guard exists for safety in case the default
  /// is ever invoked in a non-Firebase environment.
  ///
  /// Note: [FirebaseCrashlytics.instance.crash] is synchronous/void in the
  /// SDK; this wrapper returns `Future<void>` so the seam signature is uniform
  /// with [recordError] and is uniformly awaitable by callers.
  static Future<void> defaultCrash() {
    if (Firebase.apps.isEmpty) return Future<void>.value();
    FirebaseCrashlytics.instance.crash();
    return Future<void>.value();
  }

  /// Overridable fatal-crash seam. Replace in tests with a stub (e.g. increment
  /// a counter); restore to [defaultCrash] in tearDown.
  static Future<void> Function() crash = defaultCrash;
}
