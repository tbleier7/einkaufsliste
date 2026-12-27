import 'package:einkaufsliste/core/item_providers.dart';
import 'package:einkaufsliste/core/item_repository.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:einkaufsliste/presentation/item_tile.dart';
import 'package:einkaufsliste/presentation/items_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockItemRepository extends Mock implements ItemRepository {}

ShoppingItem _item({
  required String id,
  required String name,
  bool isChecked = false,
  int defaultOrder = 0,
}) =>
    ShoppingItem(
      id: id,
      listId: 'list-1',
      name: name,
      isChecked: isChecked,
      addedBy: 'user-1',
      defaultOrder: defaultOrder,
      createdAt: DateTime(2024),
    );

Widget _host({
  required MockItemRepository repo,
  required List<ShoppingItem> items,
}) {
  return ProviderScope(
    overrides: [
      itemRepositoryProvider.overrideWith((ref) async => repo),
      itemsStreamProvider('list-1').overrideWith(
        (ref) => Stream.value(items),
      ),
    ],
    child: const MaterialApp(
      home: ItemsScreen(listId: 'list-1', listName: 'Test'),
    ),
  );
}

Finder _searchButton = find.byKey(const ValueKey('item_search_button'));
Finder _searchField = find.byKey(const ValueKey('item_search_field'));
Finder _searchClose = find.byKey(const ValueKey('item_search_close'));

