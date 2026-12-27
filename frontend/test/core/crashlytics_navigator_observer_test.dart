import 'package:einkaufsliste/core/crashlytics_navigator_observer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Minimal stub route whose [settings.name] is controllable.
class _StubRoute extends Route<void> {
  _StubRoute(String? name)
      : super(settings: RouteSettings(name: name));
}

void main() {
  group('CrashlyticsNavigatorObserver', () {
    test('didPush logs a "push:" breadcrumb naming the pushed route', () {
      final logged = <String>[];
      final observer = CrashlyticsNavigatorObserver(log: logged.add);

      observer.didPush(_StubRoute('lists'), null);

      expect(logged, hasLength(1));
      expect(logged.first, startsWith('push:'));
      expect(logged.first, contains('lists'));
    });

    test('didPop logs a "pop:" breadcrumb naming popped and destination routes',
        () {
      final logged = <String>[];
      final observer = CrashlyticsNavigatorObserver(log: logged.add);

      observer.didPop(_StubRoute('items'), _StubRoute('lists'));

      expect(logged, hasLength(1));
      expect(logged.first, startsWith('pop:'));
      // The destination (previousRoute) is recorded so the trail reconstructs
      // where the user actually lands.
      expect(logged.first, contains('items'));
      expect(logged.first, contains('lists'));
    });

    test('push and pop of the same route produce distinguishable breadcrumbs',
        () {
      final logged = <String>[];
      final observer = CrashlyticsNavigatorObserver(log: logged.add);

      observer.didPush(_StubRoute('items'), _StubRoute('lists'));
      observer.didPop(_StubRoute('items'), _StubRoute('lists'));

      expect(logged[0], isNot(equals(logged[1])));
      expect(logged[0], startsWith('push:'));
      expect(logged[1], startsWith('pop:'));
    });

    test('didReplace logs a "replace:" breadcrumb naming old and new routes',
        () {
      final logged = <String>[];
      final observer = CrashlyticsNavigatorObserver(log: logged.add);

      observer.didReplace(
        newRoute: _StubRoute('recipes'),
        oldRoute: _StubRoute('lists'),
      );

      expect(logged, hasLength(1));
      expect(logged.first, startsWith('replace:'));
      expect(logged.first, contains('recipes'));
      expect(logged.first, contains('lists'));
    });

    test('logs "unknown" when route has no name', () {
      final logged = <String>[];
      final observer = CrashlyticsNavigatorObserver(log: logged.add);

      // Route with a null name.
      observer.didPush(_StubRoute(null), null);

      expect(logged, hasLength(1));
      expect(logged.first, contains('unknown'));
    });
  });
}
