import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../dsl/items_dsl.dart';
import '../dsl/market_catalog_dsl.dart';
import '../dsl/market_sort_dsl.dart';
import '../test_helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await signInTestUser(sweepOrphans: false);
    await verifyTestCatalogAccess();
  });
  tearDownAll(signOutTestUser);

  testWidgets('cancelling market selection preserves the order', (tester) async {
    final list = await seedListWithItems(itemNames: ['Batterien', 'Apfel']);
    addTearDown(() => cleanupListById(list.id));
    final before = await currentItemsForList(list.id);
    var assignmentRequests = 0;
    await openListForMarketSort(
      tester,
      list.id,
      duringAssignment: () async {
        assignmentRequests++;
      },
    );

    await cancelMarketSelection(tester);
    expect(assignmentRequests, 0);
    expect(await currentItemsForList(list.id), unorderedEquals(before));
  });

  testWidgets(
    'explicit sort saves a shared order and reports unassigned items',
    (tester) async {
      final market = uniqueTestName('Marktsortierung');
      addTearDown(() => cleanUpTestMarkets({market}));
      await seedSortableMarket(market);
      final list = await seedListWithItems(itemNames: ['Batterien', 'Apfel']);
      addTearDown(() => cleanupListById(list.id));
      final initial = await currentItemsForList(list.id);
      await reorderItemsViaRepo([
        for (final name in ['Batterien', 'Apfel'])
          initial.singleWhere((item) => item.name == name).id,
      ]);
      await openListForMarketSort(tester, list.id);
      await waitForItemAbove(tester, 'Batterien', 'Apfel');

      await sortByMarket(tester, market);
      await expectMarketSortNotice(
        tester,
        'Bitte manuell einsortieren:\n• Batterien',
      );
      final sorted = (await currentItemsForList(list.id))
        ..sort((a, b) => a.defaultOrder.compareTo(b.defaultOrder));
      expect(sorted.map((item) => item.name), ['Apfel', 'Batterien']);
      await dismissMarketSortNotice(tester);
      await waitForItemAbove(tester, 'Apfel', 'Batterien');
    },
  );

  testWidgets('assignment failure preserves the stored order', (tester) async {
    final market = uniqueTestName('Marktausfall');
    addTearDown(() => cleanUpTestMarkets({market}));
    await seedSortableMarket(market);
    final list = await seedListWithItems(itemNames: ['Batterien', 'Apfel']);
    addTearDown(() => cleanupListById(list.id));
    final before = await currentItemsForList(list.id);
    await openListForMarketSort(tester, list.id, failAssignment: true);

    await sortByMarket(tester, market);
    await expectMarketSortNotice(tester, 'KI nicht verfügbar');
    expect(await currentItemsForList(list.id), unorderedEquals(before));
  });

  testWidgets('sort refuses to overwrite an edit during assignment', (
    tester,
  ) async {
    final market = uniqueTestName('Marktkonflikt');
    addTearDown(() => cleanUpTestMarkets({market}));
    await seedSortableMarket(market);
    final list = await seedListWithItems(itemNames: ['Batterien', 'Apfel']);
    addTearDown(() => cleanupListById(list.id));
    final before = await currentItemsForList(list.id);
    final item = before.firstWhere((item) => item.name == 'Batterien');
    await openListForMarketSort(
      tester,
      list.id,
      duringAssignment: () => renameMarketSortItem(item.id, 'Briefumschläge'),
    );

    await sortByMarket(tester, market);
    await expectMarketSortNotice(tester, 'Liste oder Markt wurden geändert');
    final after = await currentItemsForList(list.id);
    expect(
      {for (final item in after) item.id: item.defaultOrder},
      {for (final item in before) item.id: item.defaultOrder},
    );
    expect(
      after.map((item) => item.name),
      unorderedEquals(['Briefumschläge', 'Apfel']),
    );
  });
}
