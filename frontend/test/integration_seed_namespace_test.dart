import 'package:flutter_test/flutter_test.dart';

import '../integration_test/seed_namespace.dart';

void main() {
  group('seedNamespace', () {
    test('is stable within the same process', () {
      final first = seedNamespace;
      final second = seedNamespace;
      expect(first, equals(second));
    });

    test('starts with TEST_', () {
      expect(seedNamespace, startsWith('TEST_'));
    });
  });

  group('uniqueTestName', () {
    test('output begins with seedNamespace', () {
      final name = buildUniqueTestName('foo');
      expect(name, startsWith(seedNamespace));
    });

    test('output contains the given prefix', () {
      final name = buildUniqueTestName('myprefix');
      expect(name, contains('myprefix'));
    });
  });

  group('currentRunOrphanPattern', () {
    test('equals seedNamespace followed by %', () {
      expect(currentRunOrphanPattern(), equals('$seedNamespace%'));
    });

    test('does NOT match a row name from a different namespace', () {
      const otherNamespace = 'TEST_OTHER_RUN_abc123_';
      final otherName = '${otherNamespace}delete_xyz';
      final pattern = currentRunOrphanPattern();
      // pattern is like 'TEST_<epoch>_<rand>_%'; the other run's name
      // begins with a different namespace, so it must NOT match this run's pattern
      expect(otherName, isNot(startsWith(pattern.replaceAll('%', ''))));
    });
  });

  group('agedOrphanCutoff', () {
    test('returns a time strictly before now', () {
      final now = DateTime.now();
      final cutoff = agedOrphanCutoff(now);
      expect(cutoff.isBefore(now), isTrue);
    });

    test('cutoff is 30 minutes before now', () {
      final now = DateTime(2025, 6, 1, 12, 0, 0);
      final cutoff = agedOrphanCutoff(now);
      expect(cutoff, equals(now.subtract(const Duration(minutes: 30))));
    });
  });
}
