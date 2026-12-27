import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dsl/lists_dsl.dart';
import '../test_helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await signInTestUser();
    await SharedPreferences.getInstance();
  });
  tearDownAll(signOutTestUser);

  late List<ShoppingList> seeded;

  setUp(() async {
    seeded = await seedListsInOrder([
      uniqueTestName('reorder_A'),
      uniqueTestName('reorder_B'),
    ]);
  });

  tearDown(() async {
    await cleanupListsByIds(seeded.map((l) => l.id));
  });

  testWidgets(
      'user can drag a list to a new position, and the new order persists after reopening the screen',
      (tester) async {
    final listA = seeded[0];
    final listB = seeded[1];

    await launchAppOnListsScreen(tester);
    await waitForListVisible(tester, listA.name);
    await waitForListVisible(tester, listB.name);

    // Drag B's handle up far enough to swap with A. Dragging the *lower* row
    // upwards rather than the upper row downwards keeps the gesture away from
    // the bottom viewport edge: the seeded pair sorts last, so a downward drag
    // from there runs into ReorderableListView's auto-scroll.
    await reorderListByDrag(tester, name: listB.name, by: const Offset(0, -150));

    // Re-launch the app from a fresh root so we observe the backend-confirmed
    // order, not the optimistic frame. After dragging B above A, the persisted
    // order should render B above A — gated on the rendered order so the
    // assertion does not race the realtime re-emit (issue #33).
    await reopenListsScreen(tester);
    await waitForListVisible(tester, listA.name);
    await waitForListVisible(tester, listB.name);
    await waitForListAbove(tester, listB.name, listA.name);
  });

  testWidgets(
      'user can start the reorder drag from the edge of the enlarged handle '
      '(off the glyph) and the new order persists after reopening the screen',
      (tester) async {
    final listA = seeded[0];
    final listB = seeded[1];

    await launchAppOnListsScreen(tester);
    await waitForListVisible(tester, listA.name);
    await waitForListVisible(tester, listB.name);

    // Grab B's handle off the icon glyph — inside the enlarged target only.
    // Before the handle is enlarged this point misses the 24dp icon and no
    // reorder starts (issue #34).
    await reorderListByDrag(tester,
        name: listB.name, by: const Offset(0, -150), fromHandleEdge: true);

    // After the off-glyph drag of B above A, the persisted order should render
    // B above A — gated on the rendered order, not racing the re-emit (#33).
    await reopenListsScreen(tester);
    await waitForListVisible(tester, listA.name);
    await waitForListVisible(tester, listB.name);
    await waitForListAbove(tester, listB.name, listA.name);
  });
}
