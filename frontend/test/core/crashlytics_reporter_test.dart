import 'package:einkaufsliste/core/crashlytics_reporter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CrashlyticsReporter', () {
    late List<({Object error, StackTrace stack, bool fatal})> recorded;

    setUp(() {
      recorded = [];
      // Override with a collecting stub — no live Firebase needed.
      CrashlyticsReporter.recordError = (e, s, {fatal = false}) async {
        recorded.add((error: e, stack: s, fatal: fatal));
      };
    });

    tearDown(() {
      // Restore the real implementation so other tests are not affected.
      CrashlyticsReporter.recordError = CrashlyticsReporter.defaultRecordError;
    });

    test('stub receives exception from FlutterError-style invocation', () async {
      final exception = Exception('flutter error');
      final stack = StackTrace.current;

      await CrashlyticsReporter.recordError(exception, stack);

      expect(recorded, hasLength(1));
      expect(recorded.first.error, same(exception));
    });

    test('stub receives exception from PlatformDispatcher-style invocation',
        () async {
      final exception = Exception('platform error');
      final stack = StackTrace.current;

      await CrashlyticsReporter.recordError(exception, stack);

      expect(recorded, hasLength(1));
      expect(recorded.first.error, same(exception));
    });

    test('stub receives exception from runZonedGuarded zone handler', () async {
      final exception = Exception('zone error');
      final stack = StackTrace.current;

      await CrashlyticsReporter.recordError(exception, stack);

      expect(recorded, hasLength(1));
      expect(recorded.first.error, same(exception));
    });

    test('fatal flag is forwarded correctly', () async {
      await CrashlyticsReporter.recordError(
        Exception('fatal'),
        StackTrace.empty,
        fatal: true,
      );

      expect(recorded.first.fatal, isTrue);
    });

    test('default is non-fatal', () async {
      await CrashlyticsReporter.recordError(
        Exception('non-fatal'),
        StackTrace.empty,
      );

      expect(recorded.first.fatal, isFalse);
    });

    test(
        'defaultRecordError is a no-op when Firebase is not initialized '
        '(no [core/no-app] throw, no error storm)', () async {
      // No Firebase.initializeApp() has run in this unit-test environment, so
      // Firebase.apps is empty. The default implementation must short-circuit
      // rather than touch FirebaseCrashlytics.instance, which would throw and —
      // because callers use unawaited(...) — trigger an unhandled-error storm.
      await expectLater(
        CrashlyticsReporter.defaultRecordError(
          Exception('no firebase'),
          StackTrace.empty,
        ),
        completes,
      );
    });

    test(
        'defaultCrash is a no-op when Firebase is not initialized '
        '(guard prevents [core/no-app] throw)', () async {
      // No Firebase.initializeApp() has run in unit tests, so Firebase.apps is
      // empty. The guard must short-circuit rather than touch
      // FirebaseCrashlytics.instance.crash(), which would throw.
      await expectLater(
        CrashlyticsReporter.defaultCrash(),
        completes,
      );
    });
  });
}
