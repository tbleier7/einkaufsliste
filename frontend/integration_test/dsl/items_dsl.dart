import 'package:einkaufsliste/core/constants.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../drivers/item_driver.dart';
import '../test_helpers.dart'
    show
        pumpUntil,
        pumpUntilFound,
        pumpUntilFoundScrolling,
        pumpUntilGone,
        pumpUntilHittable,
        pumpFor,
        waitUntil;
import 'lists_dsl.dart' show seedList, seedRecipe;

/// Domain-language helpers used by items/* acceptance tests.
///
/// Tests express intent — *"the user types 'Milch' in the add-item bar"*,
/// *"the user swipes a checked item to delete it"* — by calling functions
/// in this file. Every UI gesture and every repository call is delegated
/// to [ItemDriver] (drivers/item_driver.dart). Tests must never reach for
/// `find.*`, `tester.tap`, or repository methods directly.
///
/// Re-exports `seedList`, `cleanupListById`, and `uniqueTestName` from
/// `lists_dsl.dart` so items tests have a single import for everything
/// they need.

export 'lists_dsl.dart'
    show
        seedList,
        cleanupListById,
        uniqueTestName,
        launchAppOnListsScreen;

final _driver = ItemDriver.instance;

// ---------- Seeding ----------

/// Seeds a throwaway list with [itemNames] via the repository, then waits
/// until every seeded item is readable through `readItemsForList` (the same
/// channel the UI reads) before returning, so the first `waitForItemVisible`
/// call is never racing realtime replication. The parent list's presence is
/// already confirmed by `seedList`.
Future<ShoppingList> seedListWithItems({
  String? listName,
  required List<String> itemNames,
}) async {
  final parent = await seedList(name: listName);
  for (final name in itemNames) {
    await _driver.addItemViaRepo(parent.id, name);
  }
  await waitUntil(
    read: () => _driver.readItemsForList(parent.id),
    predicate: (items) =>
        itemNames.every((n) => items.any((i) => i.name == n)),
  );
  return parent;
}

/// Seeds a recipe list (isRecipe: true) with [itemNames] via the repository,
/// then waits until every seeded item is readable through `readItemsForList`
/// before returning. The parent recipe's presence is already confirmed by
/// `seedRecipe`.
Future<ShoppingList> seedRecipeWithItems({
  String? recipeName,
  required List<String> itemNames,
}) async {
  final recipe = await seedRecipe(name: recipeName);
  for (final name in itemNames) {
    await _driver.addItemViaRepo(recipe.id, name);
  }
  await waitUntil(
    read: () => _driver.readItemsForList(recipe.id),
    predicate: (items) =>
        itemNames.every((n) => items.any((i) => i.name == n)),
  );
  return recipe;
}

// ---------- Inspection ----------

Future<List<ShoppingItem>> currentItemsForList(String listId) =>
    _driver.readItemsForList(listId);

// ---------- Navigation / pump ----------

/// From the lists screen, opens [parent]'s items screen by tapping the row.
/// Waits for the AddItemBar field to render — a key unique to the items
/// screen, so the wait isn't satisfied by the still-mounted lists screen
/// during the route transition (the parent's name renders on both screens).
Future<void> openItemsScreen(WidgetTester tester, ShoppingList parent) async {
  await pumpUntilFound(tester, find.byKey(ValueKey('list_tile_${parent.id}')));
  await tester.tap(find.byKey(ValueKey('list_tile_${parent.id}')));
  await pumpUntilFound(tester, find.byKey(const ValueKey('add_item_field')));
}

