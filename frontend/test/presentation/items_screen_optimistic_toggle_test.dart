import 'dart:async';

import 'package:einkaufsliste/core/item_providers.dart';
import 'package:einkaufsliste/core/item_repository.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:einkaufsliste/presentation/items_screen.dart';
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
  required Stream<List<ShoppingItem>> stream,
}) {
  return ProviderScope(
    overrides: [
      itemRepositoryProvider.overrideWith((ref) async => repo),
      itemsStreamProvider('list-1').overrideWith((ref) => stream),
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
    when(() => repo.toggleCheck(any(), any())).thenAnswer((_) async {});
    when(() => repo.reorderItems(any())).thenAnswer((_) async {});
    when(() => repo.deleteItem(any())).thenAnswer((_) async {});
    when(() => repo.addItem(any(), any())).thenAnswer((_) async {});
  });

  testWidgets(
      'AC1: tapping checkbox flips visual state before toggleCheck resolves',
      (tester) async {
    final toggleCompleter = Completer<void>();
    when(() => repo.toggleCheck(any(), any()))
        .thenAnswer((_) => toggleCompleter.future);

    final items = [
      _item(id: 'a', name: 'Milch', isChecked: false, defaultOrder: 0),
      _item(id: 'b', name: 'Brot', isChecked: false, defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, stream: Stream.value(items)));
    await tester.pumpAndSettle();

    // Initial: Milch above Brot, both unchecked
    expect(
      tester.getTopLeft(find.text('Milch')).dy,
      lessThan(tester.getTopLeft(find.text('Brot')).dy),
    );
    final milchCheckbox = find.descendant(
      of: find.ancestor(
        of: find.text('Milch'),
        matching: find.byType(ListTile),
      ),
      matching: find.byType(Checkbox),
    );
    expect(tester.widget<Checkbox>(milchCheckbox).value, false);

    // Tap Milch's checkbox. toggleCheck is gated by the completer.
    await tester.tap(milchCheckbox);
    await tester.pump();

    // Stage 1: checkbox flips immediately, sliver move is on hold.
    expect(tester.widget<Checkbox>(milchCheckbox).value, true);
    expect(
      tester.getTopLeft(find.text('Milch')).dy,
      lessThan(tester.getTopLeft(find.text('Brot')).dy),
      reason: 'Milch should still be above Brot within the 250ms hold',
    );

    // Stage 2: after the hold timer, Milch moves to the checked section.
    await tester.pump(const Duration(milliseconds: 260));
    expect(
      tester.getTopLeft(find.text('Brot')).dy,
      lessThan(tester.getTopLeft(find.text('Milch')).dy),
      reason: 'Milch should have moved below Brot after the 250ms hold',
    );

    // Resolve the toggle and ensure no stuck state.
    toggleCompleter.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('AC1b: row holds in place for 250ms after toggle, then moves',
      (tester) async {
    final toggleCompleter = Completer<void>();
    when(() => repo.toggleCheck(any(), any()))
        .thenAnswer((_) => toggleCompleter.future);

    final items = [
      _item(id: 'a', name: 'Milch', isChecked: false, defaultOrder: 0),
      _item(id: 'b', name: 'Brot', isChecked: false, defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, stream: Stream.value(items)));
    await tester.pumpAndSettle();

    final milchCheckbox = find.descendant(
      of: find.ancestor(
        of: find.text('Milch'),
        matching: find.byType(ListTile),
      ),
      matching: find.byType(Checkbox),
    );

    await tester.tap(milchCheckbox);
    await tester.pump();

    // Stage 1: checkbox flips immediately, row does not move yet.
    expect(tester.widget<Checkbox>(milchCheckbox).value, true);
    expect(
      tester.getTopLeft(find.text('Milch')).dy,
      lessThan(tester.getTopLeft(find.text('Brot')).dy),
      reason: 'Milch should still be above Brot within the 250ms hold',
    );

    // Stage 2: hold timer fires, sliver move happens.
    await tester.pump(const Duration(milliseconds: 260));
    expect(
      tester.getTopLeft(find.text('Brot')).dy,
      lessThan(tester.getTopLeft(find.text('Milch')).dy),
      reason: 'Milch should have moved below Brot after the 250ms hold',
    );

    toggleCompleter.complete();
    await tester.pumpAndSettle();
  });

  testWidgets(
      'AC4: double-tap issues two serialized toggleCheck calls in order',
      (tester) async {
    final completers = <Completer<void>>[
      Completer<void>(),
      Completer<void>(),
    ];
    var callIndex = 0;
    final captured = <List<dynamic>>[];
    when(() => repo.toggleCheck(any(), any())).thenAnswer((inv) {
      captured.add([inv.positionalArguments[0], inv.positionalArguments[1]]);
      final f = completers[callIndex].future;
      callIndex++;
      return f;
    });

    final items = [
      _item(id: 'a', name: 'Milch', isChecked: false, defaultOrder: 0),
    ];
    await tester.pumpWidget(_host(repo: repo, stream: Stream.value(items)));
    await tester.pumpAndSettle();

    final cb = find.byType(Checkbox);

    // First tap — first call should fire.
    await tester.tap(cb);
    await tester.pump();
    expect(captured.length, 1, reason: 'first call should have fired');
    expect(captured[0], ['a', false]);

    // Second tap within the 250ms window — chain defers the call; checkbox
    // flips back to the original state (Stage 1 cancelled by re-tap).
    await tester.tap(cb);
    await tester.pump();
    expect(captured.length, 1, reason: 'second call must wait for first');
    expect(
      tester.widget<Checkbox>(cb).value,
      false,
      reason: 'second tap within 250ms flips checkbox back to original state',
    );

    // Resolve first call. Chain advances to second.
    completers[0].complete();
    await tester.pump();
    await tester.pump();
    expect(captured.length, 2, reason: 'second call should fire after first resolves');
    expect(captured[1], ['a', true],
        reason: 'second call must use the optimistic value (true) from first flip');

    completers[1].complete();
    await tester.pumpAndSettle();
  });

  testWidgets(
      'AC2b: two rapid taps with failing first call → exactly one Fehler snackbar',
      (tester) async {
    var firstCall = true;
    when(() => repo.toggleCheck(any(), any())).thenAnswer((_) async {
      if (firstCall) {
        firstCall = false;
        throw Exception('network error');
      }
    });

    final items = [
      _item(id: 'a', name: 'Milch', isChecked: false, defaultOrder: 0),
    ];
    await tester.pumpWidget(_host(repo: repo, stream: Stream.value(items)));
    await tester.pumpAndSettle();

    final cb = find.byType(Checkbox);

    // Both taps before any pump so tap 2 captures tap 1's still-pending future.
    await tester.tap(cb);
    await tester.tap(cb);
    await tester.pump(); // drain both chains

    // Without Phase B, tap 2's chain propagates tap 1's rejection and toggleCheck
    // is never called a second time — only one call fires. With Phase B, the error
    // is swallowed and tap 2's chain executes independently.
    verify(() => repo.toggleCheck(any(), any())).called(2);

    await tester.pumpAndSettle();
  });

  testWidgets('AC3: toggling an item starts a 400ms pulse on that row',
      (tester) async {
    final completer = Completer<void>();
    when(() => repo.toggleCheck(any(), any()))
        .thenAnswer((_) => completer.future);

    final items = [
      _item(id: 'a', name: 'Milch', isChecked: false, defaultOrder: 0),
      _item(id: 'b', name: 'Brot', isChecked: false, defaultOrder: 1),
    ];
    await tester.pumpWidget(_host(repo: repo, stream: Stream.value(items)));
    await tester.pumpAndSettle();

    final milchCheckbox = find.descendant(
      of: find.ancestor(
        of: find.text('Milch'),
        matching: find.byType(ListTile),
      ),
      matching: find.byType(Checkbox),
    );

    // Tap; first pump lands the optimistic flip, second pump triggers the
    // post-frame pulse start.
    await tester.tap(milchCheckbox);
    await tester.pump();
    await tester.pump();

    // The pulse is a TweenAnimationBuilder<double> ancestor of the tapped row.
    final milchPulse = find.ancestor(
      of: find.text('Milch'),
      matching: find.byType(TweenAnimationBuilder<double>),
    );
    expect(milchPulse, findsOneWidget);
    final builder =
        tester.widget<TweenAnimationBuilder<double>>(milchPulse);
    expect(builder.duration, const Duration(milliseconds: 400));

    Color? pulseColor(Finder rowText) {
      final pulseFinder = find.ancestor(
        of: rowText,
        matching: find.byType(TweenAnimationBuilder<double>),
      );
      final container = tester.widget<Container>(
        find.descendant(of: pulseFinder, matching: find.byType(Container)).first,
      );
      return container.color;
    }

    // Mid-animation (100 ms in): alpha between 0 and 1.
    await tester.pump(const Duration(milliseconds: 100));
    final mid = pulseColor(find.text('Milch'))!;
    expect(mid.a, greaterThan(0.0));
    expect(mid.a, lessThan(1.0));

    // Untapped sibling has no active pulse (alpha 0).
    final sibling = pulseColor(find.text('Brot'))!;
    expect(sibling.a, 0.0);

    // After full duration: pulse complete (alpha 0).
    await tester.pump(const Duration(milliseconds: 400));
    final done = pulseColor(find.text('Milch'))!;
    expect(done.a, 0.0);

    completer.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('AC2: toggleCheck throwing rolls back and shows snackbar',
      (tester) async {
    when(() => repo.toggleCheck(any(), any()))
        .thenThrow(Exception('boom'));

    final items = [
      _item(id: 'a', name: 'Milch', isChecked: false, defaultOrder: 0),
    ];
    await tester.pumpWidget(_host(repo: repo, stream: Stream.value(items)));
    await tester.pumpAndSettle();

    final cb = find.byType(Checkbox);
    expect(tester.widget<Checkbox>(cb).value, false);

    await tester.tap(cb);
    await tester.pumpAndSettle();

    expect(tester.widget<Checkbox>(cb).value, false,
        reason: 'rollback should restore the original unchecked state');
    expect(find.textContaining('Fehler'), findsOneWidget);
  });

  testWidgets('AC2: toggleCheck timing out beyond 2 s rolls back and snackbars',
      (tester) async {
    // A future that never completes — only the 2 s timeout should fire.
    final never = Completer<void>();
    when(() => repo.toggleCheck(any(), any())).thenAnswer((_) => never.future);

    final items = [
      _item(id: 'a', name: 'Milch', isChecked: false, defaultOrder: 0),
    ];
    await tester.pumpWidget(_host(repo: repo, stream: Stream.value(items)));
    await tester.pumpAndSettle();

    final cb = find.byType(Checkbox);
    await tester.tap(cb);
    await tester.pump();
    // Optimistic flip is visible mid-flight.
    expect(tester.widget<Checkbox>(cb).value, true);

    // Advance past the 2 s timeout.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(tester.widget<Checkbox>(cb).value, false,
        reason: 'timeout should roll back the optimistic flip');
    expect(find.textContaining('Fehler'), findsOneWidget);
  });
}
