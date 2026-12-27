import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../test_helpers.dart';

/// Domain-language helpers for the monitoring/* acceptance tests.
///
/// Crashlytics is wired in silently — the user never sees a Crashlytics UI — so
/// the only user-observable contract is *"the app keeps working and no error
/// notification is surfaced to the user"*. These helpers express that intent;
/// every UI gesture is delegated, tests never reach for `find.*` directly.

/// The user-visible error notifications this app raises are SnackBars whose
/// text either starts with the German "Fehler" prefix or is one of the fixed
/// failure messages ("... fehlgeschlagen", "... konnte nicht ..."). A silently
/// monitored app surfaces none of these on the happy path.
const _errorNotificationFragments = <String>[
  'Fehler',
  'fehlgeschlagen',
  'konnte nicht',
];

/// Asserts no error notification (error SnackBar) is currently surfaced to the
/// user — the visible half of the "report errors silently" requirement.
void expectNoErrorNotification(WidgetTester tester) {
  for (final fragment in _errorNotificationFragments) {
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.textContaining(fragment),
      ),
      findsNothing,
      reason: 'No error notification should be surfaced to the user, '
          'but found a SnackBar containing "$fragment"',
    );
  }
}

/// Navigates from an items screen back to the lists screen and waits for the
/// lists screen title to render. Mirrors the user leaving a list.
Future<void> returnToListsScreen(
  WidgetTester tester, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/lists');
  await pumpUntilFound(tester, find.text('Einkaufsliste'), timeout: timeout);
}
