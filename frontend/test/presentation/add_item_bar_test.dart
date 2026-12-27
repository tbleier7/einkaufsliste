import 'package:einkaufsliste/core/item_providers.dart';
import 'package:einkaufsliste/core/item_repository.dart';
import 'package:einkaufsliste/presentation/add_item_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockItemRepository extends Mock implements ItemRepository {}

Widget _host({required ItemRepository repo, String listId = 'list-1'}) {
  return ProviderScope(
    overrides: [
      itemRepositoryProvider.overrideWith((ref) async => repo),
    ],
    child: MaterialApp(
      home: Scaffold(body: AddItemBar(listId: listId)),
    ),
  );
}

void main() {
  late MockItemRepository repo;

  setUp(() {
    repo = MockItemRepository();
    when(() => repo.addItem(any(), any())).thenAnswer((_) async {});
  });

  testWidgets('submitting trims whitespace and calls addItem',
      (tester) async {
    await tester.pumpWidget(_host(repo: repo, listId: 'list-42'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '  Milch  ');
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    verify(() => repo.addItem('list-42', 'Milch')).called(1);
  });

  testWidgets('whitespace-only input is treated as empty', (tester) async {
    await tester.pumpWidget(_host(repo: repo));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    verifyNever(() => repo.addItem(any(), any()));
  });

  testWidgets('empty input does not call addItem', (tester) async {
    await tester.pumpWidget(_host(repo: repo));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    verifyNever(() => repo.addItem(any(), any()));
  });

  testWidgets('input clears after successful add', (tester) async {
    await tester.pumpWidget(_host(repo: repo));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Brot');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('Brot'), findsNothing);
  });

  testWidgets('shows snackbar on repository error', (tester) async {
    when(() => repo.addItem(any(), any())).thenThrow(Exception('network'));

    await tester.pumpWidget(_host(repo: repo));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Käse');
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    expect(find.textContaining('Fehler beim Hinzufügen'), findsOneWidget);
  });
}
