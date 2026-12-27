import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dsl/items_dsl.dart';
import '../test_helpers.dart';

/// #35: any item row is deletable by a deliberate left-to-right swipe,
/// regardless of checked state, with no confirmation dialog.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await signInTestUser();
    await SharedPreferences.getInstance();
  });
  tearDownAll(signOutTestUser);

  late ShoppingList parentList;
  late String targetName;
  late String keepName;

  setUp(() async {
    targetName = uniqueTestName('swipe_target');
    keepName = uniqueTestName('swipe_keep');
    parentList = await seedListWithItems(
      listName: uniqueTestName('items_swipe'),
      itemNames: [targetName, keepName],
    );
  });

  tearDown(() async {
    await cleanupListById(parentList.id);
  });

  testWidgets(
    'an unchecked item is deleted by a left-to-right swipe, with no dialog',
    (tester) async {
      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parentList);

      await waitForItemVisible(tester, targetName);
      await waitForItemVisible(tester, keepName);

      // The target is unchecked — under #35 it is still swipe-deletable.
      await swipeItemToDelete(tester, targetName);

      // No confirmation dialog blocks the delete.
      expect(find.byType(AlertDialog), findsNothing);

      await waitForItemGone(tester, targetName);
      await waitForItemVisible(tester, keepName);

      // Cross-verify the backend: exactly the keep item remains.
      final remaining = await currentItemsForList(parentList.id);
      expect(remaining, hasLength(1));
      expect(remaining.first.name, keepName);
    },
  );
}
