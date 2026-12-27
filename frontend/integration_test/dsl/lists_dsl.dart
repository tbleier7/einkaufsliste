import 'dart:convert';
import 'dart:io';

import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/presentation/recipes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider/path_provider.dart';

import '../drivers/list_driver.dart';
import '../seed_namespace.dart';
import '../test_helpers.dart';

/// Domain-language helpers used by lists/* acceptance tests.
///
/// Tests express intent — *"the user creates a list named X"*, *"the user
/// swipes a list to delete it"* — by calling functions in this file. Every UI
/// gesture is delegated to [ListDriver]; every repository operation is
/// delegated to [ListDriver] too. Tests must never reach for `find.*`,
/// `tester.tap`, or repository methods directly.

final _driver = ListDriver.instance;

/// Generates a unique throwaway test name scoped to the current run's
/// [seedNamespace]. Every seeded row carries the namespace so the two-step
/// sweep in [sweepTestOrphans] can distinguish this run's rows from those of
/// concurrently-running CI runs.
String uniqueTestName(String prefix) => buildUniqueTestName(prefix);

// ---------- Seeding & teardown ----------

/// Seeds a throwaway list via the repository and waits until the row is
/// readable through the same channel the UI reads (`readMyLists`), so the
/// first `waitForListVisible` call is never racing realtime replication.
Future<ShoppingList> seedList({String? name}) async {
  final list =
      await _driver.createListViaRepo(name ?? uniqueTestName('seed'));
  await waitUntil<List<ShoppingList>>(
    read: _driver.readMyLists,
    predicate: (lists) => lists.any((l) => l.id == list.id),
  );
  return list;
}

/// Seeds a throwaway recipe via the repository and waits until the row is
/// readable through the same channel the UI reads (`readMyRecipes`), so the
/// first `waitForListVisible` call is never racing realtime replication.
Future<ShoppingList> seedRecipe({String? name}) async {
  final recipe = await _driver.createListViaRepo(
      name ?? uniqueTestName('recipe'),
      isRecipe: true);
  await waitUntil<List<ShoppingList>>(
    read: _driver.readMyRecipes,
    predicate: (recipes) => recipes.any((r) => r.id == recipe.id),
  );
  return recipe;
}

/// Seeds [names] in order, stamps a strictly increasing `sort_position` on them
/// so the initial render is deterministic (back-to-back inserts inside the same
/// second would otherwise tie on the epoch-seconds default), and confirms all
/// seeded ids are readable through `readMyLists` before returning.
///
/// The stamp sorts the seeded rows *after* the account's real lists — see
/// [ListDriver.stampSortPositionsAfterExisting] for why renumbering from zero
/// was wrong.
Future<List<ShoppingList>> seedListsInOrder(List<String> names) async {
  final seeded = <ShoppingList>[];
  for (final n in names) {
    seeded.add(await _driver.createListViaRepo(n));
  }
  await _driver
      .stampSortPositionsAfterExisting(seeded.map((l) => l.id).toList());
  final ids = seeded.map((l) => l.id).toSet();
  await waitUntil<List<ShoppingList>>(
    read: _driver.readMyLists,
    predicate: (lists) => ids.every((id) => lists.any((l) => l.id == id)),
  );
  return seeded;
}

Future<void> cleanupListById(String id) => _driver.deleteListViaRepo(id);

Future<void> cleanupListsByIds(Iterable<String> ids) async {
  for (final id in ids) {
    await _driver.deleteListViaRepo(id);
  }
}

Future<List<ShoppingList>> currentLists() => _driver.readMyLists();

Future<List<ShoppingList>> currentRecipes() => _driver.readMyRecipes();

// ---------- Navigation / pump ----------

/// Pumps the real `App` widget and waits for the lists screen title to render.
Future<void> launchAppOnListsScreen(WidgetTester tester,
    {Duration timeout = const Duration(seconds: 15)}) async {
  await _driver.pumpAppHost(tester);
  await pumpUntilFound(tester, find.text('Einkaufsliste'), timeout: timeout);
}

