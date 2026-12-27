import 'package:einkaufsliste/core/shopping_item.dart';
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

  late String nameA, nameB, nameC;
  late ShoppingList parent;
  // Items in seeded A→B→C order; IDs used for repo cross-check.
  late List<ShoppingItem> orderedItems;

  setUp(() async {
    nameA = uniqueTestName('reorder_A');
    nameB = uniqueTestName('reorder_B');
    nameC = uniqueTestName('reorder_C');
    parent = await seedListWithItems(
      listName: uniqueTestName('items_reorder'),
      itemNames: [nameA, nameB, nameC],
    );
    // Lock a deterministic A→B→C order so concurrent runs don't interfere.
    final allItems = await currentItemsForList(parent.id);
    orderedItems = [
      allItems.firstWhere((i) => i.name == nameA),
      allItems.firstWhere((i) => i.name == nameB),
      allItems.firstWhere((i) => i.name == nameC),
    ];
    await reorderItemsViaRepo(orderedItems.map((i) => i.id).toList());
  });

  tearDown(() async {
    await cleanupListById(parent.id);
  });

  testWidgets(
    'user can drag an unchecked item to a new position '
    'and the order persists after reopening the screen',
    (tester) async {
      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parent);

      await waitForItemVisible(tester, nameA);
      await waitForItemVisible(tester, nameB);
      await waitForItemVisible(tester, nameC);

      // Verify initial order: A above B above C
      expect(
        tester.getTopLeft(find.text(nameA)).dy,
        lessThan(tester.getTopLeft(find.text(nameB)).dy),
        reason: 'A should be above B initially',
      );
      expect(
        tester.getTopLeft(find.text(nameB)).dy,
        lessThan(tester.getTopLeft(find.text(nameC)).dy),
        reason: 'B should be above C initially',
      );

      // Drag A (handle at index 0) down enough to swap with B.
      await reorderItemByDrag(tester, fromIndex: 0, by: const Offset(0, 150));

      // Cross-verify via repository FIRST — confirms the backend write
      // completed before we navigate away from the items screen.
      await waitForItemOrderPersisted(
        tester,
        parent.id,
        firstId: orderedItems[1].id,
        secondId: orderedItems[0].id,
      );

      // Reopen with cache cleared → the items screen reads fresh data from
      // Supabase directly, showing the committed order without a stale-cache
      // prefix emit.
      await reopenItemsScreen(tester, parent);
      await waitForItemVisible(tester, nameA);
      await waitForItemVisible(tester, nameB);
      await waitForItemVisible(tester, nameC);

      // Gated on the rendered order rather than asserted on the first frame
      // after both rows appear: the reopened screen can paint the rows before
      // the committed order arrives.
      await waitForItemAbove(tester, nameB, nameA);
    },
  );

  testWidgets(
    'user can start the reorder drag from the edge of the enlarged handle '
    '(off the glyph) and the new order persists after reopening the screen',
    (tester) async {
      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parent);

      await waitForItemVisible(tester, nameA);
      await waitForItemVisible(tester, nameB);
      await waitForItemVisible(tester, nameC);

      expect(
        tester.getTopLeft(find.text(nameA)).dy,
        lessThan(tester.getTopLeft(find.text(nameB)).dy),
        reason: 'A should be above B initially',
      );

      // Grab A's handle off the icon glyph — inside the enlarged 48dp target
      // but 18dp to the left of the glyph centre (outside the ±12dp icon area).
      // Before the handle is enlarged this point misses the 24dp icon and no
      // reorder starts (issue #34).
      await reorderItemByDrag(tester,
          fromIndex: 0, by: const Offset(0, 150), fromHandleEdge: true);

      // Grabbing the handle off-glyph should still reorder: B ends up with a
      // lower default_order than A.
      await waitForItemOrderPersisted(
        tester,
        parent.id,
        firstId: orderedItems[1].id,
        secondId: orderedItems[0].id,
      );

      await reopenItemsScreen(tester, parent);
      await waitForItemVisible(tester, nameA);
      await waitForItemVisible(tester, nameB);
      await waitForItemVisible(tester, nameC);

      await waitForItemAbove(tester, nameB, nameA);
    },
  );
}
