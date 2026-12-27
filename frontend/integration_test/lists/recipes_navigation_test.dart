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

  late ShoppingList seededRecipe;

  setUp(() async {
    seededRecipe = await seedRecipe(name: uniqueTestName('recipe'));
  });

  tearDown(() async {
    await cleanupListById(seededRecipe.id);
  });

  testWidgets(
      'user can tap the recipes button to navigate to /recipes and see a seeded recipe-flagged list',
      (tester) async {
    await launchAppOnListsScreen(tester);

    await tapRecipesButton(tester);
    await waitForRecipesScreen(tester);

    await waitForListVisible(tester, seededRecipe.name);
  });
}
