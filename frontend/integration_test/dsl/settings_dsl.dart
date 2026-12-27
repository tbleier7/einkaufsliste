import 'package:einkaufsliste/core/crashlytics_reporter.dart';
import 'package:flutter_test/flutter_test.dart';

import '../drivers/settings_driver.dart';
import '../test_helpers.dart';

/// Domain-language helpers for the settings/* acceptance tests.
///
/// Tests express intent — *"the user opens settings"*, *"the user sends a test
/// error"* — by calling functions here; every UI gesture is delegated to
/// [SettingsDriver]. Tests must never reach for `find.*`, `tester.tap`, or the
/// Crashlytics SDK directly.

final _driver = SettingsDriver.instance;

// ---------- Crashlytics seam stubbing ----------

/// Collects [CrashlyticsReporter] seam invocations so a test can assert the
/// fatal crash / non-fatal error fired — without a real Firebase backend and
/// without `.crash()` terminating the test process.
class CrashlyticsRecorder {
  int crashCount = 0;
  final List<({Object error, bool fatal})> recordedErrors = [];
}

/// Replaces both [CrashlyticsReporter] seams with collecting stubs and returns
/// the recorder. Pair with [restoreCrashlytics] in `tearDown`.
CrashlyticsRecorder stubCrashlytics() {
  final recorder = CrashlyticsRecorder();
  CrashlyticsReporter.crash = () async {
    recorder.crashCount++;
  };
  CrashlyticsReporter.recordError = (
    Object error,
    StackTrace stack, {
    bool fatal = false,
  }) async {
    recorder.recordedErrors.add((error: error, fatal: fatal));
  };
  return recorder;
}

/// Restores the real Crashlytics seam implementations.
void restoreCrashlytics() {
  CrashlyticsReporter.crash = CrashlyticsReporter.defaultCrash;
  CrashlyticsReporter.recordError = CrashlyticsReporter.defaultRecordError;
}

// ---------- Navigation & screen structure ----------

Future<void> tapSettingsButton(WidgetTester tester) async {
  await _driver.tapSettingsIcon(tester);
}

/// Waits for the Settings screen to be rendered *and* its buttons to have
/// settled on-screen — a route push leaves freshly-pushed widgets slid off the
/// right edge for a few frames, so [pumpUntilHittable] guards against tapping
/// before they arrive.
Future<void> waitForSettingsScreen(
  WidgetTester tester, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  await pumpUntilFound(tester, _driver.settingsTitleFinder(), timeout: timeout);
  await pumpUntilHittable(tester, _driver.triggerCrashButtonFinder(),
      timeout: timeout);
  await pumpUntilHittable(tester, _driver.sendErrorButtonFinder(),
      timeout: timeout);
}

/// Asserts the Einstellungen screen shows the "Absturzberichte testen" section
/// with exactly the two named buttons and nothing else.
void expectCrashTestSection(WidgetTester tester) {
  expect(_driver.sectionHeaderFinder(), findsOneWidget,
      reason: 'Settings should show the "Absturzberichte testen" section');
  expect(_driver.triggerCrashButtonFinder(), findsOneWidget,
      reason: 'Settings should show the "Testabsturz auslösen" button');
  expect(_driver.sendErrorButtonFinder(), findsOneWidget,
      reason: 'Settings should show the "Testfehler senden" button');
  expect(_driver.filledButtonCount(), 2,
      reason: 'The Absturzberichte testen section should contain exactly two '
          'buttons and nothing else');
}

/// Asserts the app is still on the Einstellungen screen (i.e. it did not crash
/// or navigate away).
void expectStillOnSettingsScreen(WidgetTester tester) {
  expect(_driver.settingsTitleFinder(), findsOneWidget,
      reason: 'The app should still be on the Einstellungen screen');
}

// ---------- Fatal-crash flow ----------

Future<void> tapTriggerTestCrash(WidgetTester tester) async {
  await _driver.tapTriggerCrashButton(tester);
  await pumpUntilFound(tester, _driver.crashDialogFinder());
}

Future<void> confirmTestCrash(WidgetTester tester) async {
  await _driver.tapDialogConfirm(tester);
  await pumpUntilGone(tester, _driver.crashDialogFinder());
}

Future<void> cancelTestCrash(WidgetTester tester) async {
  await _driver.tapDialogCancel(tester);
  await pumpUntilGone(tester, _driver.crashDialogFinder());
}

void expectCrashTriggered(CrashlyticsRecorder recorder) {
  expect(recorder.crashCount, 1,
      reason: 'Confirming the dialog should invoke CrashlyticsReporter.crash() '
          'exactly once');
}

void expectCrashNotTriggered(CrashlyticsRecorder recorder) {
  expect(recorder.crashCount, 0,
      reason: 'Cancelling the dialog should not invoke '
          'CrashlyticsReporter.crash()');
}

// ---------- Non-fatal-error flow ----------

Future<void> tapSendTestError(WidgetTester tester) async {
  await _driver.tapSendErrorButton(tester);
  await pumpUntilFound(tester, _driver.testErrorSnackBarFinder());
}

void expectTestErrorSnackBar(WidgetTester tester) {
  expect(_driver.testErrorSnackBarFinder(), findsAtLeastNWidgets(1),
      reason: 'A "Testfehler gesendet" SnackBar should confirm the test error '
          'was sent');
}

void expectTestErrorRecorded(CrashlyticsRecorder recorder) {
  final nonFatal = recorder.recordedErrors.where((e) => !e.fatal).toList();
  expect(nonFatal, hasLength(1),
      reason: 'Sending a test error should record exactly one non-fatal error');
  expect(nonFatal.single.error.toString(), contains('Testfehler'),
      reason: 'The recorded test error should carry a recognizable label so it '
          'is filterable in the Crashlytics console');
}
