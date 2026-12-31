import 'package:einkaufsliste/core/constants.dart';
import 'package:einkaufsliste/core/supabase_client.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SignOutScope;

import 'seed_namespace.dart';

export 'seed_namespace.dart' show seedNamespace;

const testUserEmail = String.fromEnvironment('APP_EMAIL');
const testUserPassword = String.fromEnvironment('APP_PASSWORD');

Future<void> signInTestUser({bool sweepOrphans = true}) async {
  if (const String.fromEnvironment('APP_ENV') != 'dev' ||
      testUserEmail.isEmpty ||
      testUserPassword.isEmpty) {
    throw StateError(
      'APP_ENV=dev, APP_EMAIL and APP_PASSWORD are required for live tests. '
      'Pass --dart-define-from-file=dart_defines.json.',
    );
  }
  await initSupabase();
  if (supabase.auth.currentUser?.email != testUserEmail) {
    await supabase.auth.signOut(scope: SignOutScope.local);
    await supabase.auth.signInWithPassword(
      email: testUserEmail,
      password: testUserPassword,
    );
  }
  // Two-step self-healing cleanup:
  // 1. Reap this run's own leaked rows (any age) — rows from a previous
  //    aborted attempt of THIS process that never reached tearDown.
  // 2. Reap aged orphans from long-dead runs (> 30 min old) — safely reclaims
  //    abandoned rows while never touching a concurrently-running CI run's
  //    fresh rows (which are always newer than the cutoff).
  if (sweepOrphans) await sweepTestOrphans();
}

/// Scoped two-step orphan sweep. Safe to call repeatedly.
///
/// Delete 1: removes this run's own leaked rows (matched by [seedNamespace],
///   keyed on the per-process namespace, not the shared `TEST_` prefix).
/// Delete 2: removes aged `TEST_%` rows from dead past runs (older than 30 min);
///   a concurrently-running CI run's rows are always fresh (< 30 min old) and
///   carry a different namespace, so they are never matched.
Future<void> sweepTestOrphans() async {
  // Delete 1: this run's own namespace (any age).
  await supabase
      .from(kTableShoppingLists)
      .delete()
      .like('name', currentRunOrphanPattern());

  // Delete 2: aged cross-run orphans (TEST_% but older than 30 min).
  final cutoff = agedOrphanCutoff(DateTime.now().toUtc());
  await supabase
      .from(kTableShoppingLists)
      .delete()
      .like('name', 'TEST_%')
      .lt('created_at', cutoff.toIso8601String());
}

Future<void> signOutTestUser() async {
  await initSupabase();
  await supabase.auth.signOut(scope: SignOutScope.local);
}

/// Generic backend-poll waiter with an injected [read] function.
///
/// Calls [read] repeatedly every [interval] until [predicate] returns true,
/// then returns the satisfying snapshot. Throws [TestFailure] if [timeout]
/// elapses without [predicate] ever holding.
///
/// Design: the [read] injection keeps the polling logic pure (no backend
/// dependency), which makes it unit-testable without Supabase. The two
/// existing helpers ([waitForRecipeNamed], [waitForListAbsentFromBackend]) are
/// generalizations of this loop.
Future<T> waitUntil<T>({
  required Future<T> Function() read,
  required bool Function(T) predicate,
  Duration timeout = const Duration(seconds: 15),
  Duration interval = const Duration(milliseconds: 250),
}) async {
  final end = DateTime.now().add(timeout);
  while (true) {
    final snapshot = await read();
    if (predicate(snapshot)) return snapshot;
    if (DateTime.now().isAfter(end)) {
      throw TestFailure(
          'waitUntil: predicate did not hold within $timeout');
    }
    await Future<void>.delayed(interval);
  }
}

/// Pumps frames until [finder] resolves to one or more widgets, or [timeout]
/// elapses. Replaces patrol's `$(finder).waitUntilVisible(...)`. Needed
/// because Supabase realtime streams keep scheduling frames, so plain
/// `pumpAndSettle` would hang.
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Finder not found within $timeout: $finder');
}

/// Pumps until [finder] resolves to a widget laid out *inside* [scrollable]'s
/// viewport, scrolling through [scrollable] to hunt for it.
///
/// Why this exists: a lazy sliver only instantiates the rows near its viewport,
/// so [pumpUntilFound] cannot see a row below the fold — no amount of pumping
/// builds it. Seeded rows sort *last* (`sort_position` is epoch-seconds, so a
/// new row always sorts after existing ones), which means that on an account
/// whose real data already fills a screen the seeded row is never built and a
/// pump-only wait fails with "Found 0 widgets" after burning its full timeout.
/// That is exactly what turned CI red once the household's recipe list grew
/// past one screen: the tests had an unstated dependency on the production
/// dataset being short.
///
/// Walks the scroll offset forward a viewport at a time and wraps back to the
/// top, so a row that is merely *late* (realtime catch-up) is still caught on a
/// later sweep. Returns the instant the row is both built and inside the
/// viewport — not just present in the cache extent — so a following tap or drag
/// actually lands on it. Bounded by [timeout], so a genuinely absent row still
/// fails loudly instead of hanging.
/// First element matched by [scrollable] that is a mounted [Scrollable], or
/// null when none is in the tree yet.
///
/// Tolerates a finder that currently matches nothing, which is the normal state
/// while a screen is still showing its loading spinner.
StatefulElement? _firstScrollable(Finder scrollable) {
  for (final element in scrollable.evaluate()) {
    if (element is StatefulElement && element.state is ScrollableState) {
      return element;
    }
  }
  return null;
}

