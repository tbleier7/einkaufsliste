import 'package:einkaufsliste/core/item_providers.dart';
import 'package:einkaufsliste/core/item_repository.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:einkaufsliste/presentation/item_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockItemRepository extends Mock implements ItemRepository {}

ShoppingItem _item({
  String id = 'item-1',
  String name = 'Milch',
  bool isChecked = false,
  int quantity = 1,
}) =>
    ShoppingItem(
      id: id,
      listId: 'list-1',
      name: name,
      isChecked: isChecked,
      addedBy: 'user-1',
      defaultOrder: 0,
      createdAt: DateTime(2024),
      quantity: quantity,
    );

Widget _host({
  required ItemRepository repo,
  required ShoppingItem item,
  VoidCallback? onToggle,
  bool? checkboxOverride,
}) {
  return ProviderScope(
    overrides: [
      itemRepositoryProvider.overrideWith((ref) async => repo),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: ItemTile(
          item: item,
          onToggle: onToggle,
          checkboxOverride: checkboxOverride,
        ),
      ),
    ),
  );
}

void main() {
  late MockItemRepository repo;

  setUp(() {
    repo = MockItemRepository();
    when(() => repo.deleteItem(any(), listId: any(named: 'listId')))
        .thenAnswer((_) async {});
    when(() => repo.renameItem(any(), any())).thenAnswer((_) async {});
    when(() => repo.setQuantity(any(), any())).thenAnswer((_) async {});
  });

  testWidgets('tapping the checkbox invokes onToggle on unchecked item',
      (tester) async {
    var toggled = 0;
    final item = _item(id: 'a', isChecked: false);
    await tester.pumpWidget(
      _host(repo: repo, item: item, onToggle: () => toggled++),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();

    expect(toggled, 1);
    verifyNever(() => repo.toggleCheck(any(), any()));
  });

  testWidgets('tapping the checkbox invokes onToggle on checked item',
      (tester) async {
    var toggled = 0;
    final item = _item(id: 'b', isChecked: true);
    await tester.pumpWidget(
      _host(repo: repo, item: item, onToggle: () => toggled++),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();

    expect(toggled, 1);
    verifyNever(() => repo.toggleCheck(any(), any()));
  });

  testWidgets('checkbox is disabled when onToggle is null', (tester) async {
    final item = _item(id: 'c', isChecked: false);
    await tester.pumpWidget(_host(repo: repo, item: item));
    await tester.pumpAndSettle();

    final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
    expect(checkbox.onChanged, isNull);
  });

  testWidgets('checked item renders the name with line-through', (tester) async {
    final item = _item(isChecked: true);
    await tester.pumpWidget(_host(repo: repo, item: item));
    await tester.pumpAndSettle();

    final text = tester.widget<Text>(find.text('Milch'));
    expect(text.style?.decoration, TextDecoration.lineThrough);
  });

  testWidgets('unchecked item renders the name without line-through',
      (tester) async {
    final item = _item(isChecked: false);
    await tester.pumpWidget(_host(repo: repo, item: item));
    await tester.pumpAndSettle();

    final text = tester.widget<Text>(find.text('Milch'));
    expect(text.style?.decoration, isNot(TextDecoration.lineThrough));
  });

  testWidgets('swipe-to-dismiss deletes the item (left-to-right)', (tester) async {
    final item = _item(id: 'swipe-me', isChecked: true);
    await tester.pumpWidget(_host(repo: repo, item: item));
    await tester.pumpAndSettle();

    await tester.fling(find.byType(Dismissible), const Offset(500, 0), 1000);
    await tester.pumpAndSettle();

    verify(() => repo.deleteItem('swipe-me', listId: any(named: 'listId')))
        .called(1);
  });

  testWidgets('quantity > 1 shows count in title', (tester) async {
    final item = _item(quantity: 3);
    await tester.pumpWidget(_host(repo: repo, item: item));
    await tester.pumpAndSettle();

    expect(find.text('3× Milch'), findsOneWidget);
  });

  testWidgets('tapping + increments quantity', (tester) async {
    final item = _item(id: 'item-1', quantity: 2);
    await tester.pumpWidget(_host(repo: repo, item: item));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    verify(() => repo.setQuantity('item-1', 3)).called(1);
  });

  testWidgets('tapping - decrements quantity', (tester) async {
    final item = _item(id: 'item-1', quantity: 2);
    await tester.pumpWidget(_host(repo: repo, item: item));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.remove));
    await tester.pumpAndSettle();

    verify(() => repo.setQuantity('item-1', 1)).called(1);
  });

  testWidgets('minus button is disabled when quantity is 1', (tester) async {
    final item = _item(quantity: 1);
    await tester.pumpWidget(_host(repo: repo, item: item));
    await tester.pumpAndSettle();

    final removeButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.remove),
    );
    expect(removeButton.onPressed, isNull);
  });

  testWidgets(
      'shows human-readable snackbar when deleteItem throws StateError',
      (tester) async {
    when(() => repo.deleteItem(any(), listId: any(named: 'listId')))
        .thenThrow(StateError('deleteItem: backend deleted 0 rows'));

    final item = _item(id: 'fail-item', isChecked: true);
    await tester.pumpWidget(_host(repo: repo, item: item));
    await tester.pumpAndSettle();

    await tester.fling(find.byType(Dismissible), const Offset(500, 0), 1000);
    await tester.pumpAndSettle();

    // Must NOT show raw Dart exception text
    expect(find.textContaining('Bad state:'), findsNothing);
    expect(find.textContaining('deleteItem:'), findsNothing);
    // Must show a friendly human-readable message
    expect(find.textContaining('Löschen fehlgeschlagen'), findsOneWidget);
  });

  testWidgets('checkboxOverride takes precedence over item.isChecked',
      (tester) async {
    final item = _item(id: 'a', isChecked: false);
    await tester.pumpWidget(
      _host(repo: repo, item: item, checkboxOverride: true),
    );
    await tester.pumpAndSettle();

    final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
    expect(checkbox.value, true,
        reason: 'checkboxOverride=true should display checked even though item.isChecked=false');
  });

  testWidgets(
      'snackbar on delete failure does not contain raw exception string',
      (tester) async {
    when(() => repo.deleteItem(any(), listId: any(named: 'listId'))).thenThrow(
      StateError(
        'deleteItem: backend deleted 0 rows for id=fail-item — check RLS',
      ),
    );

    final item = _item(id: 'fail-item', isChecked: true);
    await tester.pumpWidget(_host(repo: repo, item: item));
    await tester.pumpAndSettle();

    await tester.fling(find.byType(Dismissible), const Offset(500, 0), 1000);
    await tester.pumpAndSettle();

    expect(find.textContaining('Löschen fehlgeschlagen'), findsOneWidget);
    expect(find.textContaining('check RLS'), findsNothing);
  });

  testWidgets('AC1: unchecked item HAS a Dismissible widget', (tester) async {
    final item = _item(id: 'unchecked-dismiss', isChecked: false);
    await tester.pumpWidget(_host(repo: repo, item: item));
    await tester.pumpAndSettle();

    expect(find.byType(Dismissible), findsOneWidget);
  });

  testWidgets('AC2: unchecked item swipe left-to-right calls repo.deleteItem',
      (tester) async {
    final item = _item(id: 'delete-me', isChecked: false);
    await tester.pumpWidget(_host(repo: repo, item: item));
    await tester.pumpAndSettle();

    await tester.fling(find.byType(Dismissible), const Offset(500, 0), 1000);
    await tester.pumpAndSettle();

    verify(() => repo.deleteItem('delete-me', listId: any(named: 'listId')))
        .called(1);
  });

  testWidgets('partial swipe below threshold does not delete', (tester) async {
    final item = _item(id: 'partial-swipe', isChecked: false);
    await tester.pumpWidget(_host(repo: repo, item: item));
    await tester.pumpAndSettle();

    // Drag only ~30% width — well below the 0.9 threshold. Use drag (not fling)
    // so no velocity carries the gesture past the threshold.
    await tester.drag(find.byType(Dismissible), const Offset(100, 0));
    await tester.pumpAndSettle();

    verifyNever(() => repo.deleteItem(any(), listId: any(named: 'listId')));
    expect(find.byType(Dismissible), findsOneWidget);
  });
}