/// The scroll view backing the lists surface *and* the recipes surface — both
/// render exactly one [ReorderableListView], so this resolves unambiguously on
/// either screen.
///
/// Deliberately not `.first`-filtered: a `.first` finder throws StateError out
/// of `evaluate()` while the screen is still showing its loading spinner, and
/// [pumpUntilFoundScrolling] needs to be able to see "nothing yet" and keep
/// pumping. It takes the first match itself.
final Finder listsScrollView = find.descendant(
  of: find.byType(ReorderableListView),
  matching: find.byType(Scrollable),
);

/// Waits until the row named [name] is on screen, scrolling the list to find
/// it. Seeded rows sort last (see [pumpUntilFoundScrolling]), so on an account
/// with enough real lists or recipes to fill a screen the seeded row starts
/// below the fold and a pump-only wait would never see it.
Future<void> waitForListVisible(WidgetTester tester, String name,
    {Duration timeout = const Duration(seconds: 15)}) async {
  await pumpUntilFoundScrolling(tester, find.text(name), listsScrollView,
      timeout: timeout);
}

Future<void> waitForListGone(WidgetTester tester, String name,
    {Duration timeout = const Duration(seconds: 15)}) async {
  await pumpUntilGone(tester, find.text(name), timeout: timeout);
}

Future<void> waitForRecipesScreen(WidgetTester tester,
    {Duration timeout = const Duration(seconds: 10)}) async {
  await pumpUntilFound(tester, find.text('Rezepte'), timeout: timeout);
}

// ---------- Create-list domain actions ----------

Future<void> openCreateListDialog(WidgetTester tester) async {
  await _driver.tapCreateListFab(tester);
  await pumpUntilFound(tester, find.text('Neue Liste'));
}

Future<void> enterListName(WidgetTester tester, String name) async {
  await _driver.typeIntoCreateDialogField(tester, name);
  await tester.pump();
}

Future<void> submitCreateList(WidgetTester tester) async {
  await _driver.tapCreateDialogSubmit(tester);
  await pumpUntilGone(tester, find.text('Neue Liste'));
}

// ---------- Delete-list domain actions ----------

Future<void> swipeListToDelete(WidgetTester tester, String name) async {
  await _driver.swipeRowLeftByText(tester, name);
  await pumpUntilFound(tester, find.text('Liste löschen?'));
}

Future<void> confirmDismiss(WidgetTester tester) async {
  await _driver.tapDeleteConfirmButton(tester);
  await pumpUntilGone(tester, find.text('Liste löschen?'));
}

// ---------- Reorder domain action ----------

/// Drags the list named [name] by [by], grabbing that row's own reorder handle.
///
/// Identified by name rather than by row index: the seeded rows sort after the
/// account's real lists, so index 0 is one of the user's lists, not a seeded
/// one.
///
/// When [fromHandleEdge] is true, the drag starts from a point inside the
/// handle's enlarged touch target but off the icon glyph — exercising the
/// "reorder can be grabbed from anywhere in the enlarged handle" behavior
/// (issue #34). Defaults to false: grab the glyph centre, as before.
Future<void> reorderListByDrag(WidgetTester tester,
    {required String name,
    required Offset by,
    bool fromHandleEdge = false}) async {
  await _driver.dragHandleForRow(tester, name, by, fromEdge: fromHandleEdge);
  await pumpFor(tester, const Duration(milliseconds: 500));
}

/// Forces the lists provider stream to re-emit, so post-reorder assertions
/// observe the repository-confirmed order rather than the optimistic frame.
/// Re-launches the app from a fresh root.
Future<void> reopenListsScreen(WidgetTester tester) async {
  await launchAppOnListsScreen(tester);
}

