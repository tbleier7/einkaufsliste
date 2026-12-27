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

  late ShoppingList recipe;
  late ShoppingList target;
  late String mealName, sugarName, butterName;

  setUp(() async {
    mealName = uniqueTestName('Mehl');
    sugarName = uniqueTestName('Zucker');
    butterName = uniqueTestName('Butter');
    recipe = await seedRecipeWithItems(
      recipeName: uniqueTestName('import_recipe'),
      itemNames: [mealName, sugarName, butterName],
    );
    target = await seedList(name: uniqueTestName('import_target'));
  });

  tearDown(() async {
    await cleanupListById(recipe.id);
    await cleanupListById(target.id);
  });

  testWidgets(
    'user can open overflow menu, pick a recipe, '
    'and see its items appear in the target list',
    (tester) async {
      await launchAppOnListsScreen(tester);
      await openItemsScreen(tester, target);

      await openOverflowMenu(tester);
      await tapImportListMenuItem(tester);

      await pumpUntilFound(tester, find.text('Importieren'));
      await pickListFromImportDialog(tester, recipe.name);

      await pumpUntilFound(tester, find.text('Liste importiert'),
          timeout: const Duration(seconds: 15));
      await waitForItemVisible(tester, mealName);
      await waitForItemVisible(tester, sugarName);
      await waitForItemVisible(tester, butterName);

      final items = await currentItemsForList(target.id);
      expect(items.length, equals(3));
      expect(
        items.map((i) => i.name),
        containsAll([mealName, sugarName, butterName]),
      );
    },
  );
}
