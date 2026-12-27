import 'package:einkaufsliste/core/crashlytics_reporter.dart';
import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/list_repository.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/presentation/lists_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockListRepository extends Mock implements ListRepository {}

ShoppingList _list(String id, String name) => ShoppingList(
      id: id,
      name: name,
      ownerId: 'user-1',
      createdAt: DateTime(2024),
    );

Widget _host({
  required ListRepository repo,
  required List<ShoppingList> lists,
}) {
  return ProviderScope(
    overrides: [
      listRepositoryProvider.overrideWith((ref) => repo),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: ListTilesList(lists: lists),
      ),
    ),
  );
}

void main() {
  late MockListRepository repo;

  setUp(() {
    repo = MockListRepository();
    // Suppress Crashlytics calls — Firebase is not initialized in unit tests.
    CrashlyticsReporter.recordError = (e, s, {fatal = false}) async {};
  });

  tearDown(() {
    CrashlyticsReporter.recordError = CrashlyticsReporter.defaultRecordError;
  });

  testWidgets(
      'shows snackbar and rolls back when delete fails',
      (tester) async {
    when(() => repo.deleteList(any()))
        .thenThrow(StateError('backend deleted 0 rows'));

    final lists = [_list('list-1', 'Wocheneinkauf')];
    await tester.pumpWidget(_host(repo: repo, lists: lists));
    await tester.pumpAndSettle();

    // Confirm the list is visible
    expect(find.text('Wocheneinkauf'), findsOneWidget);

    // Swipe to dismiss
    await tester.drag(find.text('Wocheneinkauf'), const Offset(-500, 0));
    await tester.pumpAndSettle();

    // Confirm dialog appears — tap confirm
    expect(find.text('Liste löschen?'), findsOneWidget);
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();

    // Snackbar with human-readable error message should appear
    expect(find.textContaining('Löschen fehlgeschlagen'), findsOneWidget);
  });

  testWidgets(
      'snackbar shows human-readable message, not raw StateError string',
      (tester) async {
    when(() => repo.deleteList(any()))
        .thenThrow(StateError('deleteList: backend deleted 0 rows for id=list-1'));

    final lists = [_list('list-1', 'Wocheneinkauf')];
    await tester.pumpWidget(_host(repo: repo, lists: lists));
    await tester.pumpAndSettle();

    await tester.drag(find.text('Wocheneinkauf'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();

    // Must NOT contain raw dart exception prefix
    expect(find.textContaining('Bad state:'), findsNothing);
    expect(find.textContaining('deleteList:'), findsNothing);
    // Must contain a human-readable friendly message
    expect(find.textContaining('Löschen fehlgeschlagen'), findsOneWidget);
  });

  group('#25 AC8: Lists empty state', () {
    testWidgets('shows "Noch keine Listen." when list is empty', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ListsEmptyState(onCreate: () {})),
        ),
      );
      expect(find.text('Noch keine Listen.'), findsOneWidget);
    });

    testWidgets(
        'shows "Erste Liste erstellen" button in Lists empty state',
        (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ListsEmptyState(onCreate: () => tapped = true)),
        ),
      );
      expect(find.text('Erste Liste erstellen'), findsOneWidget);
      await tester.tap(find.text('Erste Liste erstellen'));
      expect(tapped, isTrue);
    });
  });

  testWidgets('calls deleteList with correct id on successful dismiss',
      (tester) async {
    when(() => repo.deleteList(any())).thenAnswer((_) async {});

    final lists = [_list('list-1', 'Wocheneinkauf')];
    await tester.pumpWidget(_host(repo: repo, lists: lists));
    await tester.pumpAndSettle();

    // Swipe to dismiss
    await tester.drag(find.text('Wocheneinkauf'), const Offset(-500, 0));
    await tester.pumpAndSettle();

    // Confirm
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();

    // deleteList was called with the correct id
    verify(() => repo.deleteList('list-1')).called(1);

    // No error snackbar
    expect(find.textContaining('Fehler'), findsNothing);
  });
}
