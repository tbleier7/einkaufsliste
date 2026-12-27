import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dsl/items_dsl.dart';
import '../dsl/lists_dsl.dart';
import '../dsl/monitoring_dsl.dart';
import '../test_helpers.dart';

/// Acceptance test for issue #31 — Firebase Crashlytics integration.
///
/// Crashlytics reports errors and navigation breadcrumbs silently in the
/// background; none of it is visible to the user. The user-observable contract
/// is therefore a smoke/regression guard: with monitoring initialized at
/// startup (Firebase init, the global error hooks, the navigator-observer
/// breadcrumbs, and the post-sign-in user-identifier tagging all wired in), the
/// app still boots, navigates, and never surfaces an error notification. The
/// "the error actually reached the Crashlytics console with the user ID and a
/// breadcrumb trail" half of the criterion is the plan's Manual verification.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await signInTestUser();
    await SharedPreferences.getInstance();
  });
  tearDownAll(signOutTestUser);

  late ShoppingList seeded;

  setUp(() async {
    seeded = await seedListWithItems(
      listName: uniqueTestName('monitoring'),
      itemNames: ['Milch'],
    );
  });

  tearDown(() async {
    await cleanupListById(seeded.id);
  });

  testWidgets(
      'app boots and navigates without surfacing any error notification, with monitoring initialized',
      (tester) async {
    // Boot exercises Firebase init, the global error hooks, and the
    // post-sign-in user-identifier tagging that runs at startup.
    await launchAppOnListsScreen(tester);
    await waitForListVisible(tester, seeded.name);
    expectNoErrorNotification(tester);

    // Entering the list fires a route push — a Crashlytics breadcrumb.
    await openItemsScreen(tester, seeded);
    await waitForItemVisible(tester, 'Milch');
    expectNoErrorNotification(tester);

    // Leaving the list fires another route change — another breadcrumb.
    await returnToListsScreen(tester);
    await waitForListVisible(tester, seeded.name);
    expectNoErrorNotification(tester);
  });
}
