// <module>
// One shopping item as a row: checkbox, quantity stepper, drag handle, and
// swipe-to-delete with undo, plus the rename dialog. Everything a single row
// can do to itself lives here; coordinating rows against each other is the
// screen's.
// </module>

import 'package:einkaufsliste/core/item_providers.dart';
import 'package:einkaufsliste/core/logger.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:einkaufsliste/presentation/name_input_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// <description>
// Renders one shopping item as a swipe-to-delete row with checkbox, optional
// drag handle and check-pulse highlight. Owns the delete/undo flow and the
// rename dialog; delegates check coordination upward via [onToggle].
// </description>
class ItemTile extends ConsumerWidget {
  const ItemTile({
    super.key,
    required this.item,
    this.dragHandle,
    this.showDismissible = true,
    this.onToggle,
    this.pulseStartedAt,
    this.checkboxOverride,
    this.onDismissed,
  });

  final ShoppingItem item;

  /// Optional drag handle widget shown as the leading icon in reorderable lists.
  final Widget? dragHandle;

  /// When false, skips the Dismissible wrapper so the proxy widget in a
  /// SliverReorderableList does not contain the Dismissible background
  /// Container, which would otherwise expand to fill the overlay.
  final bool showDismissible;

  /// Invoked when the user taps the checkbox. The screen owns toggle
  /// coordination (optimistic state, serialization, snackbars).
  final VoidCallback? onToggle;

  /// When non-null, marks the moment a pulse highlight should start. Wired
  /// into a TweenAnimationBuilder in Phase 4; declared here so Phase 1 tile
  /// callers can already pass it through.
  final DateTime? pulseStartedAt;

  /// When non-null, overrides the checkbox display value independently of
  /// [item.isChecked]. Used during the 250ms Stage-1 hold to show the new
  /// checkbox state before the sliver move happens.
  final bool? checkboxOverride;

