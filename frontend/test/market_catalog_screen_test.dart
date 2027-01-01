import 'dart:async';

import 'package:einkaufsliste/core/market_catalog/market_catalog.dart';
import 'package:einkaufsliste/presentation/market_catalog_screen.dart';
import 'package:einkaufsliste/presentation/reorderable_drag_handle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('category form requires a name and saves all details', (
    tester,
  ) async {
    final repository = _Catalog();
    await _open(tester, repository);
    await tester.tap(find.byTooltip('Kategorie hinzufügen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(find.text('Bitte einen Namen eingeben.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'Kühlregal');
    await tester.enterText(find.byType(TextFormField).at(1), 'Gekühlte Wurst');
    await tester.enterText(find.byType(TextFormField).at(2), 'Salami, Joghurt');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(find.text('Kühlregal'), findsOneWidget);
    expect(
      find.text('Gekühlte Wurst\nBeispiele: Salami, Joghurt'),
      findsOneWidget,
    );
  });

  testWidgets('dropped order survives a delayed write and a stale read', (
    tester,
  ) async {
    final write = Completer<void>();
    final repository = _Catalog()..addDrinks();
    await _open(tester, repository);
    repository
      ..beforeMove = write.future
      ..nextRead = repository.market;

    await _dragDrinksAboveFruit(tester);
    _expectAbove(tester, 'Getränke', 'Obst');
    expect(repository.market.categories.first.name, 'Obst');

    write.complete();
    await tester.pumpAndSettle();
    _expectAbove(tester, 'Getränke', 'Obst');
    expect(repository.market.categories.first.name, 'Getränke');
    expect(find.byType(ReorderableDragStartListener), findsNothing);

    await tester.tap(find.byTooltip('Aktualisieren'));
    await tester.pumpAndSettle();
    _expectAbove(tester, 'Getränke', 'Obst');
    expect(find.byType(ReorderableDragStartListener), findsNWidgets(2));

    repository.addDairy();
    await tester.tap(find.byTooltip('Aktualisieren'));
    await tester.pumpAndSettle();
    expect(find.text('Kühlregal'), findsOneWidget);
  });

  testWidgets('a failed category move restores the confirmed order', (
    tester,
  ) async {
    final write = Completer<void>();
    final repository = _Catalog()
      ..addDrinks()
      ..beforeMove = write.future;
    await _open(tester, repository);

    await _dragDrinksAboveFruit(tester);
    _expectAbove(tester, 'Getränke', 'Obst');

    write.completeError(StateError('write failed'));
    await tester.pumpAndSettle();
    _expectAbove(tester, 'Obst', 'Getränke');
    expect(
      find.text('Die Änderung konnte nicht gespeichert werden.'),
      findsOneWidget,
    );
    expect(find.byType(ReorderableDragStartListener), findsNWidgets(2));
  });

  testWidgets('a conflicting change refreshes the market and reports it', (
    tester,
  ) async {
    final repository = _Catalog();
    await _open(tester, repository);
    await tester.tap(find.byTooltip('Kategorie hinzufügen'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Kühlregal');
    repository.addDrinks();
    repository.conflictOnSave = true;
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Der Markt wurde inzwischen geändert. Bitte versuche es erneut.',
      ),
      findsOneWidget,
    );
    expect(find.text('Getränke'), findsOneWidget);
    expect(find.text('Kühlregal'), findsNothing);
  });
}

Future<void> _dragDrinksAboveFruit(WidgetTester tester) async {
  final handle = find.descendant(
    of: find.widgetWithText(ListTile, 'Getränke'),
    matching: find.byType(ReorderableDragHandle),
  );
  final gesture = await tester.startGesture(tester.getCenter(handle));
  for (var step = 0; step < 10; step++) {
    await gesture.moveBy(const Offset(0, -9));
    await tester.pump(const Duration(milliseconds: 30));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

void _expectAbove(WidgetTester tester, String first, String second) {
  expect(
    tester.getTopLeft(find.text(first)).dy,
    lessThan(tester.getTopLeft(find.text(second)).dy),
  );
}

Future<void> _open(WidgetTester tester, _Catalog repository) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        marketCatalogRepositoryProvider.overrideWithValue(repository),
        marketCatalogProvider.overrideWith(
          (ref) => Stream.fromFuture(repository.readMarkets()),
        ),
      ],
      child: const MaterialApp(home: MarketCatalogScreen(marketId: 'market')),
    ),
  );
  await tester.pumpAndSettle();
}

class _Catalog extends Fake implements MarketCatalogRepository {
  final _categories = [
    const MarketCategory(
      id: 'fruit',
      name: 'Obst',
      description: '',
      examples: '',
    ),
  ];
  bool conflictOnSave = false;
  Future<void>? beforeMove;
  Market? nextRead;
  int _revision = 0;

  Market get market => Market(
    id: 'market',
    name: 'Rewe',
    categories: _categories,
    revision: _revision,
  );

  void addDrinks() => _categories.add(
    const MarketCategory(
      id: 'drinks',
      name: 'Getränke',
      description: '',
      examples: '',
    ),
  );

  void addDairy() {
    _categories.add(
      const MarketCategory(
        id: 'dairy',
        name: 'Kühlregal',
        description: '',
        examples: '',
      ),
    );
    _revision++;
  }

  @override
  Future<List<Market>> readMarkets() async {
    final snapshot = nextRead ?? market;
    nextRead = null;
    return [snapshot];
  }

  @override
  Future<void> saveCategory(
    Market market, {
    String? categoryId,
    required String name,
    required String description,
    required String examples,
  }) async {
    if (conflictOnSave) throw const MarketChanged();
    _categories.add(
      MarketCategory(
        id: 'new-category',
        name: name,
        description: description,
        examples: examples,
      ),
    );
  }

  @override
  Future<void> moveCategory(Market market, int from, int to) async {
    await beforeMove;
    final moved = _categories.removeAt(from);
    _categories.insert(to, moved);
    _revision++;
  }
}
