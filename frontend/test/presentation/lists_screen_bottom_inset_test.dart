import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/list_repository.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/presentation/lists_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockListRepository extends Mock implements ListRepository {}

ShoppingList _list(String id, String name, {int sortPosition = 0}) =>
    ShoppingList(
      id: id,
      name: name,
      ownerId: 'user-1',
      createdAt: DateTime(2024),
      sortPosition: sortPosition,
    );

Widget _host({
  required _MockListRepository repo,
  required List<ShoppingList> lists,
  required double bottomInset,
}) {
  return ProviderScope(
    overrides: [
      listRepositoryProvider.overrideWith((ref) => repo),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            padding: EdgeInsets.only(bottom: bottomInset),
            viewPadding: EdgeInsets.only(bottom: bottomInset),
          ),
          child: Scaffold(
            body: ListTilesList(lists: lists),
            floatingActionButton: FloatingActionButton(
              key: const ValueKey('create_list_fab'),
              onPressed: () {},
              tooltip: 'Neue Liste',
              child: const Icon(Icons.add),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('#38 Listen list clears the system bar and the FAB', () {
    late _MockListRepository repo;

    setUp(() {
      repo = _MockListRepository();
    });

    testWidgets(
        'last list row clears both the system-bar inset and the FAB when '
        'scrolled to the end', (tester) async {
      const bottomInset = 48.0;
      final lists = List.generate(
        14,
        (i) => _list('list-$i', 'Liste $i', sortPosition: i),
      );
      const lastListName = 'Liste 13';

      await tester
          .pumpWidget(_host(repo: repo, lists: lists, bottomInset: bottomInset));
      await tester.pumpAndSettle();

      final scrollable = find.byType(Scrollable);
      await tester.drag(scrollable, const Offset(0, -3000));
      await tester.pumpAndSettle();

      final position = tester.state<ScrollableState>(scrollable).position;
      expect(position.pixels, equals(position.maxScrollExtent),
          reason: 'precondition: the list must actually reach its end');

      final lastRowFinder = find.ancestor(
        of: find.text(lastListName),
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
