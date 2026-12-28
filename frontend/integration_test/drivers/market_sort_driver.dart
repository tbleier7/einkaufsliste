import 'package:einkaufsliste/core/market_catalog/market_catalog.dart';
import 'package:einkaufsliste/presentation/items_screen.dart';
import 'package:einkaufsliste/presentation/market_sort_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test_helpers.dart';

class MarketSortDriver {
  const MarketSortDriver();

  Future<void> addCategory(String name) async {
    final container = ProviderContainer();
    try {
      final catalog = container.read(marketCatalogRepositoryProvider);
      final market = (await catalog.readMarkets()).singleWhere(
        (m) => m.name == name,
      );
      await catalog.saveCategory(
        market,
        name: 'Backwaren',
        description: '',
        examples: '',
      );
    } finally {
      container.dispose();
    }
  }

  Future<void> seedMarket(String name, {bool live = false}) async {
    final container = ProviderContainer();
    try {
      final catalog = container.read(marketCatalogRepositoryProvider);
      await catalog.createMarket(name);
      Future<Market> current() async =>
          (await catalog.readMarkets()).singleWhere((m) => m.name == name);
      await catalog.saveCategory(
        await current(),
        name: 'Obst',
        description: '',
        examples: live ? '' : 'Apfel',
      );
      if (live) {
        await catalog.saveCategory(
          await current(),
          name: 'Kühlregal',
          description: '',
          examples: 'Salami',
        );
        await catalog.saveCategory(
          await current(),
          name: 'Getränke',
          description: '',
          examples: '',
        );
      }
    } finally {
      container.dispose();
    }
  }

  Future<void> openList(
    WidgetTester tester,
    String listId, {
    required Future<void> Function() beforeAssignment,
    required bool failAssignment,
    required bool live,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (!live)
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
      pumpUntilHittable(
        tester,
        find.textContaining(message),
        timeout: const Duration(seconds: 25),
      );

  Future<void> dismissNotice(WidgetTester tester) =>
      _tap(tester, find.text('OK'));

  Future<void> _tap(WidgetTester tester, Finder finder) async {
    final target = finder.hitTestable();
    await pumpUntilHittable(tester, target);
    await tester.tap(target);
    await tester.pump();
  }
}
