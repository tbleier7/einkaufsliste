import 'package:flutter_test/flutter_test.dart';

import '../integration_test/test_helpers.dart';

void main() {
  group('waitUntil', () {
    test('returns immediately when predicate already holds', () async {
      var callCount = 0;
      final result = await waitUntil<int>(
        read: () async {
          callCount++;
          return 42;
        },
        predicate: (v) => v == 42,
        timeout: const Duration(seconds: 5),
        interval: const Duration(milliseconds: 10),
      );
      expect(result, equals(42));
      expect(callCount, equals(1));
    });

    test('returns once reader evolves to satisfy predicate', () async {
      var callCount = 0;
      final result = await waitUntil<int>(
        read: () async {
          callCount++;
          return callCount; // 1 then 2 then 3...
        },
        predicate: (v) => v >= 3,
        timeout: const Duration(seconds: 5),
        interval: const Duration(milliseconds: 10),
      );
      expect(result, greaterThanOrEqualTo(3));
      expect(callCount, greaterThanOrEqualTo(3));
    });

    test('throws TestFailure when predicate never holds within timeout',
        () async {
      expect(
        () => waitUntil<int>(
          read: () async => 0,
          predicate: (v) => v == 99,
          timeout: const Duration(milliseconds: 50),
          interval: const Duration(milliseconds: 10),
        ),
        throwsA(isA<TestFailure>()),
      );
    });
  });
}
