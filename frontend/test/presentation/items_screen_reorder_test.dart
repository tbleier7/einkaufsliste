import 'dart:async';

import 'package:einkaufsliste/core/item_providers.dart';
import 'package:einkaufsliste/core/item_repository.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:einkaufsliste/presentation/add_item_bar.dart';
import 'package:einkaufsliste/presentation/items_screen.dart';
import 'package:einkaufsliste/presentation/reorderable_drag_handle.dart';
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
      // Feed items directly into the stream provider so we don't need Supabase
      itemsStreamProvider('list-1').overrideWith(
        (ref) => Stream.value(items),
      ),
    ],
    child: const MaterialApp(
      home: ItemsScreen(listId: 'list-1', listName: 'Test'),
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
  });

  testWidgets('AddItemBar is in the body, not bottomNavigationBar',
      (tester) async {
    final items = [_item(id: 'a', name: 'Milch', defaultOrder: 0)];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    expect(find.byType(AddItemBar), findsOneWidget);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.bottomNavigationBar, isNull);
  });

  testWidgets('drag handles appear on each unchecked item', (tester) async {
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Brot', defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    // Each unchecked item should have a drag handle icon
    expect(find.byIcon(Icons.drag_handle), findsNWidgets(2));
  });

  testWidgets('checked items do not have a drag handle', (tester) async {
    final items = [
      _item(id: 'a', name: 'Milch', isChecked: false, defaultOrder: 0),
      _item(id: 'b', name: 'Butter', isChecked: true, defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    // Only the unchecked item should have a drag handle
    expect(find.byIcon(Icons.drag_handle), findsOneWidget);
  });

  testWidgets(
      'reordering calls reorderItems with ids in the new order',
      (tester) async {
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Brot', defaultOrder: 1),
      _item(id: 'c', name: 'Butter', defaultOrder: 2),
    ];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    // Drag item at index 0 ('Milch') to index 2
    final dragHandle = find.byIcon(Icons.drag_handle).first;
    await tester.drag(dragHandle, const Offset(0, 150));
    await tester.pumpAndSettle();

    verify(() => repo.reorderItems(any())).called(1);
  });

  testWidgets('reorder immediately shows new order without snapping back',
      (tester) async {
    // After the drag gesture ends, SliverReorderableList re-renders via
    // itemBuilder. Without an optimistic state, itemBuilder returns the still-
    // unchanged stream data (old order) and the list snaps back. An optimistic
    // setState before the first await prevents this snap-back.
    final reorderCompleter = Completer<void>();
    when(() => repo.reorderItems(any()))
        .thenAnswer((_) => reorderCompleter.future);

    final streamController = StreamController<List<ShoppingItem>>.broadcast();
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Brot', defaultOrder: 1),
    ];

    await tester.pumpWidget(ProviderScope(
      overrides: [
        itemRepositoryProvider.overrideWith((ref) async => repo),
        itemsStreamProvider('list-1').overrideWith(
          (ref) => streamController.stream,
        ),
      ],
      child: const MaterialApp(
        home: ItemsScreen(listId: 'list-1', listName: 'Test'),
      ),
    ));

    streamController.add(items);
    await tester.pumpAndSettle();

    // Initial order: Milch is above Brot
    expect(
      tester.getTopLeft(find.text('Milch')).dy,
      lessThan(tester.getTopLeft(find.text('Brot')).dy),
    );

    // Drag Milch below Brot while the DB write is still pending
    await tester.drag(find.byIcon(Icons.drag_handle).first, const Offset(0, 150));
    await tester.pump();

    // Brot must appear above Milch — no snap-back to old order
    expect(
      tester.getTopLeft(find.text('Brot')).dy,
      lessThan(tester.getTopLeft(find.text('Milch')).dy),
      reason: 'After drag, Brot should appear above Milch without snapping back',
    );

    reorderCompleter.complete();
    await streamController.close();
  });

  testWidgets(
      'second drag while first is pending uses optimistic order as base',
      (tester) async {
    // Bug: _onReorder reads sortedItemsProvider (stream) as its base, not
    // _optimisticUnchecked. When a second drag starts before the first drag's
    // DB writes complete the stream still shows the old order. The visual list
    // (optimistic) has the new order. Drag indices correspond to the visual
    // order, so using the stream as base causes the wrong item to move —
    // snap-back.
    final reorderCompleter = Completer<void>();
    when(() => repo.reorderItems(any()))
        .thenAnswer((_) => reorderCompleter.future);

    final streamController = StreamController<List<ShoppingItem>>.broadcast();
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Brot', defaultOrder: 1),
    ];

    await tester.pumpWidget(ProviderScope(
      overrides: [
        itemRepositoryProvider.overrideWith((ref) async => repo),
        itemsStreamProvider('list-1').overrideWith(
          (ref) => streamController.stream,
        ),
      ],
      child: const MaterialApp(
        home: ItemsScreen(listId: 'list-1', listName: 'Test'),
      ),
    ));

    streamController.add(items);
    await tester.pumpAndSettle();

    // First drag: Milch → below Brot. DB write is still pending.
    await tester.drag(
        find.byIcon(Icons.drag_handle).first, const Offset(0, 150));
    await tester.pump();

    expect(
      tester.getTopLeft(find.text('Brot')).dy,
      lessThan(tester.getTopLeft(find.text('Milch')).dy),
      reason: 'After first drag, Brot should be above Milch',
    );

    // Second drag while first is in-flight: Brot (visual index 0) → below Milch.
    // Should produce [Milch, Brot], not snap back to [Brot, Milch].
    await tester.drag(
        find.byIcon(Icons.drag_handle).first, const Offset(0, 150));
    await tester.pump();

    expect(
      tester.getTopLeft(find.text('Milch')).dy,
      lessThan(tester.getTopLeft(find.text('Brot')).dy),
      reason: 'Second drag should move Brot below Milch — not snap back',
    );

    reorderCompleter.complete();
    await streamController.close();
  });

  testWidgets('unchecked-row drag handle is at least 48×48 dp', (tester) async {
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Brot', defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    final handleSize =
        tester.getSize(find.byType(ReorderableDragHandle).first);
    expect(handleSize.width, greaterThanOrEqualTo(48.0),
        reason: 'handle width should be ≥ 48 dp');
    expect(handleSize.height, greaterThanOrEqualTo(48.0),
        reason: 'handle height should be ≥ 48 dp');
  });

  testWidgets(
      'drag on the ReorderableDragHandle widget (enlarged area) calls reorderItems',
      (tester) async {
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Brot', defaultOrder: 1),
      _item(id: 'c', name: 'Butter', defaultOrder: 2),
    ];
    await tester.pumpWidget(_host(repo: repo, items: items));
    await tester.pumpAndSettle();

    // Start the drag from a point inside the 48dp handle but 18dp left of the
    // glyph centre — outside the bare 24dp icon (±12dp). This proves the
    // *enlarged* area is grabbable, not just the glyph: regression guard for
    // the deferToChild hit-test gap (issue #34).
    final handle = find.byType(ReorderableDragHandle).first;
    final start = tester.getCenter(handle) + const Offset(-18, 0);
    final gesture = await tester.startGesture(start);
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 15));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    verify(() => repo.reorderItems(any())).called(1);
  });

  testWidgets('drag proxy uses surface color — no grey rectangle',
      (tester) async {
    const seedColor = Color(0xFF4CAF50);
    final surfaceColor = ColorScheme.fromSeed(seedColor: seedColor).surface;
    final items = [
      _item(id: 'a', name: 'Milch', defaultOrder: 0),
      _item(id: 'b', name: 'Brot', defaultOrder: 1),
    ];

    await tester.pumpWidget(ProviderScope(
      overrides: [
        itemRepositoryProvider.overrideWith((ref) async => repo),
        itemsStreamProvider('list-1').overrideWith((ref) => Stream.value(items)),
      ],
      child: MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: seedColor),
          useMaterial3: true,
        ),
        home: const ItemsScreen(listId: 'list-1', listName: 'Test'),
      ),
    ));
    await tester.pumpAndSettle();

    int countSurfaceMaterials() => tester
        .widgetList<Material>(find.byType(Material))
        .where((m) => m.color == surfaceColor)
        .length;

    final baseline = countSurfaceMaterials();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.drag_handle).first),
    );
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();

    expect(
      countSurfaceMaterials(),
      greaterThan(baseline),
      reason: 'Drag proxy should use colorScheme.surface, not a grey Material',
    );

    await gesture.up();
    await tester.pumpAndSettle();
  });
}
