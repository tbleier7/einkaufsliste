// <module>
// The bottom-anchored bar that creates items in one list: owns the draft name,
// blocks a second submit while one is in flight, and keeps the typed text on
// the screen when the write fails.
// </module>

import 'package:einkaufsliste/core/item_providers.dart';
import 'package:einkaufsliste/core/logger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// <description>
// The bottom-anchored entry point for creating items in one list; knows only
// which list it writes into and defers the write to the item repository.
// </description>
class AddItemBar extends ConsumerStatefulWidget {
  const AddItemBar({super.key, required this.listId});

  final String listId;

  @override
  ConsumerState<AddItemBar> createState() => _AddItemBarState();
}

// <description>
// Owns the draft item name and the in-flight submit latch: trims and rejects
// empty input, blocks a second submit behind a spinner, clears the field on
// success, and surfaces a failure as a snackbar without losing the text.
// </description>
class _AddItemBarState extends ConsumerState<AddItemBar> {
  final _ctrl = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final name = _ctrl.text.trim();
    if (name.isEmpty) return;

    setState(() => _loading = true);
    try {
      final repo = await ref.read(itemRepositoryProvider.future);
      await repo.addItem(widget.listId, name);
      ref.invalidate(itemsStreamProvider(widget.listId));
      _ctrl.clear();
    } catch (e, s) {
      log.e('addItem failed', error: e, stackTrace: s);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler beim Hinzufügen: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('add_item_field'),
                controller: _ctrl,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _add(),
                decoration: const InputDecoration(
                  hintText: 'Artikel hinzufügen…',
                  border: OutlineInputBorder(),
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              key: const ValueKey('add_item_submit'),
              onPressed: _loading ? null : _add,
              icon: _loading
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add),
            ),
          ],
        ),
      ),
    );
  }
}
