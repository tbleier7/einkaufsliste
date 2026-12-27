import 'package:einkaufsliste/core/item_providers.dart';
import 'package:einkaufsliste/core/item_repository.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:einkaufsliste/presentation/items_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockItemRepository extends Mock implements ItemRepository {}

ShoppingItem _item({required String id, required String listId}) =>
    ShoppingItem(
      id: id,
      listId: listId,
      name: 'Artikel',
      isChecked: false,
      addedBy: 'user-1',
      defaultOrder: 0,
      createdAt: DateTime(2024),
    );

Widget _screen({
  required MockItemRepository repo,
  required String listId,
  required String listName,
  List<ShoppingItem> items = const [],
}) {
  return ProviderScope(
    overrides: [
      itemRepositoryProvider.overrideWith((ref) async => repo),
      itemsStreamProvider(listId).overrideWith((ref) => Stream.value(items)),
    ],
    child: MaterialApp(
      home: ItemsScreen(listId: listId, listName: listName),
    ),
  );
}

void main() {
  late MockItemRepository repo;

  setUp(() {
    repo = MockItemRepository();
    when(() => repo.reorderItems(any())).thenAnswer((_) async {});
    when(() => repo.toggleCheck(any(), any())).thenAnswer((_) async {});
    when(() => repo.deleteItem(any())).thenAnswer((_) async {});
    when(() => repo.addItem(any(), any())).thenAnswer((_) async {});
    when(() => repo.clearList(any())).thenAnswer((_) async {});
    when(() => repo.importListIntoList(any(), any())).thenAnswer((_) async {});
  });

  group('#25 AC9: items screen is identical from list or recipe', () {
    testWidgets('AppBar title shows listName for a regular list', (tester) async {
      await tester.pumpWidget(_screen(
        repo: repo,
        listId: 'list-1',
        listName: 'Wocheneinkauf',
        items: [_item(id: 'i1', listId: 'list-1')],
      ));
      await tester.pumpAndSettle();

      expect(find.text('Wocheneinkauf'), findsOneWidget);
    });

    testWidgets('AppBar title shows listName for a recipe', (tester) async {
      await tester.pumpWidget(_screen(
        repo: repo,
        listId: 'recipe-1',
        listName: 'Spaghetti Bolognese',
        items: [_item(id: 'i2', listId: 'recipe-1')],
      ));
      await tester.pumpAndSettle();

      expect(find.text('Spaghetti Bolognese'), findsOneWidget);
    });

    testWidgets('overflow menu has same actions for a list', (tester) async {
      await tester.pumpWidget(_screen(
        repo: repo,
        listId: 'list-1',
        listName: 'Wocheneinkauf',
        items: [_item(id: 'i1', listId: 'list-1')],
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();

      expect(find.text('Liste importieren'), findsOneWidget);
      expect(find.text('Liste leeren'), findsOneWidget);
    });

    testWidgets('overflow menu has same actions for a recipe', (tester) async {
      await tester.pumpWidget(_screen(
        repo: repo,
        listId: 'recipe-1',
        listName: 'Spaghetti Bolognese',
        items: [_item(id: 'i2', listId: 'recipe-1')],
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();

      expect(find.text('Liste importieren'), findsOneWidget);
      expect(find.text('Liste leeren'), findsOneWidget);
    });

    testWidgets('no recipe-specific badge or subtitle for a recipe', (tester) async {
      await tester.pumpWidget(_screen(
        repo: repo,
        listId: 'recipe-1',
        listName: 'Spaghetti Bolognese',
        items: [_item(id: 'i2', listId: 'recipe-1')],
      ));
      await tester.pumpAndSettle();

      // No recipe label, chip, or secondary text should exist.
      expect(find.text('Rezept'), findsNothing);
      expect(find.byType(Chip), findsNothing);
    });

    testWidgets('no recipe-specific badge or subtitle for a list', (tester) async {
      await tester.pumpWidget(_screen(
        repo: repo,
        listId: 'list-1',
        listName: 'Wocheneinkauf',
        items: [_item(id: 'i1', listId: 'list-1')],
      ));
      await tester.pumpAndSettle();

      expect(find.text('Rezept'), findsNothing);
      expect(find.byType(Chip), findsNothing);
    });
  });
}
