import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../dsl/items_dsl.dart';
import '../dsl/market_catalog_dsl.dart';
import '../test_helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await signInTestUser(sweepOrphans: false);
    await verifyTestCatalogAccess();
  });
  tearDownAll(signOutTestUser);

  final rewe = uniqueTestName('Rewe');
  final renamed = uniqueTestName('Rewe Mitte');
  final aldi = uniqueTestName('Aldi');
  tearDown(() => cleanUpTestMarkets({rewe, renamed, aldi}));

  testWidgets(
    'market and category edits persist without reordering shopping items',
    (tester) async {
      final list = await seedListWithItems(itemNames: ['Salami', 'Apfel']);
      addTearDown(() => cleanupListById(list.id));
      final items = await currentItemsForList(list.id);
      await reorderItemsViaRepo(items.reversed.map((item) => item.id).toList());
      final original = await currentItemsForList(list.id);

      await openMarketCatalog(tester);
      await addMarket(tester, rewe);
      await addMarket(tester, aldi);
      await renameMarket(tester, rewe, renamed);
      await openMarket(tester, aldi);
      await deleteMarket(tester, aldi);
      await openMarket(tester, renamed);

      await saveCategory(tester, name: 'Obst');
      await saveCategory(tester, name: 'Kühlregal');
      const description = 'Gekühlte Produkte einschließlich abgepackter Wurst';
      const examples = 'Salami, Joghurt';
      await saveCategory(
        tester,
        existingName: 'Kühlregal',
        name: 'Kühlregal',
        description: description,
        examples: examples,
      );
      await moveCategoryAbove(tester, 'Kühlregal', 'Obst');

      await openMarketCatalog(tester, restart: true);
      await openMarket(tester, renamed);
      await expectCategory(tester, 'Kühlregal', description, examples);
      await expectCategoryOrder(tester, 'Kühlregal', 'Obst');
      await deleteCategory(tester, 'Obst');
      await deleteMarket(tester, renamed);

      // The fetch has no ORDER BY. Item equality includes the stored position.
      expect(await currentItemsForList(list.id), unorderedEquals(original));
    },
  );
}