  /// Invoked when the [Dismissible]'s own removal animation finishes. The
  /// screen owns hiding the row immediately (optimistic local state) instead
  /// of waiting on the realtime DELETE echo to update the underlying list —
  /// see #37. Without this, Dismissible has no `onDismissed` handler, and if
  /// its animation completes before the stream catches up, Flutter asserts
  /// ("A dismissed Dismissible widget is still part of the tree"), which
  /// corrupts that frame's build and, as a side effect, prevents the delete
  /// SnackBar's entrance animation from ever completing — so its auto-dismiss
  /// Timer (armed only once the entrance animation reaches
  /// AnimationStatus.completed, see ScaffoldMessengerState.build) never arms.
  final VoidCallback? onDismissed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tile = ListTile(
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ?dragHandle,
          Checkbox(
            value: checkboxOverride ?? item.isChecked,
            onChanged: onToggle == null ? null : (_) => onToggle!(),
          ),
        ],
      ),
      title: Text(
        item.quantity > 1 ? '${item.quantity}× ${item.name}' : item.name,
        style: item.isChecked
            ? const TextStyle(
                decoration: TextDecoration.lineThrough,
                color: Colors.grey,
              )
            : null,
      ),
      trailing: _QuantityControl(item: item),
      onLongPress: () => _showRenameDialog(context, ref),
    );

    final pulsed = TweenAnimationBuilder<double>(
      key: pulseStartedAt == null ? null : ValueKey(pulseStartedAt),
      tween: Tween(begin: 1.0, end: 0.0),
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOut,
      builder: (context, t, child) => Container(
        color: Theme.of(context).colorScheme.primaryContainer.withValues(
              alpha: pulseStartedAt == null ? 0 : t,
            ),
        // The ListTile paints its background and ink splashes on the nearest
        // Material ancestor. Without an intervening Material the pulse
        // Container's color would hide those effects (and Flutter 3.44+ asserts
        // on it). A transparent Material lets the pulse colour show through
        // while giving the ListTile a Material to paint on.
        child: Material(type: MaterialType.transparency, child: child),
      ),
      child: tile,
    );

    if (!showDismissible) return pulsed;

    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.startToEnd,
      dismissThresholds: const {DismissDirection.startToEnd: 0.9},
      background: Container(
        alignment: Alignment.centerLeft,
        color: Theme.of(context).colorScheme.error,
        padding: const EdgeInsets.only(left: 20),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      // Run the delete itself in confirmDismiss (which fires the instant the
      // drag crosses the threshold): when a search query is active the list
      // rebuilds during the dismiss animation (realtime echo + the optimistic
      // check-hold), tearing the Dismissible down before onDismissed would
      // run and silently dropping the delete. confirmDismiss fires reliably;
      // returning true lets the row animate out. No eager invalidate of
      // itemsStreamProvider here (see #37) — deleteItem already evicts the
      // row from the local cache and the realtime DELETE echo removes it from
      // the live stream, so an invalidate is unnecessary.
      //
      // onDismissed (below) still matters even though the delete work already
      // happened in confirmDismiss: it fires once Dismissible's own removal
      // animation completes, and the screen uses it to hide the row from its
      // local optimistic state *immediately*. Without that, if Dismissible's
      // animation finishes before the realtime echo updates the underlying
      // list (a real race — the echo is a network round-trip), Dismissible is
      // asked to rebuild with the same item still present and Flutter
      // asserts ("A dismissed Dismissible widget is still part of the
      // tree").
      onDismissed: onDismissed == null ? null : (_) => onDismissed!(),
      confirmDismiss: (_) async {
        // Capture item snapshot before deletion so it can be passed to
        // restoreItem if the user taps "Rückgängig".
        final deletedItem = item;
        // Resolve the repo eagerly so the SnackBar action closure can call
        // restoreItem without touching `ref` (which becomes invalid once the
        // Dismissible removes this widget from the tree).
        final container = ProviderScope.containerOf(context, listen: false);
        try {
          final repo = await ref.read(itemRepositoryProvider.future);
          await repo.deleteItem(item.id, listId: item.listId);
          if (context.mounted) {
            // Capture the messenger and error colour while `context` is still
            // mounted: the restore action fires up to 4s later, after the
            // Dismissible has removed this tile, so the closure must not touch
            // `context`. The ScaffoldMessengerState outlives the tile.
            final messenger = ScaffoldMessenger.of(context);
            final errorColor = Theme.of(context).colorScheme.error;
            messenger.hideCurrentSnackBar();
            messenger.showSnackBar(
              SnackBar(
                duration: const Duration(seconds: 4),
                // Flutter defaults `persist` to true whenever `action` is
                // set (SnackBar.persist = persist ?? action != null), which
                // suppresses the auto-dismiss timer entirely — that default
                // is the actual root cause of #37, not anything about the
                // delete flow itself (confirmed: any SnackBar with an action
                // anywhere in this app never timed out; the only variable
                // that mattered was this flag). Force it off so the banner
                // still times out on its own while "Rückgängig" keeps
                // working via the action tap.
                persist: false,
                action: SnackBarAction(
                  label: 'Rückgängig',
                  onPressed: () async {
                    try {
                      final repo = await container
                          .read(itemRepositoryProvider.future);
                      await repo.restoreItem(deletedItem);
                      container
                          .invalidate(itemsStreamProvider(deletedItem.listId));
                    } catch (e, s) {
                      log.e('restoreItem failed', error: e, stackTrace: s);
                      messenger.showSnackBar(
                        SnackBar(
                          content: const Text(
                            'Wiederherstellen fehlgeschlagen.',
                          ),
                          backgroundColor: errorColor,
                        ),
                      );
                    }
                  },
                ),
                content: const Text('Element gelöscht'),
              ),
            );
          }
          return true;
        } catch (e, s) {
          log.e('deleteItem failed', error: e, stackTrace: s);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text(
                  'Löschen fehlgeschlagen. Möglicherweise fehlt die Berechtigung.',
                ),
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
            );
          }
          return false;
        }
      },
      child: pulsed,
    );
  }

  Future<void> _showRenameDialog(BuildContext context, WidgetRef ref) async {
    final newName = await showNameInputDialog(
      context,
      title: 'Umbenennen',
      confirmLabel: 'Speichern',
      initialText: item.name,
    );
    if (newName == null || newName.isEmpty) return;
    try {
      final repo = await ref.read(itemRepositoryProvider.future);
      await repo.renameItem(item.id, newName);
      ref.invalidate(itemsStreamProvider(item.listId));
    } catch (e, s) {
      log.e('renameItem failed', error: e, stackTrace: s);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler beim Umbenennen: $e')),
        );
      }
    }
  }
}

// <description>
// The trailing minus/plus stepper for one item's quantity. Knows the floor of
// one (disabling decrement there) and persists each step through the item
// repository, reporting a failed write as a snackbar.
// </description>
class _QuantityControl extends ConsumerWidget {
  const _QuantityControl({required this.item});

  final ShoppingItem item;

  Future<void> _adjust(BuildContext context, WidgetRef ref, int newQty) async {
    try {
      final repo = await ref.read(itemRepositoryProvider.future);
      await repo.setQuantity(item.id, newQty);
      ref.invalidate(itemsStreamProvider(item.listId));
    } catch (e, s) {
      log.e('setQuantity failed', error: e, stackTrace: s);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          iconSize: 20,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          icon: const Icon(Icons.remove),
          color: item.quantity == 1
              ? Theme.of(context).disabledColor
              : null,
          onPressed: item.quantity == 1
              ? null
              : () => _adjust(context, ref, item.quantity - 1),
        ),
        if (item.quantity > 1)
          Text(
            '${item.quantity}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        IconButton(
          iconSize: 20,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          icon: const Icon(Icons.add),
          onPressed: () => _adjust(context, ref, item.quantity + 1),
        ),
      ],
    );
  }
}
