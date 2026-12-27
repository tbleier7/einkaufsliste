import 'dart:async';

import 'package:einkaufsliste/core/crashlytics_reporter.dart';
import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/list_repository.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/presentation/lists_screen.dart';
import 'package:einkaufsliste/presentation/reorderable_drag_handle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockListRepository extends Mock implements ListRepository {}

ShoppingList _list(String id, String name, {int sortPosition = 0}) =>
    ShoppingList(
      id: id,
      name: name,
      ownerId: 'user-1',
      createdAt: DateTime(2024),
      sortPosition: sortPosition,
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
    when(() => repo.deleteList(any())).thenAnswer((_) async {});
    when(() => repo.reorderLists(any())).thenAnswer((_) async {});
    // Suppress Crashlytics calls — Firebase is not initialized in unit tests.
    CrashlyticsReporter.recordError = (e, s, {fatal = false}) async {};
  });

  tearDown(() {
    CrashlyticsReporter.recordError = CrashlyticsReporter.defaultRecordError;
  });

  testWidgets('each list row shows a drag handle', (tester) async {
    final lists = [
      _list('a', 'Wocheneinkauf'),
      _list('b', 'Markt'),
    ];
    await tester.pumpWidget(_host(repo: repo, lists: lists));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.drag_handle), findsNWidgets(2));
  });

  testWidgets('drag handle touch target is at least 48×48 dp', (tester) async {
    final lists = [
      _list('a', 'Wocheneinkauf'),
      _list('b', 'Markt'),
    ];
    await tester.pumpWidget(_host(repo: repo, lists: lists));
    await tester.pumpAndSettle();

    final size = tester.getSize(find.byType(ReorderableDragHandle).first);
    expect(size.width, greaterThanOrEqualTo(48.0));
    expect(size.height, greaterThanOrEqualTo(48.0));
  });

  testWidgets(
      'dragging off-centre of handle (edge of enlarged target) still reorders',
      (tester) async {
    final lists = [
      _list('a', 'Wocheneinkauf', sortPosition: 0),
      _list('b', 'Markt', sortPosition: 1),
      _list('c', 'Drogerie', sortPosition: 2),
    ];
    await tester.pumpWidget(_host(repo: repo, lists: lists));
    await tester.pumpAndSettle();

    // Start drag ~18px above the glyph centre — outside the bare 24dp icon
    // (which spans centre ±12) but inside the enlarged 48dp target (±24).
    final handleCenter =
        tester.getCenter(find.byType(ReorderableDragHandle).first);
    final offGlyphStart = handleCenter + const Offset(0, -18);

    final gesture = await tester.startGesture(offGlyphStart);
    const steps = 10;
    const dy = 150.0;
    for (var i = 0; i < steps; i++) {
      await gesture.moveBy(const Offset(0, dy / steps));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    verify(() => repo.reorderLists(any())).called(1);
  });

  testWidgets('reordering calls reorderLists with new order', (tester) async {
    final lists = [
      _list('a', 'Wocheneinkauf', sortPosition: 0),
      _list('b', 'Markt', sortPosition: 1),
      _list('c', 'Drogerie', sortPosition: 2),
    ];
    await tester.pumpWidget(_host(repo: repo, lists: lists));
    await tester.pumpAndSettle();

    // Drag the first item down
    final dragHandle = find.byIcon(Icons.drag_handle).first;
    await tester.drag(dragHandle, const Offset(0, 150));
    await tester.pumpAndSettle();

    verify(() => repo.reorderLists(any())).called(1);
  });

  testWidgets('shows reordered list immediately — no snap-back while DB write is in-flight',
      (tester) async {
    final completer = Completer<void>();
    when(() => repo.reorderLists(any())).thenAnswer((_) => completer.future);

    final lists = [
      _list('a', 'Wocheneinkauf', sortPosition: 0),
      _list('b', 'Markt', sortPosition: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, lists: lists));
    await tester.pumpAndSettle();

    await tester.drag(find.byIcon(Icons.drag_handle).first, const Offset(0, 150));
    await tester.pump(); // rebuild with optimistic state — DB write still in-flight

    final marktTop = tester.getTopLeft(find.text('Markt')).dy;
    final wocheneinkaufTop = tester.getTopLeft(find.text('Wocheneinkauf')).dy;
    expect(marktTop, lessThan(wocheneinkaufTop));

    completer.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('drag proxy uses scaffold background — no grey rectangle',
      (tester) async {
    const bgColor = Color(0xFF102030);
    final lists = [
      _list('a', 'Wocheneinkauf', sortPosition: 0),
      _list('b', 'Markt', sortPosition: 1),
    ];

    await tester.pumpWidget(ProviderScope(
      overrides: [
        listRepositoryProvider.overrideWith((ref) => repo),
      ],
      child: MaterialApp(
        theme: ThemeData(scaffoldBackgroundColor: bgColor),
        home: Scaffold(body: ListTilesList(lists: lists)),
      ),
    ));
    await tester.pumpAndSettle();

    int countBgMaterials() => tester
        .widgetList<Material>(find.byType(Material))
        .where((m) => m.color == bgColor)
        .length;

    final baseline = countBgMaterials();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.drag_handle).first),
    );
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();

    expect(
      countBgMaterials(),
      greaterThan(baseline),
      reason: 'Drag proxy should use scaffoldBackgroundColor, not a grey Material',
    );

    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('reverts to original order when reorderLists throws', (tester) async {
    when(() => repo.reorderLists(any()))
        .thenAnswer((_) async => throw Exception('network error'));

    final lists = [
      _list('a', 'Wocheneinkauf', sortPosition: 0),
      _list('b', 'Markt', sortPosition: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, lists: lists));
    await tester.pumpAndSettle();

    await tester.drag(find.byIcon(Icons.drag_handle).first, const Offset(0, 150));
    await tester.pumpAndSettle();

    final wocheneinkaufTop = tester.getTopLeft(find.text('Wocheneinkauf')).dy;
    final marktTop = tester.getTopLeft(find.text('Markt')).dy;
    expect(wocheneinkaufTop, lessThan(marktTop));
  });
}