/// Navigates back to the lists screen, clears the local items cache for
/// [parent], and navigates back into [parent]'s items screen.
///
/// Why the cache is cleared: `watchItems` emits the cached snapshot FIRST,
/// which may still reflect the pre-reorder `default_order` values (the
/// Supabase realtime echo can arrive after the test's pump budget). Clearing
/// the cache forces the re-opened screen to block on the live Supabase
/// snapshot (which reflects the committed writes) rather than serving stale
/// data, making the post-reopen visual assertion reliable.
Future<void> reopenItemsScreen(WidgetTester tester, ShoppingList parent) async {
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/lists');
  await pumpUntilFound(tester, find.text('Einkaufsliste'));
  // Allow Riverpod's autoDispose post-frame callback to fully clean up the items
  // providers before we navigate back. Without this pause the new items screen
  // re-subscribes to the not-yet-disposed provider, which may still hold the
  // pre-reorder stream value (realtime echoes can arrive later than pumpFor(4s)).
  await pumpFor(tester, const Duration(seconds: 2));
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove('$kPrefCachedItemsPrefix${parent.id}');
  await openItemsScreen(tester, parent);
}

/// Waits for an item row with title [name] to appear. Scoped to descendants
/// of a `ListTile` so the AddItemBar's `EditableText` (which can still hold
/// the just-typed value while the controller's clear runs asynchronously)
/// doesn't satisfy the wait — item rows render `name` inside a `ListTile.title`.
Future<void> waitForItemVisible(WidgetTester tester, String name,
    {Duration timeout = const Duration(seconds: 15)}) {
  return pumpUntilFound(
    tester,
    find.descendant(of: itemListTiles, matching: find.text(name)),
    timeout: timeout,
  );
}

/// Locator for the items screen's item-row tiles. Items render inside
/// `ListTile` widgets; everything else on the screen (AddItemBar, AppBar,
/// dialogs) uses other widget types.
final Finder itemListTiles = find.byType(ListTile);

Future<void> waitForItemGone(WidgetTester tester, String name,
    {Duration timeout = const Duration(seconds: 15)}) {
  return pumpUntilGone(
    tester,
    find.descendant(of: itemListTiles, matching: find.text(name)),
    timeout: timeout,
  );
}

// ---------- AddItemBar domain actions ----------

Future<void> typeIntoAddItemBar(WidgetTester tester, String name) async {
  await tester.enterText(find.byKey(const ValueKey('add_item_field')), name);
  await tester.pump();
}

Future<void> submitAddItem(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('add_item_submit')));
  await tester.pump();
}

// ---------- Per-item domain actions ----------

Future<void> tapCheckboxFor(WidgetTester tester, String itemName) async {
  final checkbox = find.descendant(
    of: find.ancestor(
        of: find.text(itemName), matching: find.byType(ListTile)),
    matching: find.byType(Checkbox),
  );
  await tester.tap(checkbox);
  await tester.pump();
}

Future<void> swipeItemToDelete(WidgetTester tester, String itemName) async {
  // #35: every item row (checked OR unchecked) is wrapped in a Dismissible that
  // swipes left-to-right (startToEnd) past a ~0.9 threshold. Drag the full-width
  // Dismissible by a large POSITIVE x-offset so the gesture reliably crosses the
  // high threshold — a drag anchored on the narrow row text would not. Falls
  // back to the row's ListTile when no Dismissible is present yet (e.g. before
  // #35 is implemented): the drag is then a harmless no-op so the downstream
  // 'item gone' assertion fails red rather than the driver throwing. A plain
  // drag (no velocity) past the threshold dismisses deterministically.
  final dismissible = find.ancestor(
    of: find.text(itemName),
    matching: find.byType(Dismissible),
  );
  final tile = find.ancestor(
    of: find.text(itemName),
    matching: find.byType(ListTile),
  );
  final target =
      dismissible.evaluate().isNotEmpty ? dismissible.first : tile.first;
  await tester.drag(target, const Offset(500, 0));
  await tester.pump();
}

/// Taps the "Rückgängig" (undo) action in the delete SnackBar, then pumps.
/// Waits for the action to render first so the tap never races the SnackBar's
/// entrance animation.
Future<void> tapUndoDelete(WidgetTester tester) async {
  await pumpUntilFound(tester, find.widgetWithText(SnackBarAction, 'Rückgängig'));
  await tester.tap(find.widgetWithText(SnackBarAction, 'Rückgängig'));
  await tester.pump();
}

