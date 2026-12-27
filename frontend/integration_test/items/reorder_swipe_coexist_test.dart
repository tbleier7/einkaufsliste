import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dsl/items_dsl.dart';
import '../test_helpers.dart';

/// #35: with every row now carrying both a reorder handle and a swipe-to-delete
/// Dismissible, the vertical handle-drag and the horizontal swipe must coexist —
/// a handle-drag reorders without deleting; a swipe deletes without reordering.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await signInTestUser();
    await SharedPreferences.getInstance();
  });
  tearDownAll(signOutTestUser);

  late ShoppingList parentList;
  late String itemA;
  late String itemB;
  late String itemC;

  setUp(() async {
    itemA = uniqueTestName('coexist_a');
    itemB = uniqueTestName('coexist_b');
    itemC = uniqueTestName('coexist_c');
    parentList = await seedListWithItems(
      listName: uniqueTestName('items_coexist'),
      itemNames: [itemA, itemB, itemC],
    );
  });

  tearDown(() async {
    await cleanupListById(parentList.id);
  });

  testWidgets(
    'a handle-drag reorders an unchecked row; a swipe on a row deletes it',
    (tester) async {
      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parentList);

      await waitForItemVisible(tester, itemA);
      await waitForItemVisible(tester, itemB);
      await waitForItemVisible(tester, itemC);

      // Vertical handle-drag: move A down past B. This must reorder, not delete.
      await reorderItemByDrag(tester, fromIndex: 0, by: const Offset(0, 80));
      await waitForItemAbove(tester, itemB, itemA);

      // No deletion happened — all three items still present in the backend.
      final afterReorder = await currentItemsForList(parentList.id);
      expect(afterReorder, hasLength(3));

      // Horizontal swipe on a row deletes it (reorder did not consume the gesture).
      await swipeItemToDelete(tester, itemC);
      await waitForItemGone(tester, itemC);

      final afterDelete = await currentItemsForList(parentList.id);
      expect(afterDelete, hasLength(2));
      expect(afterDelete.any((i) => i.name == itemC), isFalse);
    },
  );
}
