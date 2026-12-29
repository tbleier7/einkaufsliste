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

  if (const bool.fromEnvironment('LIVE_MARKET_AI')) {
    testWidgets('Workers AI sorts by the selected market via Supabase', (
      tester,
    ) async {
      final market = uniqueTestName('WorkersAI');
      addTearDown(() => cleanUpTestMarkets({market}));
      await seedSortableMarket(market, live: true);
      const names = ['Salami', 'Batterien', 'Apfel', 'Mineralwasser'];
      final list = await seedListWithItems(itemNames: names);
      addTearDown(() => cleanupListById(list.id));
      final initial = await currentItemsForList(list.id);
      await reorderItemsViaRepo([
        for (final name in names)
          initial.singleWhere((item) => item.name == name).id,
      ]);
      await addCheckedMilk(list.id);
      await openListForMarketSort(tester, list.id, live: true);
      await waitForItemAbove(tester, 'Salami', 'Apfel');
      await waitForItemAbove(tester, 'Mineralwasser', '3× Milch');
      final before = await currentItemsForList(list.id);
      await sortByMarket(tester, market);
      await expectMarketSortNotice(tester, 'Nicht zugeordnet');
      await expectMarketSortNotice(
        tester,
        'Bitte manuell einsortieren:\n• Batterien',
      );
      final sorted = (await currentItemsForList(list.id))
        ..sort((a, b) => a.defaultOrder.compareTo(b.defaultOrder));
      expect(sorted.map((i) => i.name), [
        'Apfel',
        'Salami',
        'Mineralwasser',
        'Batterien',
        'Milch',
      ]);
      for (final item in sorted) {
        final original = before.singleWhere((i) => i.id == item.id);
        expect(item, original.copyWith(defaultOrder: item.defaultOrder));
      }
      expect(sorted.last.quantity, 3);
      expect(sorted.last.isChecked, isTrue);
      await dismissMarketSortNotice(tester);
      await waitForItemAbove(tester, 'Apfel', 'Salami');
      await reorderItemByDrag(tester, fromIndex: 0, by: const Offset(0, 150));
      await waitForItemOrderPersisted(
        tester,
        list.id,
        firstId: sorted[1].id,
        secondId: sorted[0].id,
      );
      final second = uniqueTestName('Zweitmarkt');
      addTearDown(() => cleanUpTestMarkets({second}));
      await seedSortableMarket(second, live: true);
      await sortByMarket(tester, second);
      await expectMarketSortNotice(tester, 'Nicht zugeordnet');
      expect(await currentItemsForList(list.id), unorderedEquals(sorted));
      await dismissMarketSortNotice(tester);
      await waitForItemAbove(tester, 'Apfel', 'Salami');
    });
  }

  testWidgets('cancelling market selection preserves the order', (
    tester,
  ) async {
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
    await expectMarketSortNotice(tester, 'Marktsortierung fehlgeschlagen');
    await expectMarketSortNotice(tester, 'ungültige Antwort');
    expect(find.textContaining('Bitte manuell einsortieren'), findsNothing);
    expect(find.textContaining('• Apfel'), findsNothing);
    expect(await currentItemsForList(list.id), unorderedEquals(before));
  });

  testWidgets('no matches have a separate notice and preserve the order', (
    tester,
  ) async {
    final market = uniqueTestName('Ohne Zuordnung');
    addTearDown(() => cleanUpTestMarkets({market}));
    await seedSortableMarket(market);
    final list = await seedListWithItems(itemNames: ['Batterien', 'Umschläge']);
    addTearDown(() => cleanupListById(list.id));
    final before = await currentItemsForList(list.id);
    await openListForMarketSort(tester, list.id);

    await sortByMarket(tester, market);
    await expectMarketSortNotice(tester, 'Keine Artikel zugeordnet');
    await expectMarketSortNotice(tester, 'keinen offenen Artikel');
    expect(find.textContaining('Bitte manuell einsortieren'), findsNothing);
    expect(await currentItemsForList(list.id), unorderedEquals(before));
  });

  testWidgets('category edit during assignment cancels the save', (
    tester,
  ) async {
    final market = uniqueTestName('Kategorieänderung');
    addTearDown(() => cleanUpTestMarkets({market}));
    await seedSortableMarket(market);
    final list = await seedListWithItems(itemNames: ['Batterien', 'Apfel']);
    addTearDown(() => cleanupListById(list.id));
    final before = await currentItemsForList(list.id);
    await openListForMarketSort(
      tester,
      list.id,
      duringAssignment: () => addBakeryCategory(market),
    );
    await sortByMarket(tester, market);
    await expectMarketSortNotice(tester, 'Liste oder Markt wurden geändert');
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