/// Waits until the delete SnackBar (and its "Rückgängig" action) has
/// auto-dismissed, i.e. the undo window has closed and the deletion is permanent.
Future<void> waitForUndoSnackBarGone(WidgetTester tester,
        {Duration timeout = const Duration(seconds: 15)}) =>
    pumpUntilGone(
      tester,
      find.widgetWithText(SnackBarAction, 'Rückgängig'),
      timeout: timeout,
    );

/// Waits until [itemName] in [listId] is persisted as checked in the backend
/// (pumping the UI meanwhile), then lets the realtime UPDATE echo of that check
/// reach the subscribed stream and the resulting rebuild settle.
///
/// Use between checking an item and swipe-deleting it. Without it the test
/// swipes the instant the optimistic Dismissible appears — before the check's
/// realtime echo lands — so the echo's rebuild storm interleaves with the
/// delete and aborts the delete's provider invalidate, leaving the row on
/// screen. A real user never checks and swipe-deletes inside that echo window;
/// this restores realistic timing.
Future<void> waitForCheckSettled(
    WidgetTester tester, String listId, String itemName,
    {Duration timeout = const Duration(seconds: 15)}) async {
  final end = DateTime.now().add(timeout);
  var confirmed = false;
  while (DateTime.now().isBefore(end)) {
    final items = await _driver.readItemsForList(listId);
    final match = items.where((i) => i.name == itemName);
    if (match.isNotEmpty && match.first.isChecked) {
      confirmed = true;
      break;
    }
    await tester.pump(const Duration(milliseconds: 200));
  }
  if (!confirmed) {
    throw TestFailure('"$itemName" was not persisted as checked within $timeout');
  }
  await pumpFor(tester, const Duration(seconds: 2));
}

Future<void> longPressItemTile(WidgetTester tester, String itemName) async {
  await tester.longPress(find.text(itemName));
  await tester.pump();
}

/// Replaces the rename dialog field's text with [newName] and confirms.
Future<void> enterRenameAndConfirm(WidgetTester tester, String newName) async {
  await tester.enterText(
      find.byKey(const ValueKey('name_input_field')), newName);
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('name_input_submit')));
  await tester.pump();
}

Future<void> incrementQuantityFor(WidgetTester tester, String itemName) async {
  final row = find.ancestor(
    of: find.textContaining(itemName),
    matching: find.byType(ListTile),
  );
  await tester.tap(
    find.descendant(
        of: row, matching: find.widgetWithIcon(IconButton, Icons.add)),
  );
  await tester.pump();
}

Future<void> decrementQuantityFor(WidgetTester tester, String itemName) async {
  final row = find.ancestor(
    of: find.textContaining(itemName),
    matching: find.byType(ListTile),
  );
  await tester.tap(
    find.descendant(
        of: row, matching: find.widgetWithIcon(IconButton, Icons.remove)),
  );
  await tester.pump();
}

// ---------- Reorder ----------