/// Waits until the list named [upperName] renders above [lowerName], throwing
/// [TestFailure] if the order does not hold within [timeout].
///
/// After a reorder + reopen, the lists provider re-emits asynchronously through
/// the realtime channel. Under full-suite load (issue #33) the reordered
/// snapshot can arrive a few frames *after* both rows are first visible, so an
/// immediate top-position comparison races the re-emit. Gating on the rendered
/// order — not a fixed delay — returns the instant the persisted order paints
/// and survives a slow CI emulator.
Future<void> waitForListAbove(
    WidgetTester tester, String upperName, String lowerName,
    {Duration timeout = const Duration(seconds: 15)}) async {
  await pumpUntil(
    tester,
    () {
      final upper = find.text(upperName);
      final lower = find.text(lowerName);
      if (upper.evaluate().isEmpty || lower.evaluate().isEmpty) return false;
      return tester.getTopLeft(upper).dy < tester.getTopLeft(lower).dy;
    },
    timeout: timeout,
    reason: 'Expected "$upperName" to render above "$lowerName" within '
        '$timeout (issue #33: persisted reorder did not paint in time)',
  );
}

// ---------- Recipes navigation ----------

Future<void> tapRecipesButton(WidgetTester tester) async {
  await _driver.tapRecipesIcon(tester);
}

// ---------- PDF fixture staging ----------

/// Loads the bundled fixture PDF from Flutter assets and writes it to the
/// device's temporary directory. Returns the absolute on-device path.
///
/// [assetName] must be declared as a flutter asset in `pubspec.yaml`.
Future<String> stagePdfFixtureOnDevice(String assetName,
    {String? recipeName}) async {
  final byteData =
      await rootBundle.load('integration_test/fixtures/$assetName');
  final dir = await getTemporaryDirectory();
  final fileName = recipeName == null ? assetName : '$recipeName.pdf';
  final path = '${dir.path}/$fileName';
  final file = File(path);
  await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
  return path;
}

// ---------- PDF import preview domain actions ----------

/// Bypasses the system file picker (which `integration_test` cannot drive)
/// by invoking the real `importPdf` flow directly with [stagedPath]. Waits
/// for the preview screen to render before returning.
Future<void> openPdfImportPreviewFor(
    WidgetTester tester, String stagedPath) async {
  final ctx = _driver.anyMountedContext(tester);
  await importPdf(ctx, stagedPath);
  await pumpUntilFound(tester, _driver.confirmImportButtonFinder());
}

/// Writes bytes that are not a readable PDF to the device's temporary
/// directory and returns the absolute on-device path — a file the PDF
/// library will refuse to open.
Future<String> stageUnreadablePdfOnDevice() async {
  final dir = await getTemporaryDirectory();
  final path = '${dir.path}/kaputt.pdf';
  final file = File(path);
  await file.writeAsBytes(utf8.encode('kein PDF'), flush: true);
  return path;
}

/// Attempts to import [stagedPath] via `importPdf` and expects it to be
/// refused with the "PDF nicht lesbar" dialog: waits for the dialog, dismisses
/// it via "OK", waits for it to close, and asserts no preview opened.
Future<void> attemptPdfImportExpectingRefusal(
    WidgetTester tester, String stagedPath) async {
  final ctx = _driver.anyMountedContext(tester);
  await importPdf(ctx, stagedPath);
  await pumpUntilFound(tester, find.text('PDF nicht lesbar'));
  await _driver.tapImportErrorDialogOkButton(tester);
  await pumpUntilGone(tester, find.text('PDF nicht lesbar'));
  expect(_driver.confirmImportButtonFinder(), findsNothing);
}

/// Scrolls the preview until [itemName]'s row is visible. The preview body is
/// a lazy `ListView.builder`, so a row past the viewport must be scrolled into
/// view before [expectPreviewContainsItem] can find it.
Future<void> scrollPreviewToItem(WidgetTester tester, String itemName) =>
    _driver.scrollPreviewToItem(tester, itemName);

