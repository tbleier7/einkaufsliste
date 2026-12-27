import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dsl/items_dsl.dart';
import '../test_helpers.dart';

/// #35: after a swipe-delete an undo SnackBar ("Rückgängig") appears. Tapping it
/// restores the item; ignoring it until it auto-dismisses makes the delete
/// permanent (the item stays gone, even after a reload).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await signInTestUser();
    await SharedPreferences.getInstance();
  });
  tearDownAll(signOutTestUser);

  late ShoppingList parentList;
  late String targetName;

  setUp(() async {
    targetName = uniqueTestName('undo_target');
    parentList = await seedListWithItems(
      listName: uniqueTestName('items_undo'),
      itemNames: [targetName],
    );
  });

  tearDown(() async {
    await cleanupListById(parentList.id);
  });

  testWidgets(
    'tapping "Rückgängig" restores a swipe-deleted item',
    (tester) async {
      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parentList);

      await waitForItemVisible(tester, targetName);
      await swipeItemToDelete(tester, targetName);
      await waitForItemGone(tester, targetName);

      // The undo SnackBar offers to restore it.
      await tapUndoDelete(tester);

      await waitForItemVisible(tester, targetName);

      // Cross-verify the backend: the item is back.
      final items = await currentItemsForList(parentList.id);
      expect(items.where((i) => i.name == targetName), hasLength(1));
    },
  );

  testWidgets(
    'an ignored undo SnackBar leaves the deletion permanent after reload',
    (tester) async {
      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parentList);

      await waitForItemVisible(tester, targetName);
      await swipeItemToDelete(tester, targetName);
      await waitForItemGone(tester, targetName);

      // The SnackBar is now visible — do NOT tap "Rückgängig".
      // Reopen the items screen without tapping undo: navigation discards the
      // SnackBar context (the ScaffoldMessenger hides it) and the backend
      // re-read confirms the item was not restored.
      await reopenItemsScreen(tester, parentList);
      await waitForItemGone(tester, targetName);

      final items = await currentItemsForList(parentList.id);
      expect(items.where((i) => i.name == targetName), isEmpty);
    },
  );

  // #37: the delete SnackBar must auto-dismiss on its own within its ~4s
  // timeout, with no user action — previously it stayed open indefinitely and
  // covered the bottom of the list. This test takes NO action after the delete
  // (it does not tap "Rückgängig" and does not navigate away): the banner has
  // to time out by itself. It also asserts the deleted row stays gone across
  // the whole dismiss window (no resurrection from a stale snapshot).
  testWidgets(
    'an ignored delete SnackBar auto-dismisses on its own',
    (tester) async {
      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parentList);

      await waitForItemVisible(tester, targetName);
      await swipeItemToDelete(tester, targetName);
      await waitForItemGone(tester, targetName);

      // Take no action: wait for the SnackBar (and its "Rückgängig" action) to
      // disappear on its own. Bounded so a banner that never times out fails
      // loudly instead of hanging.
      await waitForUndoSnackBarGone(
        tester,
        timeout: const Duration(seconds: 8),
      );

      // The deleted row must still be gone after the banner dismissed — the
      // dismiss window must not resurrect it — and the backend agrees.
      await waitForItemGone(tester, targetName);
      final items = await currentItemsForList(parentList.id);
      expect(items.where((i) => i.name == targetName), isEmpty);
    },
  );
}
