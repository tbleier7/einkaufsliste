// <module>
// The modal that names and creates a new shopping list: the one place the
// overview hands naming over to the user, and the one that reports back inline
// when the create fails rather than closing over the error.
// </module>

import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/logger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// <description>
// The modal entry point for naming a brand-new shopping list; the only
// place the list-overview hands naming and creation over to the user.
// </description>
class CreateListDialog extends ConsumerStatefulWidget {
  const CreateListDialog({super.key});

  @override
  ConsumerState<CreateListDialog> createState() => _CreateListDialogState();
}

// <description>
// Owns the typed-in name and the in-flight/idle state of the submit button,
// rejects an empty name, and asks the list repository to create the list —
// then invalidates the lists query and closes, or reports the error inline.
// </description>
class _CreateListDialogState extends ConsumerState<CreateListDialog> {
  final _ctrl = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _ctrl.text.trim();
    if (name.isEmpty) return;

    setState(() => _loading = true);
    try {
      await ref.read(listRepositoryProvider).createList(name);
      ref.invalidate(myListsProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (e, s) {
      log.e('createList dialog failed', error: e, stackTrace: s);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Neue Liste'),
      content: TextField(
        key: const ValueKey('create_list_name_field'),
        controller: _ctrl,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _create(),
        decoration: const InputDecoration(
          labelText: 'Listenname',
          hintText: 'z. B. Wocheneinkauf',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          key: const ValueKey('create_list_submit_button'),
          onPressed: _loading ? null : _create,
          child: _loading
              ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Erstellen'),
        ),
      ],
    );
  }
}
