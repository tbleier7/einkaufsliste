import 'package:einkaufsliste/core/item_providers.dart';
import 'package:einkaufsliste/core/item_repository.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:einkaufsliste/presentation/items_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockItemRepository extends Mock implements ItemRepository {}

ShoppingItem _item({required String id, required String name}) => ShoppingItem(
      id: id,
      listId: 'list-1',
      name: name,
      isChecked: false,
      addedBy: 'user-1',
      defaultOrder: 0,
      createdAt: DateTime(2024),
    );

Widget _host({
  required MockItemRepository repo,
  required List<ShoppingItem> items,
}) {
  return ProviderScope(
    overrides: [
      itemRepositoryProvider.overrideWith((ref) async => repo),
      itemsStreamProvider('list-1').overrideWith((ref) => Stream.value(items)),
    ],
    child: const MaterialApp(
      home: ItemsScreen(listId: 'list-1', listName: 'Test'),
    ),
  );
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byType(PopupMenuButton<String>));
  await tester.pumpAndSettle();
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
  });

  testWidgets('"Liste leeren" appears in overflow menu when list has items',
      (tester) async {
    final items = [_item(id: 'a', name: 'Milch')];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    await _openMenu(tester);

    expect(find.text('Liste leeren'), findsOneWidget);
  });

  testWidgets('"Liste leeren" is disabled when the list is empty',
      (tester) async {
    await tester.pumpWidget(_host(repo: repo, items: const []));
    await tester.pumpAndSettle();

    await _openMenu(tester);

    expect(find.text('Liste leeren'), findsOneWidget);

    final menuItem = tester.widget<PopupMenuItem<String>>(
      find.ancestor(
        of: find.text('Liste leeren'),
        matching: find.byType(PopupMenuItem<String>),
      ),
    );
    expect(menuItem.enabled, isFalse);
  });

  testWidgets('"Liste leeren" is enabled when the list has items',
      (tester) async {
    final items = [_item(id: 'a', name: 'Milch')];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    await _openMenu(tester);

    final menuItem = tester.widget<PopupMenuItem<String>>(
      find.ancestor(
        of: find.text('Liste leeren'),
        matching: find.byType(PopupMenuItem<String>),
      ),
    );
    expect(menuItem.enabled, isTrue);
  });

  testWidgets('tapping "Liste leeren" shows confirmation dialog',
      (tester) async {
    final items = [_item(id: 'a', name: 'Milch')];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    await _openMenu(tester);
    await tester.tap(find.text('Liste leeren'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('canceling dialog does not call clearList', (tester) async {
    final items = [_item(id: 'a', name: 'Milch')];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    await _openMenu(tester);
    await tester.tap(find.text('Liste leeren'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();

    verifyNever(() => repo.clearList(any()));
  });

  testWidgets('confirming dialog calls clearList with the correct listId',
      (tester) async {
    final items = [_item(id: 'a', name: 'Milch')];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    await _openMenu(tester);
    await tester.tap(find.text('Liste leeren'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Leeren'));
    await tester.pumpAndSettle();

    verify(() => repo.clearList('list-1')).called(1);
  });
}