void main() {
  late MockItemRepository repo;

  setUp(() {
    repo = MockItemRepository();
    when(() => repo.reorderItems(any())).thenAnswer((_) async {});
    when(() => repo.toggleCheck(any(), any())).thenAnswer((_) async {});
    when(() => repo.deleteItem(any())).thenAnswer((_) async {});
    when(() => repo.addItem(any(), any())).thenAnswer((_) async {});
  });

  testWidgets('tapping the search icon reveals a search field', (tester) async {
    final items = [_item(id: 'a', name: 'Milch', defaultOrder: 0)];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    expect(_searchButton, findsOneWidget);
    expect(_searchField, findsNothing);

    await tester.tap(_searchButton);
    await tester.pumpAndSettle();

    expect(_searchField, findsOneWidget);
  });

  testWidgets('typing "il" leaves only "Milch" of ["Milch","Mehl"]',
      (tester) async {
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Mehl', defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    await tester.tap(_searchButton);
    await tester.pumpAndSettle();

    await tester.enterText(_searchField, 'il');
    await tester.pumpAndSettle();

    expect(find.text('Milch'), findsOneWidget);
    expect(find.text('Mehl'), findsNothing);
  });

  testWidgets('uppercase query "MILCH" still matches "Milch"', (tester) async {
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Mehl', defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    await tester.tap(_searchButton);
    await tester.pumpAndSettle();

    await tester.enterText(_searchField, 'MILCH');
    await tester.pumpAndSettle();

    expect(find.text('Milch'), findsOneWidget);
    expect(find.text('Mehl'), findsNothing);
  });

  testWidgets('"kase" does not match "Käse" (umlauts exact)', (tester) async {
    final items = [_item(id: 'a', name: 'Käse', defaultOrder: 0)];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    await tester.tap(_searchButton);
    await tester.pumpAndSettle();

    await tester.enterText(_searchField, 'kase');
    await tester.pumpAndSettle();

    expect(find.text('Käse'), findsNothing);

    await tester.enterText(_searchField, 'käse');
    await tester.pumpAndSettle();

    expect(find.text('Käse'), findsOneWidget);
  });

  testWidgets(
      'a query matching a checked and an unchecked item keeps both, '
      'unchecked above checked', (tester) async {
    final items = [
      _item(id: 'a', name: 'Brot', isChecked: false, defaultOrder: 0),
      _item(id: 'b', name: 'Brötchen', isChecked: true, defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    await tester.tap(_searchButton);
    await tester.pumpAndSettle();

    await tester.enterText(_searchField, 'Br');
    await tester.pumpAndSettle();

    expect(find.text('Brot'), findsOneWidget);
    expect(find.text('Brötchen'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Brot')).dy,
      lessThan(tester.getTopLeft(find.text('Brötchen')).dy),
    );
  });

  testWidgets('tapping close clears the query and restores all rows',
      (tester) async {
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Mehl', defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    await tester.tap(_searchButton);
    await tester.pumpAndSettle();
    await tester.enterText(_searchField, 'il');
    await tester.pumpAndSettle();
    expect(find.text('Mehl'), findsNothing);

    await tester.tap(_searchClose);
    await tester.pumpAndSettle();

    expect(_searchField, findsNothing);
    expect(_searchButton, findsOneWidget);
    expect(find.text('Milch'), findsOneWidget);
    expect(find.text('Mehl'), findsOneWidget);
    expect(find.byType(ItemTile), findsNWidgets(2));
  });

  testWidgets('an active query removes the reorder drag handles',
      (tester) async {
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Mehl', defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    // Two unchecked items render reorder handles when not filtering.
    expect(find.byIcon(Icons.drag_handle), findsWidgets);

    await tester.tap(_searchButton);
    await tester.pumpAndSettle();
    await tester.enterText(_searchField, 'il');
    await tester.pumpAndSettle();

    expect(find.text('Milch'), findsOneWidget);
    expect(find.byIcon(Icons.drag_handle), findsNothing);
  });

  testWidgets('clearing the query restores the reorder drag handles',
      (tester) async {
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Mehl', defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    await tester.tap(_searchButton);
    await tester.pumpAndSettle();
    await tester.enterText(_searchField, 'il');
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.drag_handle), findsNothing);

    await tester.tap(_searchClose);
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.drag_handle), findsWidgets);
  });

  testWidgets(
      'toggling a filtered row keeps it visible and routes through the repo',
      (tester) async {
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Mehl', defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    // The matching row, scoped to its ListTile (the search field also holds
    // the typed text "Milch", so an unscoped find.text would match twice).
    final milchRow = find.descendant(
      of: find.byType(ListTile),
      matching: find.text('Milch'),
    );

    await tester.tap(_searchButton);
    await tester.pumpAndSettle();
    await tester.enterText(_searchField, 'Milch');
    await tester.pumpAndSettle();
    expect(milchRow, findsOneWidget);
    expect(find.text('Mehl'), findsNothing);

    // Tap the checkbox of the only matching, filtered row.
    final checkbox = find.descendant(
      of: find.ancestor(
        of: milchRow,
        matching: find.byType(ListTile),
      ),
      matching: find.byType(Checkbox),
    );
    await tester.tap(checkbox);
    await tester.pumpAndSettle();

    // The toggle is delegated to the repository (write-through), and the row
    // still matches the query so it remains visible.
    verify(() => repo.toggleCheck('a', false)).called(1);
    expect(milchRow, findsOneWidget);
  });

  testWidgets(
      'a query matching no item shows "Keine Treffer" and no ItemTile; '
      'clearing the query restores the rows', (tester) async {
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Mehl', defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    await tester.tap(_searchButton);
    await tester.pumpAndSettle();
    await tester.enterText(_searchField, 'zzz');
    await tester.pumpAndSettle();

    expect(find.text('Keine Treffer'), findsOneWidget);
    expect(find.byType(ItemTile), findsNothing);
    // The search field stays open so the user can revise the query.
    expect(_searchField, findsOneWidget);

    await tester.tap(_searchClose);
    await tester.pumpAndSettle();

    expect(find.text('Keine Treffer'), findsNothing);
    expect(find.byType(ItemTile), findsNWidgets(2));
  });

  testWidgets('an empty list with no query shows the empty state, '
      'not "Keine Treffer"', (tester) async {
    await tester.pumpWidget(_host(repo: repo, items: const []));
    await tester.pumpAndSettle();

    expect(find.text('Noch keine Artikel.'), findsOneWidget);
    expect(find.text('Keine Treffer'), findsNothing);
  });
}
