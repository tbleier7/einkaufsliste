import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dsl/items_dsl.dart';
import '../test_helpers.dart';

/// Acceptance tests for issue #29 — search to filter items within a list.
///
/// One test per acceptance criterion from the plan's Desired End State. Item
/// names are minted with `uniqueTestName('Word')` → `TEST_Word_<hex>`; the
/// query substrings (e.g. "il", "MILCH", "kase") are chosen to hit the
/// embedded word and nothing in the `TEST_` prefix or the `0-9a-f` suffix.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await signInTestUser();
    await SharedPreferences.getInstance();
  });
  tearDownAll(signOutTestUser);

  // Assigned at the start of each test; torn down after every test. Nullable so
  // a test that throws before seeding finishes can't make tearDown raise a
  // LateInitializationError — that would mask the real failure and leak the row
  // (the self-healing sweep in signInTestUser reaps it on the next run).
  ShoppingList? parent;

  tearDown(() async {
    final seeded = parent;
    parent = null;
    if (seeded != null) await cleanupListById(seeded.id);
  });

  testWidgets(
    'search-field-opens-and-closes: the search icon opens a field; closing it '
    'clears the query and restores the full list',
    (tester) async {
      final milch = uniqueTestName('Milch');
      final mehl = uniqueTestName('Mehl');
      parent = await seedListWithItems(
        listName: uniqueTestName('items_search'),
        itemNames: [milch, mehl],
      );

      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parent!);
      await waitForItemVisible(tester, milch);
      await waitForItemVisible(tester, mehl);

      await openItemSearch(tester);
      expectSearchFieldVisible();

      await typeInItemSearch(tester, 'Milch');
      await waitForItemGone(tester, mehl);
      await waitForItemVisible(tester, milch);

      await closeItemSearch(tester);
      expectSearchClosed();
      await waitForItemVisible(tester, milch);
      await waitForItemVisible(tester, mehl);
    },
  );

  testWidgets(
    'live-substring-filter: typing filters to names containing the query, '
    'case-insensitively',
    (tester) async {
      final milch = uniqueTestName('Milch');
      final mehl = uniqueTestName('Mehl');
      parent = await seedListWithItems(
        listName: uniqueTestName('items_search'),
        itemNames: [milch, mehl],
      );

      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parent!);
      await waitForItemVisible(tester, milch);
      await waitForItemVisible(tester, mehl);

      await openItemSearch(tester);

      // Substring (not prefix): "il" is inside "Milch", absent from "Mehl".
      await typeInItemSearch(tester, 'il');
      await waitForItemGone(tester, mehl);
      await waitForItemVisible(tester, milch);

      // Case-insensitive: an uppercase query still matches.
      await typeInItemSearch(tester, 'MILCH');
      await waitForItemVisible(tester, milch);
      await waitForItemGone(tester, mehl);
    },
  );

  testWidgets(
    'umlauts-match-exactly: "kase" does not match "Käse" (no accent folding)',
    (tester) async {
      final kaese = uniqueTestName('Käse');
      parent = await seedListWithItems(
        listName: uniqueTestName('items_search'),
        itemNames: [kaese],
      );

      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parent!);
      await waitForItemVisible(tester, kaese);

      await openItemSearch(tester);

      // No accent folding: "kase" must NOT match "Käse".
      await typeInItemSearch(tester, 'kase');
      await waitForItemGone(tester, kaese);

      // The exact umlaut (case-insensitive) does match.
      await typeInItemSearch(tester, 'käse');
      await waitForItemVisible(tester, kaese);
    },
  );

  testWidgets(
    'both-groups-filtered-grouping-preserved: a matching unchecked and checked '
    'item both show, unchecked above checked',
    (tester) async {
      final brot = uniqueTestName('Brot');
      final broetchen = uniqueTestName('Broetchen');
      parent = await seedListWithItems(
        listName: uniqueTestName('items_search'),
        itemNames: [brot, broetchen],
      );

      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parent!);
      await waitForItemVisible(tester, brot);
      await waitForItemVisible(tester, broetchen);

      // Check broetchen so it migrates to the checked sliver (below brot).
      await tapCheckboxFor(tester, broetchen);
      await waitForItemAbove(tester, brot, broetchen);

      // "Br" matches both; grouping must be preserved while filtered.
      await openItemSearch(tester);
      await typeInItemSearch(tester, 'Br');
      await waitForItemVisible(tester, brot);
      await waitForItemVisible(tester, broetchen);
      expectItemAbove(tester, brot, broetchen);
    },
  );

  testWidgets(
    'reorder-disabled-while-filtering: drag handles disappear while a query is '
    'active and return when it is cleared',
    (tester) async {
      final milch = uniqueTestName('Milch');
      final mehl = uniqueTestName('Mehl');
      parent = await seedListWithItems(
        listName: uniqueTestName('items_search'),
        itemNames: [milch, mehl],
      );

      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parent!);
      await waitForItemVisible(tester, milch);
      await waitForItemVisible(tester, mehl);

      // Two unchecked items render reorder drag handles.
      expectReorderHandlesVisible();

      await openItemSearch(tester);
      await typeInItemSearch(tester, 'il');
      await waitForItemGone(tester, mehl);
      expectReorderHandlesHidden();

      // Clearing the search brings reordering back.
      await closeItemSearch(tester);
      await waitForItemVisible(tester, mehl);
      expectReorderHandlesVisible();
    },
  );

  testWidgets(
    'interactions-work-while-filtered: a filtered row can be checked and then '
    'swipe-deleted',
    (tester) async {
      final milch = uniqueTestName('Milch');
      final mehl = uniqueTestName('Mehl');
      parent = await seedListWithItems(
        listName: uniqueTestName('items_search'),
        itemNames: [milch, mehl],
      );

      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parent!);
      await waitForItemVisible(tester, milch);
      await waitForItemVisible(tester, mehl);

      await openItemSearch(tester);
      await typeInItemSearch(tester, 'Milch');
      await waitForItemGone(tester, mehl);
      await waitForItemVisible(tester, milch);

      // Check the filtered row — still matches, so it stays visible and gains
      // the swipe affordance once checked.
      await tapCheckboxFor(tester, milch);
      await waitForSwipeAffordance(tester, milch);

      // Swipe-delete the checked, filtered row.
      await swipeItemToDelete(tester, milch);
      await waitForItemGone(tester, milch);

      // Cross-verify via the repository: only mehl remains.
      final remaining = await currentItemsForList(parent!.id);
      expect(remaining, hasLength(1));
      expect(remaining.first.name, mehl);
    },
  );

  testWidgets(
    'no-matches-shows-message: a query matching nothing shows "Keine Treffer" '
    'while the field stays open',
    (tester) async {
      final milch = uniqueTestName('Milch');
      final mehl = uniqueTestName('Mehl');
      parent = await seedListWithItems(
        listName: uniqueTestName('items_search'),
        itemNames: [milch, mehl],
      );

      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parent!);
      await waitForItemVisible(tester, milch);
      await waitForItemVisible(tester, mehl);

      await openItemSearch(tester);
      await typeInItemSearch(tester, 'Zucker'); // matches neither item

      await waitForNoMatchesMessage(tester);
      await waitForItemGone(tester, milch);
      await waitForItemGone(tester, mehl);
      expectSearchFieldVisible(); // the field stays open

      // Clearing restores the full list.
      await closeItemSearch(tester);
      await waitForItemVisible(tester, milch);
      await waitForItemVisible(tester, mehl);
    },
  );

  testWidgets(
    'query-is-transient: the query clears when the screen is left and '
    're-entered',
    (tester) async {
      final milch = uniqueTestName('Milch');
      final mehl = uniqueTestName('Mehl');
      parent = await seedListWithItems(
        listName: uniqueTestName('items_search'),
        itemNames: [milch, mehl],
      );

      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, parent!);
      await waitForItemVisible(tester, milch);
      await waitForItemVisible(tester, mehl);

      await openItemSearch(tester);
      await typeInItemSearch(tester, 'Milch');
      await waitForItemGone(tester, mehl);

      // Leave the items screen and come back.
      await reopenItemsScreen(tester, parent!);

      // Search is closed and the full list is shown again.
      expectSearchClosed();
      await waitForItemVisible(tester, milch);
      await waitForItemVisible(tester, mehl);
    },
  );
}
