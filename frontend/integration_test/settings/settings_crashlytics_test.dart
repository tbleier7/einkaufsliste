import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dsl/lists_dsl.dart';
import '../dsl/settings_dsl.dart';
import '../test_helpers.dart';

/// Acceptance tests for issue #32 — a Settings screen that manually exercises
/// the #31 Crashlytics integration (fatal crash + non-fatal test error).
///
/// The Crashlytics seams are stubbed (see [stubCrashlytics]) so the fatal
/// "crash" path is observable without terminating the test process and without
/// a real Firebase backend. The "report actually reached the Crashlytics
/// console" half of the criteria is the plan's Manual verification.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await signInTestUser();
    await SharedPreferences.getInstance();
  });
  tearDownAll(signOutTestUser);

  late CrashlyticsRecorder recorder;

  setUp(() {
    recorder = stubCrashlytics();
  });

  tearDown(() {
    restoreCrashlytics();
  });

  testWidgets(
      'user opens Einstellungen from the Lists gear and sees the Absturzberichte testen section with exactly two buttons',
      (tester) async {
    await launchAppOnListsScreen(tester);

    await tapSettingsButton(tester);
    await waitForSettingsScreen(tester);

    expectCrashTestSection(tester);
  });

  testWidgets('confirming Testabsturz auslösen triggers a crash report',
      (tester) async {
    await launchAppOnListsScreen(tester);
    await tapSettingsButton(tester);
    await waitForSettingsScreen(tester);

    await tapTriggerTestCrash(tester);
    await confirmTestCrash(tester);

    expectCrashTriggered(recorder);
  });

  testWidgets(
      'cancelling Testabsturz auslösen dismisses the dialog without crashing',
      (tester) async {
    await launchAppOnListsScreen(tester);
    await tapSettingsButton(tester);
    await waitForSettingsScreen(tester);

    await tapTriggerTestCrash(tester);
    await cancelTestCrash(tester);

    expectCrashNotTriggered(recorder);
    expectStillOnSettingsScreen(tester);
  });

  testWidgets(
      'sending a Testfehler records a non-fatal error and shows the Testfehler gesendet confirmation',
      (tester) async {
    await launchAppOnListsScreen(tester);
    await tapSettingsButton(tester);
    await waitForSettingsScreen(tester);

    await tapSendTestError(tester);

    expectTestErrorSnackBar(tester);
    expectTestErrorRecorded(recorder);
    expectStillOnSettingsScreen(tester);
  });
}
