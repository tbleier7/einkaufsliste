import 'package:einkaufsliste/core/market_catalog/market_catalog.dart';
import 'package:einkaufsliste/presentation/reorderable_drag_handle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test_helpers.dart';
import 'list_driver.dart';
import 'settings_driver.dart';

/// Drives the catalog UI and removes only markets named by the current test.
class MarketCatalogDriver {
  Future<void> open(WidgetTester tester, {bool restart = false}) async {
    if (restart) await tester.pumpWidget(const SizedBox.shrink());
    await ListDriver.instance.pumpAppHost(tester);
    await pumpUntilHittable(tester, find.byTooltip('Einstellungen'));
    await SettingsDriver.instance.tapSettingsIcon(tester);
    await _tap(tester, find.text('Märkte'));
  }

  Future<void> addMarket(WidgetTester tester, String name) async {
    await _add(tester, 'Markt hinzufügen');
    await _enter(tester, 'Name', name);
    await _submit(tester, 'Speichern');
    await _findMarket(tester, name);
  }

  Future<void> renameMarket(
    WidgetTester tester,
    String name,
    String newName,
  ) async {
    await _findMarket(tester, name);
    await _openAction(tester, name, 'Umbenennen');
    await _enter(tester, 'Name', newName);
    await _submit(tester, 'Speichern');
    await _findMarket(tester, newName);
  }

  Future<void> openMarket(WidgetTester tester, String name) async {
    await _findMarket(tester, name);
    await _tap(tester, find.text(name));
    await pumpUntilHittable(tester, find.byTooltip('Kategorie hinzufügen'));
  }

  Future<void> saveCategory(
    WidgetTester tester, {
    String? existingName,
    required String name,
    String description = '',
    String examples = '',
  }) async {
    if (existingName == null) {
      await _add(tester, 'Kategorie hinzufügen');
    } else {
      await _openAction(tester, existingName, 'Bearbeiten');
    }
    await _enter(tester, 'Name', name);
    await _enter(tester, 'Beschreibung', description);
    await _enter(tester, 'Beispiele', examples);
    await _submit(tester, 'Speichern');
    await expectCategory(tester, name, description, examples);
  }

  Future<void> expectCategory(
    WidgetTester tester,
    String name,
    String description,
    String examples,
  ) async {
    final row = _row(name);
    if (description.isEmpty && examples.isEmpty) {
      await pumpUntilHittable(tester, row);
      return;
    }
    await pumpUntilHittable(
      tester,
      find.descendant(
        of: row,
        matching: find.text(
          [
            if (description.isNotEmpty) description,
            if (examples.isNotEmpty) 'Beispiele: $examples',
          ].join('\n'),
        ),
      ),
    );
  }

  Future<void> moveAbove(
    WidgetTester tester,
    String lower,
    String upper,
  ) async {
    final handle = find.descendant(
      of: _row(lower),
      matching: find.byType(ReorderableDragHandle),
    );
    await pumpUntilHittable(tester, handle);
    final start = tester.getCenter(handle);
    final targetY = tester.getCenter(_row(upper)).dy - 20;
    final gesture = await tester.startGesture(start);
    for (var step = 0; step < 10; step++) {
      await gesture.moveBy(Offset(0, (targetY - start.dy) / 10));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await gesture.up();
    await expectOrder(tester, lower, upper);
  }

  Future<void> expectOrder(WidgetTester tester, String upper, String lower) =>
      pumpUntil(
        tester,
        () =>
            _row(upper).hitTestable().evaluate().isNotEmpty &&
            _row(lower).hitTestable().evaluate().isNotEmpty &&
            tester.getTopLeft(_row(upper)).dy <
                tester.getTopLeft(_row(lower)).dy,
        reason: '$upper über $lower',
      );

  Future<void> deleteCategory(WidgetTester tester, String name) async {
    await _openAction(tester, name, 'Löschen');
    await _submit(tester, 'Löschen');
    await pumpUntilGone(tester, _row(name));
  }

  Future<void> deleteMarket(WidgetTester tester, String name) async {
    await _tap(
      tester,
      find.descendant(
        of: find.widgetWithText(AppBar, name),
        matching: find.byType(BackButton),
      ),
    );
    await _findMarket(tester, name);
    await _openAction(tester, name, 'Löschen');
    await _submit(tester, 'Löschen');
    await pumpUntilGone(tester, _row(name));
  }

  Future<void> verifyAccess() => _withRepository((repository) async {
    await repository.readMarkets();
  });

  Future<void> cleanup(Set<String> names) => _withRepository((
    repository,
  ) async {
    for (final market in await repository.readMarkets()) {
      if (names.contains(market.name)) await repository.deleteMarket(market);
    }
  });

  Future<void> _withRepository(
    Future<void> Function(MarketCatalogRepository) action,
  ) async {
    final container = ProviderContainer();
    final subscription = container.listen(
      marketCatalogRepositoryProvider,
      (_, _) {},
    );
    try {
      await action(subscription.read());
    } finally {
      subscription.close();
      container.dispose();
    }
  }

  Finder _row(String name) => find.widgetWithText(ListTile, name);

  Future<void> _findMarket(WidgetTester tester, String name) =>
      pumpUntilFoundScrolling(tester, _row(name), find.byType(Scrollable));

  Future<void> _add(WidgetTester tester, String tooltip) async {
    final button = find.byWidgetPredicate(
      (widget) =>
          widget is FloatingActionButton &&
          widget.tooltip == tooltip &&
          widget.onPressed != null,
    );
    await _tap(tester, button);
  }

  Future<void> _openAction(
    WidgetTester tester,
    String name,
    String label,
  ) async {
    await _tap(
      tester,
      find.descendant(
        of: _row(name),
        matching: find.byWidgetPredicate(
          (widget) => widget is PopupMenuButton<bool> && widget.enabled,
        ),
      ),
    );
    await _tap(tester, find.text(label));
  }

  Future<void> _enter(WidgetTester tester, String label, String value) async {
    final field = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == label,
    );
    await pumpUntilFound(tester, field.hitTestable());
    await tester.enterText(field.hitTestable(), value);
  }

  Future<void> _submit(WidgetTester tester, String label) =>
      _tap(tester, find.widgetWithText(FilledButton, label));

  Future<void> _tap(WidgetTester tester, Finder finder) async {
    final target = finder.hitTestable();
    await pumpUntil(
      tester,
      () => target.evaluate().length == 1,
      reason: 'Eindeutiges Tippziel erwartet: $finder',
    );
    await tester.tap(target);
  }
}
