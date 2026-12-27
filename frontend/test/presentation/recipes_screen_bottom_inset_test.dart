import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/list_repository.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/presentation/recipes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockListRepository extends Mock implements ListRepository {}

ShoppingList _recipe(String id, String name) => ShoppingList(
      id: id,
      name: name,
      ownerId: 'user-1',
      createdAt: DateTime(2024),
      isRecipe: true,
    );

Widget _host({
  required _MockListRepository repo,
  required List<ShoppingList> recipes,
  required double bottomInset,
}) {
  return ProviderScope(
    overrides: [
      listRepositoryProvider.overrideWith((ref) => repo),
      myRecipesProvider.overrideWith((ref) => Stream.value(recipes)),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            padding: EdgeInsets.only(bottom: bottomInset),
            viewPadding: EdgeInsets.only(bottom: bottomInset),
          ),
          child: const RecipesScreen(),
        ),
      ),
    ),
  );
}

void main() {
  group('#38 Rezepte list clears the system bar and the FAB', () {
    late _MockListRepository repo;

    setUp(() {
      repo = _MockListRepository();
    });

    testWidgets(
        'last recipe row clears both the system-bar inset and the FAB when '
        'scrolled to the end', (tester) async {
      const bottomInset = 48.0;
      final recipes = List.generate(
        14,
        (i) => _recipe('recipe-$i', 'Rezept $i'),
      );
      const lastRecipeName = 'Rezept 13';

      await tester.pumpWidget(
          _host(repo: repo, recipes: recipes, bottomInset: bottomInset));
      await tester.pumpAndSettle();

      final scrollable = find.byType(Scrollable);
      await tester.drag(scrollable, const Offset(0, -3000));
      await tester.pumpAndSettle();

      final position =
          tester.state<ScrollableState>(scrollable).position;
      expect(position.pixels, equals(position.maxScrollExtent),
          reason: 'precondition: the list must actually reach its end');

      final lastRowFinder = find.ancestor(
        of: find.text(lastRecipeName),
        matching: find.byType(ListTile),
      );
      final lastRowRect = tester.getRect(lastRowFinder);
      final fabRect = tester.getRect(find.byType(FloatingActionButton));

      expect(
        lastRowRect.bottom,
        lessThanOrEqualTo(600.0 - bottomInset),
        reason: 'last row must not extend into the system-bar inset band',
      );
      expect(
        lastRowRect.bottom,
        lessThanOrEqualTo(fabRect.top),
        reason: 'last row must clear the FAB',
      );
      expect(
        lastRowRect.height,
        greaterThanOrEqualTo(48.0),
        reason: 'row must remain fully rendered, not clipped away',
      );
    });
  });
}
