import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/presentation/list_picker_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ShoppingList _list(String id, String name) => ShoppingList(
      id: id,
      name: name,
      ownerId: 'user-1',
      createdAt: DateTime(2024),
    );

ShoppingList _recipe(String id, String name) => ShoppingList(
      id: id,
      name: name,
      ownerId: 'user-1',
      createdAt: DateTime(2024),
      isRecipe: true,
    );

Widget _host({
  required String currentListId,
  required List<ShoppingList> lists,
  required List<ShoppingList> recipes,
}) {
  return ProviderScope(
    overrides: [
      myListsProvider.overrideWith((ref) => Stream.value(lists)),
      myRecipesProvider.overrideWith((ref) => Stream.value(recipes)),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => ElevatedButton(
            onPressed: () => showDialog<ShoppingList>(
              context: ctx,
              builder: (_) => ListPickerDialog(currentListId: currentListId),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

Future<void> _openDialog(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  group('#25 AC6: ListPickerDialog shows Rezepte then Listen', () {
    testWidgets('dialog title is "Importieren"', (tester) async {
      await tester.pumpWidget(_host(
        currentListId: 'list-1',
        lists: [_list('list-2', 'Wocheneinkauf')],
        recipes: [],
      ));
      await _openDialog(tester);

      expect(find.text('Importieren'), findsOneWidget);
    });

    testWidgets('"Rezepte" section header appears when recipes are present',
        (tester) async {
      await tester.pumpWidget(_host(
        currentListId: 'list-1',
        lists: [],
        recipes: [_recipe('r-1', 'Lasagne')],
      ));
      await _openDialog(tester);

      expect(find.text('Rezepte'), findsOneWidget);
    });

    testWidgets('"Listen" section header appears when other lists are present',
        (tester) async {
      await tester.pumpWidget(_host(
        currentListId: 'list-1',
        lists: [_list('list-2', 'Wocheneinkauf')],
        recipes: [],
      ));
      await _openDialog(tester);

      expect(find.text('Listen'), findsOneWidget);
    });

    testWidgets('"Rezepte" section appears above "Listen" section',
        (tester) async {
      await tester.pumpWidget(_host(
        currentListId: 'list-1',
        lists: [_list('list-2', 'Wocheneinkauf')],
        recipes: [_recipe('r-1', 'Lasagne')],
      ));
      await _openDialog(tester);

      final rezepteY = tester.getTopLeft(find.text('Rezepte')).dy;
      final listenY = tester.getTopLeft(find.text('Listen')).dy;
      expect(rezepteY, lessThan(listenY));
    });

    testWidgets('recipe names appear in the dialog', (tester) async {
      await tester.pumpWidget(_host(
        currentListId: 'list-1',
        lists: [],
        recipes: [_recipe('r-1', 'Lasagne'), _recipe('r-2', 'Bolognese')],
      ));
      await _openDialog(tester);

      expect(find.text('Lasagne'), findsOneWidget);
      expect(find.text('Bolognese'), findsOneWidget);
    });

    testWidgets('list names appear in the dialog', (tester) async {
      await tester.pumpWidget(_host(
        currentListId: 'list-1',
        lists: [_list('list-2', 'Wocheneinkauf'), _list('list-3', 'Getränke')],
        recipes: [],
      ));
      await _openDialog(tester);

      expect(find.text('Wocheneinkauf'), findsOneWidget);
      expect(find.text('Getränke'), findsOneWidget);
    });

    testWidgets('currentListId is excluded from the Listen section',
        (tester) async {
      await tester.pumpWidget(_host(
        currentListId: 'list-1',
        lists: [_list('list-1', 'AktuelleList'), _list('list-2', 'Andere')],
        recipes: [],
      ));
      await _openDialog(tester);

      expect(find.text('AktuelleList'), findsNothing);
      expect(find.text('Andere'), findsOneWidget);
    });

    testWidgets('shows empty state when no recipes and no other lists',
        (tester) async {
      await tester.pumpWidget(_host(
        currentListId: 'list-1',
        lists: [],
        recipes: [],
      ));
      await _openDialog(tester);

      expect(find.text('Keine weiteren Listen vorhanden.'), findsOneWidget);
      expect(find.text('Rezepte'), findsNothing);
      expect(find.text('Listen'), findsNothing);
    });
  });
}
