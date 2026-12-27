import 'package:einkaufsliste/core/market_catalog/market_catalog.dart';
import 'package:einkaufsliste/presentation/items_screen.dart';
import 'package:einkaufsliste/presentation/market_sort_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test_helpers.dart';

class MarketSortDriver {
  const MarketSortDriver();

  Future<void> seedMarket(String name) async {
    final container = ProviderContainer();
    try {
      final catalog = container.read(marketCatalogRepositoryProvider);
      await catalog.createMarket(name);
      final market = (await catalog.readMarkets()).singleWhere(
        (m) => m.name == name,
      );
      await catalog.saveCategory(
        market,
        name: 'Obst',
        description: '',
        examples: 'Apfel',
      );
    } finally {
      container.dispose();
    }
  }

  Future<void> openList(
    WidgetTester tester,
    String listId, {
    required Future<void> Function() beforeAssignment,
    required bool failAssignment,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          marketSorterProvider.overrideWithValue(
            MarketSorter((_, market, names) async {
              await beforeAssignment();
              if (failAssignment) throw const FormatException('Test outage');
              return [
                for (final name in names)
                  if (name == 'Apfel') market.categories.single.id else null,
              ];
            }),
          ),
        ],
        child: MaterialApp(home: ItemsScreen(listId: listId)),
      ),
    );
  }

  Future<void> chooseMarket(WidgetTester tester, String? market) async {
    await _tap(tester, find.byType(PopupMenuButton<String>));
    await _tap(tester, find.text('Nach Markt sortieren'));
    final dialog = find.byType(MarketSortDialog);
    if (market == null) {
      await _tap(
        tester,
        find.descendant(of: dialog, matching: find.text('Abbrechen')),
      );
      await pumpUntilGone(tester, dialog);
      return;
    }
    final option = find.descendant(of: dialog, matching: find.text(market));
    await pumpUntilFound(tester, option);
    await tester.ensureVisible(option);
    await _tap(tester, option);
  }

  Future<void> expectNotice(WidgetTester tester, String message) =>
      pumpUntilHittable(tester, find.textContaining(message));

  Future<void> dismissNotice(WidgetTester tester) =>
      _tap(tester, find.text('OK'));

  Future<void> _tap(WidgetTester tester, Finder finder) async {
    final target = finder.hitTestable();
    await pumpUntilHittable(tester, target);
    await tester.tap(target);
    await tester.pump();
  }
}
