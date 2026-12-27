import 'package:einkaufsliste/app/app.dart';
import 'package:einkaufsliste/core/constants.dart';
import 'package:einkaufsliste/core/list_repository.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/core/supabase_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test_helpers.dart' show pumpUntilFound, pumpUntilFoundScrolling;

/// Protocol Driver for the lists feature.
///
/// Owns every UI gesture (taps, drags, text entry) and every repository-direct
/// call that DSL helpers in `integration_test/dsl/lists_dsl.dart` need.
/// Tests must never call into this class directly — they go through the DSL,
/// which expresses intent in the language of the problem domain.
class ListDriver {
  ListDriver._();

  static final ListDriver instance = ListDriver._();

  ListRepository get _repo => ListRepository(supabase);

  // ---------- Repository-direct seed / teardown / inspection ----------

  Future<ShoppingList> createListViaRepo(String name,
          {bool isRecipe = false}) =>
      _repo.createList(name, isRecipe: isRecipe);

  /// Idempotent — swallows errors so a tearDown can call this even when the
  /// UI under test has already deleted the row.
  Future<void> deleteListViaRepo(String id) async {
    try {
      await _repo.deleteList(id);
    } catch (_) {}
  }

  Future<void> reorderListsViaRepo(List<String> orderedIds) =>
      _repo.reorderLists(orderedIds);

  /// Stamps [orderedIds] with strictly increasing `sort_position` values that
  /// sort *after* every pre-existing row.
  ///
  /// Deliberately NOT [reorderListsViaRepo]: the `save_list_sort_order` RPC
  /// renumbers the ids it is given from zero, and the account's real lists
  /// already occupy `sort_position` 0..N. That produced *ties*, and
  /// `order('sort_position')` has no tiebreaker, so Postgres was free to return
  /// a seeded row and a real row in either order — different orders on the seed
  /// read-back, the realtime emit, and the post-reopen read. Basing the stamp on
  /// epoch-seconds (exactly what `createList` does for a genuinely new list)
  /// keeps seeded rows uniquely ordered and below the user's own data.
  Future<void> stampSortPositionsAfterExisting(List<String> orderedIds) async {
    final base = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    for (var i = 0; i < orderedIds.length; i++) {
      await supabase
          .from(kTableShoppingLists)
          .update({'sort_position': base + i}).eq('id', orderedIds[i]);
    }
  }

  Future<List<ShoppingList>> readMyLists() => _repo.readMyListsRest();

  Future<List<ShoppingList>> readMyRecipes() => _repo.readMyRecipesRest();

  // ---------- App host ----------

  Future<void> pumpAppHost(WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: App()));
  }

  // ---------- UI gestures on the lists screen ----------

  Future<void> tapCreateListFab(WidgetTester tester) async {
    final readyButton = find.byWidgetPredicate(
      (widget) =>
          widget is FloatingActionButton &&
          widget.key == const ValueKey('create_list_fab') &&
          widget.onPressed != null,
    ).hitTestable();
    await pumpUntilFound(tester, readyButton,
        timeout: const Duration(seconds: 20));
    await tester.tap(readyButton);
  }

  Future<void> typeIntoCreateDialogField(
      WidgetTester tester, String text) async {
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, text);
  }

  Future<void> tapCreateDialogSubmit(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Erstellen'));
  }

  Future<void> swipeRowLeftByText(WidgetTester tester, String rowText) async {
    await tester.drag(find.text(rowText), const Offset(-500, 0));
  }

  Future<void> tapDeleteConfirmButton(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Löschen'));
  }

  /// Drags the reorder handle belonging to the row titled [rowText].
  ///
  /// Scoped to the row rather than taken by position: `find.byIcon(...).at(n)`
  /// indexes the handles that are currently *built*, which on an account with
  /// real lists is not the seeded row — the test would silently drag one of the
  /// user's own lists and then assert about the seeded pair.
  Future<void> dragHandleForRow(
      WidgetTester tester, String rowText, Offset offset,
      {bool fromEdge = false}) async {
    final handle = find.descendant(
      of: find.ancestor(of: find.text(rowText), matching: find.byType(ListTile)),
      matching: find.byIcon(Icons.drag_handle),
    );
    // Default: grab the glyph centre. When [fromEdge], grab the handle ~18px
    // above the glyph centre: outside the bare 24dp icon (which spans centre
    // ±12), but inside an enlarged ≥48dp target (which spans centre ±24).
    // Proves the drag starts from anywhere in the enlarged hit area, not only
    // on the glyph (issue #34).
    final start = fromEdge
        ? tester.getCenter(handle) + const Offset(0, -18)
        : tester.getCenter(handle);
    // Incremental moves (like tester.timedDrag) are far more reliable than a
    // single tester.drag jump for triggering ReorderableListView drag
    // recognition on a real device — a one-shot jump frequently fails to
    // engage the recognizer, so the row never reorders.
    final gesture = await tester.startGesture(start);
    const steps = 10;
    final step = Offset(offset.dx / steps, offset.dy / steps);
    for (var i = 0; i < steps; i++) {
      await gesture.moveBy(step);
      await tester.pump(const Duration(milliseconds: 30));
    }
    await gesture.up();
  }

  Future<void> tapRecipesIcon(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Rezepte'));
  }

  /// Returns a context attached to the currently-rendered Scaffold —
  /// suitable for calling top-level functions (e.g. `importPdf`)
  /// that need a `BuildContext` outside a widget callback.
  BuildContext anyMountedContext(WidgetTester tester) {
    return tester.element(find.byType(Scaffold).first);
  }

  // ---------- PDF import preview screen ----------

  Future<void> tapConfirmImportButton(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('confirm_import_button')));
  }

  /// Taps the "OK" button of the import-error `AlertDialog` — the sole
  /// acknowledgement action on `importPdf`'s refusal dialogs.
  Future<void> tapImportErrorDialogOkButton(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(TextButton, 'OK'));
  }

  Finder confirmImportButtonFinder() =>
      find.byKey(const ValueKey('confirm_import_button'));

  /// Number of parsed item rows the preview will show.
  ///
  /// The preview body is a lazy `ListView.builder`, so counting built
  /// `ListTile` widgets only sees the rows currently in the viewport. The
  /// row count is instead read from the builder delegate's `childCount`
  /// (i.e. the parsed-item count the screen was given), which is independent
  /// of how many rows happen to be scrolled into view on a given device.
  int countPreviewItemRows() {
    final listView = find.byType(ListView).evaluate().single.widget as ListView;
    final delegate = listView.childrenDelegate as SliverChildBuilderDelegate;
    final count = delegate.childCount;
    if (count != null) return count;
    // Fallback for a non-builder delegate: count built tiles.
    return find.byType(ListTile).evaluate().length;
  }

  /// Scrolls the preview ListView until the row with [itemName] is built and
  /// visible, so an off-screen row in the lazy list can be asserted on.
  ///
  /// Uses the shared bounded scroll-hunt rather than
  /// `scrollUntilVisible` + `pumpAndSettle`: with a Supabase realtime stream
  /// alive on the route below, the tree may never settle, and `pumpAndSettle`
  /// then blocks for its full 10-minute default before throwing — several of
  /// those in one run is how a ~17-minute CI job turns into a ~60-minute one.
  Future<void> scrollPreviewToItem(WidgetTester tester, String itemName) {
    return pumpUntilFoundScrolling(
      tester,
      find.text(itemName),
      find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
  }
}
