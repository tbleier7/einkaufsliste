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
  late String oldName;
  late String newName;

  setUp(() async {
    oldName = uniqueTestName('rename_item');
    newName = uniqueTestName('renamed_item');
    parentList = await seedListWithItems(
      listName: uniqueTestName('items_rename'),
      itemNames: [oldName],
    );
  });

  tearDown(() async {
    await cleanupListById(parentList.id);
  });

  testWidgets(
    'user can long-press an item, rename it in the dialog, '
    'and see the new name on the tile',
    (tester) async {
      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parentList);

      await waitForItemVisible(tester, oldName);

      // Long-press to open the rename dialog
      await longPressItemTile(tester, oldName);
      await pumpUntilFound(
        tester,
        find.byKey(const ValueKey('name_input_field')),
      );

      // Enter the new name and confirm
      await enterRenameAndConfirm(tester, newName);

      // The tile should now show the new name
      await waitForItemVisible(tester, newName);
      await waitForItemGone(tester, oldName);

      // Cross-verify via the repository
      final items = await currentItemsForList(parentList.id);
      expect(items, hasLength(1));
      expect(items.first.name, equals(newName));
    },
  );
}
