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

  setUp(() async {
    parentList = await seedList(name: uniqueTestName('items_add'));
  });

  tearDown(() async {
    await cleanupListById(parentList.id);
  });

  testWidgets(
    'user can type an item in the AddItemBar and see it appear in the list',
    (tester) async {
      final itemName = uniqueTestName('Milch');

      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parentList);
      await typeIntoAddItemBar(tester, itemName);
      await submitAddItem(tester);
      await waitForItemVisible(tester, itemName);
    },
  );
}
