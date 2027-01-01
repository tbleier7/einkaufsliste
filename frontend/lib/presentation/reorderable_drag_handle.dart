// <module>
// The grab affordance every reorderable list in the app shares: a thumb-sized
// target, fully opaque to touch, that starts its row's drag when it belongs to
// a live row.
// </module>

import 'package:flutter/material.dart';

// <description>
// Owns the grab affordance for reordering a row: presents a thumb-sized
// target that is fully opaque to touch and, when it belongs to a live row,
// starts that row's drag.
// </description>
/// A drag handle widget for [ReorderableListView] rows.
///
/// After a drop, the owning list shows the new order immediately. Keep it
/// visible until persistence is confirmed, even if an older snapshot arrives.
/// If persistence fails, restore the confirmed order and tell the user.
///
/// Renders a ≥48×48 dp hit area containing [Icons.drag_handle].
/// When [index] is non-null the hit area is wrapped in a
/// [ReorderableDragStartListener] so dragging the enlarged target
/// initiates a reorder. When [index] is null the widget renders
/// the same-sized box without a listener — suitable for use in
/// a `proxyDecorator` (the floating drag image) where interactivity
/// is not required.
class ReorderableDragHandle extends StatelessWidget {
  const ReorderableDragHandle({super.key, this.index});

  /// The row index passed to [ReorderableDragStartListener].
  /// Pass `null` for the static/proxy variant (no listener).
  final int? index;

  @override
  Widget build(BuildContext context) {
    // The transparent ColoredBox makes the *entire* 48×48 box opaque to hit
    // testing (its render object uses HitTestBehavior.opaque). Without it the
    // ReorderableDragStartListener's Listener defers to its child and only the
    // 24dp glyph would be grabbable — leaving the enlarged area cosmetic.
    const handle = SizedBox(
      width: 48,
      height: 48,
      child: ColoredBox(
        color: Colors.transparent,
        child: Center(
          child: Icon(Icons.drag_handle),
        ),
      ),
    );

    if (index != null) {
      return ReorderableDragStartListener(
        index: index!,
        child: handle,
      );
    }

    return handle;
  }
}