/// Drags the unchecked-item handle at [fromIndex] by [by].
///
/// When [fromHandleEdge] is true, the drag starts from a point inside the
/// handle's enlarged touch target but ~18px to the left of the glyph centre —
/// outside the bare 24dp icon (±12dp horizontally), inside the enlarged ≥48dp
/// target (±24dp horizontally). This exercises the "reorder can be grabbed
/// from anywhere in the enlarged handle" behavior (issue #34). Uses a
/// horizontal offset to avoid the vertical clipping that a Row inside
/// ListTile.leading may impose on the SizedBox overflow.
/// Defaults to false: grab the glyph centre, as before.
Future<void> reorderItemByDrag(WidgetTester tester,
    {required int fromIndex,
    required Offset by,
    bool fromHandleEdge = false}) async {
  if (!fromHandleEdge) {
    // timedDrag sends many small incremental move events over 300 ms, which is
    // more reliable than a single large jump for triggering SliverReorderableList
    // drag recognition on a real device.
    await tester.timedDrag(
      find.byIcon(Icons.drag_handle).at(fromIndex),
      by,
      const Duration(milliseconds: 300),
    );
  } else {
    // Start the drag from a point inside the 48dp handle but outside the
    // 24dp icon glyph: shift horizontally by 18dp from the icon centre.
    // The SizedBox is 48dp wide, so ±18dp from centre is inside the box
    // but outside the bare ±12dp icon glyph area.  Horizontal offset avoids
    // the vertical clipping risk that a row inside ListTile.leading may
    // impose on the SizedBox's top/bottom overflow.
    final handle = find.byIcon(Icons.drag_handle).at(fromIndex);
    final start = tester.getCenter(handle) + const Offset(-18, 0);
    final gesture = await tester.startGesture(start);
    const steps = 10;
    final step = Offset(by.dx / steps, by.dy / steps);
    for (var i = 0; i < steps; i++) {
      await gesture.moveBy(step);
      await tester.pump(const Duration(milliseconds: 30));
    }
    await gesture.up();
  }
  // 4 s: reorderItems issues N sequential HTTP writes. On a live network
  // each round-trip can take 300–500 ms; 3 items = up to 1.5 s. Pad to 4 s.
  await pumpFor(tester, const Duration(seconds: 4));
}

Future<void> reorderItemsViaRepo(List<String> orderedIds) =>
    _driver.reorderItemsViaRepo(orderedIds);

/// Polls the repository (pumping meanwhile) until [firstId] sorts before
/// [secondId] by `default_order` — i.e. the reorder actually persisted.
///
/// `reorderItems` issues one HTTP write per item, so how long the whole batch
/// takes is a property of the network, not of the test. Reading the repository
/// once after a fixed pump asserts against whatever happened to have landed by
/// then, which is green on a fast connection and red on a slow CI emulator.
Future<void> waitForItemOrderPersisted(
  WidgetTester tester,
  String listId, {
  required String firstId,
  required String secondId,
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (true) {
    await tester.pump(const Duration(milliseconds: 100));
    final items = await _driver.readItemsForList(listId);
    final first = items.where((i) => i.id == firstId);
    final second = items.where((i) => i.id == secondId);
    if (first.isNotEmpty &&
        second.isNotEmpty &&
        first.first.defaultOrder < second.first.defaultOrder) {
      return;
    }
    if (DateTime.now().isAfter(end)) {
      throw TestFailure(
          'reorder did not persist within $timeout: expected item $firstId to '
          'have a lower default_order than $secondId');
    }
  }
}

// ---------- Search domain actions ----------

/// Opens the in-list search by tapping the AppBar search icon, then waits for
/// the search field to render. Keys (`item_search_button`, `item_search_field`,
/// `item_search_close`) are prescribed by the search plan.
Future<void> openItemSearch(WidgetTester tester) async {
  await pumpUntilFound(
      tester, find.byKey(const ValueKey('item_search_button')));
  await tester.tap(find.byKey(const ValueKey('item_search_button')));
  await tester.pump();
  await pumpUntilFound(
      tester, find.byKey(const ValueKey('item_search_field')));
}

/// Types [query] into the open search field; the list filters live as the
/// user types. `enterText` replaces the field's contents, so calling this
/// again with a new query swaps the active filter.
Future<void> typeInItemSearch(WidgetTester tester, String query) async {
  await tester.enterText(
      find.byKey(const ValueKey('item_search_field')), query);
  await tester.pump();
}

/// Closes the search via the AppBar close action, which clears the query and
/// restores the full list.
Future<void> closeItemSearch(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('item_search_close')));
  await tester.pump();
}

// ---------- Search assertions ----------

