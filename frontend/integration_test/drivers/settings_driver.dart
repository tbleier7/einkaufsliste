import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Protocol Driver for the settings feature.
///
/// Owns every UI gesture and finder the settings DSL needs. Tests must never
/// call into this class directly — they go through `integration_test/dsl/
/// settings_dsl.dart`, which expresses intent in the language of the domain.
class SettingsDriver {
  SettingsDriver._();

  static final SettingsDriver instance = SettingsDriver._();

  // ---------- Finders ----------

  /// The Einstellungen screen's AppBar title (a `Text`, distinct from the
  /// Lists gear's identically-worded *tooltip*, which is not a `Text`).
  Finder settingsTitleFinder() => find.text('Einstellungen');

  Finder sectionHeaderFinder() => find.text('Absturzberichte testen');

  Finder triggerCrashButtonFinder() =>
      find.byKey(const ValueKey('settings_trigger_crash_button'));

  Finder sendErrorButtonFinder() =>
      find.byKey(const ValueKey('settings_send_error_button'));

  Finder crashDialogFinder() => find.text(
        'Die App wird geschlossen, um einen Absturz zu testen. Fortfahren?',
      );

  /// Positive finder for the success confirmation. Deliberately *not* routed
  /// through `expectNoErrorNotification` — that helper flags any SnackBar
  /// containing "Fehler", and this confirmation text contains exactly that
  /// substring, so reusing it would false-positive.
  Finder testErrorSnackBarFinder() => find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Testfehler gesendet'),
      );

  /// Number of `FilledButton`s currently rendered. On the bare Settings
  /// screen this is the two section buttons; used to assert "exactly two
  /// buttons and nothing else".
  int filledButtonCount() => find.byType(FilledButton).evaluate().length;

  // ---------- Gestures ----------

  Future<void> tapSettingsIcon(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Einstellungen'));
  }

  Future<void> tapTriggerCrashButton(WidgetTester tester) async {
    await tester.tap(triggerCrashButtonFinder());
  }

  Future<void> tapSendErrorButton(WidgetTester tester) async {
    await tester.tap(sendErrorButtonFinder());
  }

  Future<void> tapDialogConfirm(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Fortfahren'));
  }

  Future<void> tapDialogCancel(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(TextButton, 'Abbrechen'));
  }
}
