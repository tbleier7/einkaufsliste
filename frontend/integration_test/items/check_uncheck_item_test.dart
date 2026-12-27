import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dsl/items_dsl.dart';
import '../test_helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await signInTestUser();
    await SharedPreferences.getInstance();
  });
  tearDownAll(signOutTestUser);

  late ShoppingList parentList;
  late String targetName;
  late String otherName;

  setUp(() async {
    targetName = uniqueTestName('check_target');
    otherName = uniqueTestName('check_other');
    parentList = await seedListWithItems(
      listName: uniqueTestName('items_check'),
      itemNames: [targetName, otherName],
    );
  });

  tearDown(() async {
    await cleanupListById(parentList.id);
  });

  testWidgets(
    'user can check an item and it moves to the checked sliver, '
    'and uncheck it to return to the unchecked sliver',
    (tester) async {
      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parentList);

      // Both items are present in the unchecked sliver
      await waitForItemVisible(tester, targetName);
      await waitForItemVisible(tester, otherName);

      // Target was inserted first so it appears above other initially
      expect(
        tester.getTopLeft(find.text(targetName)).dy,
        lessThan(tester.getTopLeft(find.text(otherName)).dy),
      );

      // Check the target — triggers the 250ms optimistic hold then sliver move
      await tapCheckboxFor(tester, targetName);

      // Wait for target to settle in the checked sliver (below other)
      await waitForItemAbove(tester, otherName, targetName);

      // Uncheck the target — it should return to the unchecked sliver
      await tapCheckboxFor(tester, targetName);

      // Wait for target to return above other in the unchecked sliver
      await waitForItemAbove(tester, targetName, otherName);
    },
  );
}
