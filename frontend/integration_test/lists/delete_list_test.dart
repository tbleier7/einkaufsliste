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

  late ShoppingList seeded;

  setUp(() async {
    seeded = await seedList(name: uniqueTestName('delete'));
  });

  tearDown(() async {
    await cleanupListById(seeded.id);
  });

  testWidgets(
      'user can swipe a list to delete it, and the row disappears from the picker and from the backing store',
      (tester) async {
    await launchAppOnListsScreen(tester);
    await waitForListVisible(tester, seeded.name);

    await swipeListToDelete(tester, seeded.name);
    await confirmDismiss(tester);

    await waitForListGone(tester, seeded.name);

    // The UI drops the row optimistically before the backend delete resolves,
    // so poll the backing store until it reflects the deletion rather than
    // reading it once (which races the round-trip).
    final remaining = await waitForListAbsentFromBackend(tester, seeded.id);
    expect(
      remaining.where((l) => l.id == seeded.id),
      isEmpty,
      reason: 'deleted list must not still exist in the backing store',
    );
  });
}