/// Asserts [itemName] appears exactly once in the import preview.
void expectPreviewContainsItem(WidgetTester tester, String itemName) {
  expect(find.text(itemName), findsOneWidget,
      reason: 'PDF import preview should contain item "$itemName"');
}

/// Asserts [itemName] does not appear in the import preview.
void expectPreviewNotContainsItem(WidgetTester tester, String itemName) {
  expect(find.text(itemName), findsNothing,
      reason: 'PDF import preview should not contain item "$itemName"');
}

/// Asserts the import preview shows exactly [count] parsed item rows.
void expectPreviewItemCount(WidgetTester tester, int count) {
  expect(_driver.countPreviewItemRows(), count,
      reason: 'PDF import preview should show exactly $count item rows');
}

/// Asserts the import preview is showing at least one parsed item.
void expectPreviewShowsItems(WidgetTester tester) {
  expect(_driver.confirmImportButtonFinder(), findsOneWidget,
      reason: 'PDF import preview screen should be rendered');
  expect(_driver.countPreviewItemRows(), greaterThan(0),
      reason: 'PDF import preview should show at least one parsed item');
}

Future<void> confirmPdfImport(WidgetTester tester) async {
  await _driver.tapConfirmImportButton(tester);
  // The preview screen only unmounts after `_confirm` finishes its backend
  // round-trip (create list + add items) and navigates away. Waiting on its
  // AppBar title disappearing is therefore a reliable "import is fully
  // persisted" anchor.
  await pumpUntilGone(tester, find.text('PDF importieren'),
      timeout: const Duration(seconds: 20));
}

/// Polls the recipes repository until a recipe with [name] appears, or throws
/// [TestFailure] if [timeout] elapses first. Returns only the recipes matching
/// [name] (not the whole snapshot), so callers can collect exactly the imported
/// rows. Used after confirming an import so the assertion isn't racing the
/// realtime catch-up.
Future<List<ShoppingList>> waitForRecipeNamed(String name,
    {Duration timeout = const Duration(seconds: 15)}) async {
  final all = await waitUntil<List<ShoppingList>>(
    read: _driver.readMyRecipes,
    predicate: (recipes) => recipes.any((r) => r.name == name),
    timeout: timeout,
  );
  return all.where((r) => r.name == name).toList();
}

/// Polls the lists repository until the list with [id] is gone, returning the
/// snapshot once it is absent, or throws [TestFailure] if [timeout] elapses
/// first. Swipe-delete removes the row from the UI optimistically before the
/// backend delete round-trip resolves, so a one-shot backing-store read races
/// the delete; this waits for the backend to actually reflect the deletion.
///
/// Crucially it pumps [tester] between backend reads. The backend DELETE is
/// dispatched from the row's `Dismissible.onDismissed`, which only fires once
/// the dismiss animation completes — i.e. only while frames are being pumped.
/// The previous pump-less poll could freeze the tree after the row went
/// visually absent (so `waitForListGone` had already returned) but *before*
/// `onDismissed` dispatched the delete; the delete then never fired and the row
/// lingered in the backend until teardown — the intermittent full-suite
/// `delete_list` flake. Pumping each iteration lets `onDismissed` run, then
/// confirms the deletion landed.
Future<List<ShoppingList>> waitForListAbsentFromBackend(
    WidgetTester tester, String id,
    {Duration timeout = const Duration(seconds: 15)}) async {
  final end = DateTime.now().add(timeout);
  while (true) {
    await tester.pump(const Duration(milliseconds: 100));
    final lists = await _driver.readMyLists();
    if (lists.every((l) => l.id != id)) return lists;
    if (DateTime.now().isAfter(end)) {
      throw TestFailure(
          'list $id still present in the backing store after $timeout — the '
          'backend delete was never reflected (Dismissible.onDismissed may not '
          'have fired)');
    }
  }
}
