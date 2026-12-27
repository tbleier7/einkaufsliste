// <module>
// How much room a full-height scrollable has to leave at its bottom for the
// floating action button in an edge-to-edge window. The FAB's geometry, and
// what the keyboard does to it, stop here — no screen has to guess at either.
// </module>

import 'package:flutter/material.dart';

/// The regular (non-mini, non-extended) [FloatingActionButton]'s margin above
/// `minViewPadding.bottom`, mirroring `kFloatingActionButtonMargin`.
const double _fabMargin = 16.0;

/// The regular [FloatingActionButton]'s height.
const double _fabHeight = 56.0;

/// Gap between the last list row and the FAB, so a row never touches it.
const double _gapAboveFab = 16.0;

// <description>
// How much room a full-height scrollable must leave at its bottom so the last
// row clears the floating action button in an edge-to-edge window. Holds the
// FAB's geometry and the keyboard's effect on it, so no screen has to guess.
// </description>
/// Padding for a full-height scrollable that sits behind a floating action
/// button in an edge-to-edge window.
///
/// `ReorderableListView` is not a `BoxScrollView`, so — unlike `ListView` with
/// a null padding — it never consumes `MediaQuery.padding` itself. At
/// targetSdk 36 edge-to-edge is unconditional, so the viewport's bottom edge
/// is the physical window bottom and the caller must reserve the inset.
///
/// Uses `MediaQuery.paddingOf`, not `viewPaddingOf`: when the keyboard is
/// open, `padding.bottom` goes to 0 (the keyboard already covers the
/// navigation bar), matching how the `Scaffold` itself positions the FAB.
EdgeInsets listPaddingBelowFab(BuildContext context, {double top = 8}) {
  final bottomInset = MediaQuery.paddingOf(context).bottom;
  return EdgeInsets.only(
    top: top,
    bottom: bottomInset + _fabMargin + _fabHeight + _gapAboveFab,
  );
}
