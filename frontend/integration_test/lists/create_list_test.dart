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

  testWidgets(
      'user can create a new list from the lists screen, and the new name appears in the picker',
      (tester) async {
    final newListName = uniqueTestName('create');

    try {
      await launchAppOnListsScreen(tester);

      await openCreateListDialog(tester);
      await enterListName(tester, newListName);
      await submitCreateList(tester);

      await waitForListVisible(tester, newListName);
    } finally {
      final orphans =
          (await currentLists()).where((l) => l.name == newListName);
      await cleanupListsByIds(orphans.map((l) => l.id));
    }
  });
}