void expectSearchFieldVisible() {
  expect(find.byKey(const ValueKey('item_search_field')), findsOneWidget);
}

/// Asserts the search UI is collapsed: the field is gone and the search icon
/// is back in the AppBar.
void expectSearchClosed() {
  expect(find.byKey(const ValueKey('item_search_field')), findsNothing);
  expect(find.byKey(const ValueKey('item_search_button')), findsOneWidget);
}

Future<void> waitForNoMatchesMessage(WidgetTester tester) =>
    pumpUntilFound(tester, find.text('Keine Treffer'));

/// Reorder is enabled only by drag handles on the unchecked sliver. With a
/// query active the unchecked items render in a non-reorderable list, so no
/// handle is present.
void expectReorderHandlesVisible() {
  expect(find.byIcon(Icons.drag_handle), findsWidgets);
}

void expectReorderHandlesHidden() {
  expect(find.byIcon(Icons.drag_handle), findsNothing);
}

/// Asserts [upper] currently renders above [lower] on screen.
void expectItemAbove(WidgetTester tester, String upper, String lower) {
  expect(
    tester.getTopLeft(find.text(upper)).dy,
    lessThan(tester.getTopLeft(find.text(lower)).dy),
    reason: '"$upper" should render above "$lower"',
  );
}

/// Polls until [upper] settles above [lower], or [timeout] elapses. Subsumes
/// the 250 ms optimistic-check hold and the realtime echo when a checked item
/// migrates from the unchecked sliver to the checked sliver.
Future<void> waitForItemAbove(WidgetTester tester, String upper, String lower,
    {Duration timeout = const Duration(seconds: 15)}) async {
  await pumpUntil(
    tester,
    () {
      final u = find.text(upper);
      final l = find.text(lower);
      if (u.evaluate().isEmpty || l.evaluate().isEmpty) return false;
      return tester.getTopLeft(u).dy < tester.getTopLeft(l).dy;
    },
    timeout: timeout,
    reason: '"$upper" did not settle above "$lower" within $timeout',
  );
}

/// Waits for the swipe-to-delete affordance (a `Dismissible`) to wrap
/// [itemName]. Since #35 every item row gets one, regardless of checked state.
Future<void> waitForSwipeAffordance(WidgetTester tester, String itemName) =>
    pumpUntilFound(
      tester,
      find.ancestor(
        of: find.text(itemName),
        matching: find.byType(Dismissible),
      ),
    );

// ---------- Overflow / import-list domain actions ----------

Future<void> openOverflowMenu(WidgetTester tester) async {
  final button = find.byType(PopupMenuButton<String>);
  // Right after a route push the AppBar (and this button) can still be sliding
  // in from the right edge; wait until it's actually on-screen before tapping
  // so the tap doesn't miss. Timeout-bounded — fails loud rather than hanging.
  await pumpUntilHittable(tester, button);
  await tester.tap(button);
  await tester.pump();
}

Future<void> tapImportListMenuItem(WidgetTester tester) async {
  await pumpUntilFound(tester, find.text('Liste importieren'));
  await tester.tap(find.text('Liste importieren'));
  await tester.pump();
}

/// Waits for [listName] to appear inside the import AlertDialog, then taps it.
///
/// The dialog's scroll view is hunted rather than merely pumped: it lists every
/// recipe followed by every list, and a seeded row sorts last, so on an account
/// with enough real recipes the target starts below the dialog's fold.
Future<void> pickListFromImportDialog(WidgetTester tester, String listName) async {
  final itemInDialog = find.descendant(
    of: find.byType(AlertDialog),
    matching: find.text(listName),
  );
  final dialogScrollView = find.descendant(
    of: find.byType(AlertDialog),
    matching: find.byType(Scrollable),
  );
  await pumpUntilFoundScrolling(tester, itemInDialog, dialogScrollView);
  await tester.tap(itemInDialog);
  await tester.pump();
}
