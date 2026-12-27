import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../integration_test/test_helpers.dart';

/// Regression tests for `pumpUntilFoundScrolling`.
///
/// This helper exists because the acceptance suite runs against the household's
/// real Supabase data, where a seeded row always sorts *last* and so starts
/// below the fold of a lazy list. Every bug it has had so far was invisible
/// locally and only surfaced on the slower CI emulator, 20 minutes at a time —
/// hence exercising it here, in-process, in milliseconds.
void main() {
  /// A screen that shows a spinner for [delay], then a list of [rowCount] rows.
  /// Mirrors the real screens: the scroll view is genuinely absent from the
  /// tree until the data arrives.
  Widget listAfterDelay({
    required int rowCount,
    Duration delay = Duration.zero,
    double viewportHeight = 600,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: viewportHeight,
          child: FutureBuilder<List<String>>(
            future: Future<List<String>>.delayed(
              delay,
              () => List.generate(rowCount, (i) => 'row_$i'),
            ),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              return ListView.builder(
                itemCount: snapshot.data!.length,
                itemBuilder: (context, i) =>
                    ListTile(title: Text(snapshot.data![i])),
              );
            },
          ),
        ),
      ),
    );
  }

  final scrollView = find.descendant(
    of: find.byType(ListView),
    matching: find.byType(Scrollable),
  );

  testWidgets('finds a row that is already on screen without scrolling',
      (tester) async {
    await tester.pumpWidget(listAfterDelay(rowCount: 3));
    await pumpUntilFoundScrolling(tester, find.text('row_0'), scrollView);
  });

  testWidgets('finds a row far below the fold by scrolling to it',
      (tester) async {
    await tester.pumpWidget(listAfterDelay(rowCount: 60));
    // Not built at rest: a lazy sliver only instantiates rows near the viewport.
    expect(find.text('row_59'), findsNothing);
    await pumpUntilFoundScrolling(tester, find.text('row_59'), scrollView);
  });

  testWidgets(
      'finds a below-the-fold row when the list scrolls by less than one '
      'viewport', (tester) async {
    // The regression that shipped: stepping by 80% of a viewport and wrapping
    // to 0 whenever the step would overshoot meant a list this short — total
    // content only slightly taller than the screen — snapped back to the top
    // forever and never revealed its last row.
    await tester.pumpWidget(listAfterDelay(rowCount: 12));
    expect(find.text('row_11'), findsNothing);
    await pumpUntilFoundScrolling(tester, find.text('row_11'), scrollView);
  });

  testWidgets('waits out a scroll view that is not in the tree yet',
      (tester) async {
    // The second regression that shipped: a `.first`-filtered finder throws
    // StateError out of `evaluate()` when it matches nothing, so the helper
    // blew up on the loading spinner instead of pumping through it. Passed
    // locally (data was always ready by the first pump), crashed on CI.
    await tester.pumpWidget(listAfterDelay(
      rowCount: 40,
      delay: const Duration(seconds: 2),
    ));
    expect(scrollView.evaluate(), isEmpty);
    await pumpUntilFoundScrolling(tester, find.text('row_39'), scrollView);
  });

  testWidgets('fails with a diagnostic TestFailure when the row never exists',
      (tester) async {
    await tester.pumpWidget(listAfterDelay(rowCount: 5));
    await expectLater(
      () => pumpUntilFoundScrolling(
        tester,
        find.text('row_does_not_exist'),
        scrollView,
        timeout: const Duration(seconds: 1),
      ),
      throwsA(isA<TestFailure>().having(
        (e) => e.message,
        'message',
        allOf(
          contains('maxScrollExtent='),
          contains('ListTiles built:'),
          isNot(contains('row_1')),
        ),
      )),
    );
  });

  testWidgets('reports that the scroll view never appeared', (tester) async {
    // A future that never completes, so the spinner stays up for good. A merely
    // *delayed* future would not do: `tester.pump(d)` advances the fake clock
    // by `d` almost instantly in real time, while the helper's deadline is real
    // wall-clock, so any finite delay elapses long before the timeout does.
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FutureBuilder<List<String>>(
          future: Completer<List<String>>().future,
          builder: (context, snapshot) => snapshot.hasData
              ? const SizedBox.shrink()
              : const Center(child: CircularProgressIndicator()),
        ),
      ),
    ));
    await expectLater(
      () => pumpUntilFoundScrolling(
        tester,
        find.text('row_0'),
        scrollView,
        timeout: const Duration(seconds: 1),
      ),
      throwsA(isA<TestFailure>().having(
        (e) => e.message,
        'message',
        contains('scroll view never appeared'),
      )),
    );
  });
}