Future<void> pumpUntilFoundScrolling(
  WidgetTester tester,
  Finder finder,
  Finder scrollable, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));

    // The scroll view may not be mounted yet (the screen can still be showing
    // its loading spinner) — keep pumping until it is. [scrollable] must NOT be
    // a `.first`-filtered finder: those throw StateError out of `evaluate()`
    // when nothing matches yet, which would defeat this guard entirely. We take
    // the first match ourselves instead.
    final scrollElement = _firstScrollable(scrollable);
    if (scrollElement == null) continue;
    final viewport = scrollElement.renderObject;
    if (viewport is! RenderBox || !viewport.hasSize) continue;
    final viewportRect =
        viewport.localToGlobal(Offset.zero) & viewport.size;

    final found = finder.evaluate();
    if (found.isNotEmpty) {
      final box = found.first.renderObject;
      if (box is RenderBox && box.hasSize) {
        final center = box.localToGlobal(box.size.center(Offset.zero));
        if (viewportRect.contains(center)) return;
      }
    }

    final position = (scrollElement.state as ScrollableState).position;
    if (!position.hasContentDimensions) continue;
    // Advance by 80% of a viewport so rows straddling the fold are never
    // skipped, clamping to the end rather than overshooting. Only once the end
    // has actually been reached do we wrap to the top, to re-sweep for rows
    // that arrive late via realtime. (Wrapping as soon as the *next* step would
    // pass the end is wrong: whenever the whole list is less than one viewport
    // taller than the screen, every step overshoots and the view would snap
    // back to 0 forever, never revealing the rows below the fold.)
    if (position.pixels >= position.maxScrollExtent - precisionErrorTolerance) {
      position.jumpTo(0);
    } else {
      position.jumpTo(
        (position.pixels + viewportRect.height * 0.8)
            .clamp(0.0, position.maxScrollExtent),
      );
    }
  }
  // Diagnostics: distinguishing "the row exists but never scrolled into view"
  // from "the row was never in the list at all" is the whole game here, and
  // guessing between them costs a 20-minute suite run.
  final finalScrollable = _firstScrollable(scrollable);
  final extent = finalScrollable == null
      ? 'scroll view never appeared'
      : 'maxScrollExtent='
          '${(finalScrollable.state as ScrollableState).position.maxScrollExtent}';
  throw TestFailure(
      'Finder not found within $timeout after scrolling the whole scroll '
      'view: $finder\n'
      '  scroll view: $extent\n'
      '  ListTiles built: ${find.byType(ListTile).evaluate().length}');
}

/// Pumps frames until [condition] returns true, or [timeout] elapses.
///
/// Generic UI-state waiter for assertions that depend on rendered state beyond
/// a finder's mere presence — e.g. the *relative order* of two rows after a
/// realtime re-emit. [pumpUntilFound] answers "is it there yet?"; this answers
/// "is the rendered state what I expect yet?". Condition-based, so it returns
/// the instant the state holds, but bounded by [timeout] so a genuinely wrong
/// state fails loudly with [reason] instead of hanging.
Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 15),
  String? reason,
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (condition()) return;
  }
  throw TestFailure(reason ?? 'pumpUntil: condition not met within $timeout');
}

/// Pumps frames until [finder]'s widget is on-screen and tappable — its center
/// lies within the view bounds — or [timeout] elapses. Use before tapping
/// something that may still be animating in: a route push leaves the new
/// screen's widgets in the tree but slid off-screen for a few frames, so an
/// immediate `tap` lands outside the render tree and misses (most visible for
/// right-edge AppBar actions, which settle last). Condition-based, so it
/// returns the instant the UI is ready — UI handling is fast — but bounded by a
/// timeout so a genuinely stuck UI fails loudly instead of hanging.
Future<void> pumpUntilHittable(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 50));
    final elements = finder.evaluate();
    if (elements.isNotEmpty) {
      final renderObject = elements.first.renderObject;
      if (renderObject is RenderBox && renderObject.hasSize) {
        final center =
            renderObject.localToGlobal(renderObject.size.center(Offset.zero));
        final view = tester.view;
        final bounds =
            Offset.zero & (view.physicalSize / view.devicePixelRatio);
        if (bounds.contains(center)) return;
      }
    }
  }
  throw TestFailure('Finder not hittable within $timeout: $finder');
}

/// Pumps frames for [duration]. Replaces patrol's bounded `pumpAndSettle`
/// when we just want to give the system a moment to react and don't have
/// a precise anchor to wait for.
Future<void> pumpFor(
  WidgetTester tester,
  Duration duration,
) async {
  final end = DateTime.now().add(duration);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Inverse of [pumpUntilFound]: pumps frames until [finder] resolves to zero
/// widgets, or [timeout] elapses. Used when an action should make a widget
/// disappear (e.g. after a swipe-delete).
Future<void> pumpUntilGone(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isEmpty) return;
  }
  throw TestFailure('Finder still present after $timeout: $finder');
}
