import 'dart:math';

/// Per-process seed namespace for integration-test row isolation.
///
/// Every row seeded in one test-process run carries this prefix, so:
/// 1. `sweepTestOrphans` can delete ONLY this run's rows (by the exact
///    namespace) plus aged orphans from dead runs (by `TEST_` + `created_at`
///    cutoff), never touching a concurrently-running CI run's fresh rows.
/// 2. `uniqueTestName` produces names that are attributable to exactly one run.
///
/// Initialized once when first accessed; stable for the lifetime of the process.
final String seedNamespace = _initSeedNamespace();

String _initSeedNamespace() {
  final now = DateTime.now();
  final epoch = now.millisecondsSinceEpoch;
  final rand = Random().nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
  return 'TEST_${epoch}_${rand}_';
}

/// Builds a unique throwaway row name scoped to this run's [seedNamespace].
/// The returned string begins with [seedNamespace] so `sweepTestOrphans` can
/// identify it as belonging to the current run.
String buildUniqueTestName(String prefix) {
  // 8-hex random suffix keeps names short while being collision-resistant
  // within a single run.
  final suffix = Random().nextInt(0xFFFFFFFF).toRadixString(16).padLeft(8, '0');
  return '$seedNamespace${prefix}_$suffix';
}

/// Returns the LIKE pattern that matches ONLY the current run's seeded rows.
/// Use in delete (1) of the two-step sweep: reap this run's own leaked rows.
String currentRunOrphanPattern() => '$seedNamespace%';

/// Returns the ISO-8601 cutoff before which a `TEST_%` row is considered an
/// orphan from a long-dead run and safe to reap. A concurrently-running CI
/// run's rows are always NEWER than this cutoff (they were seeded in the last
/// few seconds / minutes), so they are never matched by delete (2) of the sweep.
///
/// Cutoff is 30 minutes before [now].
DateTime agedOrphanCutoff(DateTime now) =>
    now.subtract(const Duration(minutes: 30));
