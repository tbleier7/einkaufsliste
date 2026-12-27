import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:flutter/material.dart';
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
  late String itemName;

  setUp(() async {
    itemName = uniqueTestName('qty');
    parentList = await seedListWithItems(
      listName: uniqueTestName('items_qty'),
      itemNames: [itemName],
    );
  });

  tearDown(() async {
    await cleanupListById(parentList.id);
  });

  testWidgets(
    'user can increment and decrement an item\'s quantity; '
    '"−" is disabled at quantity 1',
    (tester) async {
      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parentList);
      await waitForItemVisible(tester, itemName);

      // At quantity 1 the "−" button must be disabled
      final row = find.ancestor(
        of: find.textContaining(itemName),
        matching: find.byType(ListTile),
      );
      final minusFinder = find.descendant(
        of: row,
        matching: find.widgetWithIcon(IconButton, Icons.remove),
      );
      expect(tester.widget<IconButton>(minusFinder).onPressed, isNull);

      // Increment to 2 — title changes to '2× itemName'
      await incrementQuantityFor(tester, itemName);
      await waitForItemVisible(tester, '2× $itemName');

      // Increment to 3 — title changes to '3× itemName'
      await incrementQuantityFor(tester, itemName);
      await waitForItemVisible(tester, '3× $itemName');

      // Decrement to 2
      await decrementQuantityFor(tester, itemName);
      await waitForItemVisible(tester, '2× $itemName');

      // Decrement to 1 — title returns to plain itemName
      await decrementQuantityFor(tester, itemName);
      await waitForItemVisible(tester, itemName);

      // Cross-verify via the repository
      final items = await currentItemsForList(parentList.id);
      expect(items, hasLength(1));
      expect(items.first.quantity, equals(1));
    },
  );
}
