// <module>
// The vetting step between parsing a recipe PDF and creating a real list: takes
// the draft the service produced and lets the user rename, drop and correct
// before handing the surviving draft back to the service to create.
// </module>

import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/pdf_import/pdf_import.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

// <description>
// The vetting step between parsing a recipe PDF and creating a real list:
// takes the service's draft as its starting point and hands the user a
// chance to correct it before it is created.
// </description>
class PdfImportPreviewScreen extends ConsumerStatefulWidget {
  const PdfImportPreviewScreen({super.key, required this.draft});

  final RecipeDraft draft;

  @override
  ConsumerState<PdfImportPreviewScreen> createState() =>
      _PdfImportPreviewScreenState();
}

// <description>
// Owns the editable draft of the import — the working copy of the parsed
// items, the list-name field, and the in-flight flag while committing. Knows
// how to rename or drop a single item, and hands the surviving draft to the
// service to create.
// </description>
class _PdfImportPreviewScreenState
    extends ConsumerState<PdfImportPreviewScreen> {
  bool _isLoading = false;
  late final TextEditingController _nameController;
  late List<ParsedItem> _items;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.draft.name);
    _items = List<ParsedItem>.of(widget.draft.items);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    setState(() => _isLoading = true);
    try {
      final service = await ref.read(pdfImportServiceProvider.future);
      final newList = await service.createRecipe(
        widget.draft.copyWith(
          name: _nameController.text.trim(),
          items: _items,
        ),
      );
      if (!mounted) return;
      // Realtime subscription on shopping_lists doesn't reliably deliver the
      // freshly inserted row (membership row is written after the list row, so
      // RLS may filter the INSERT event). Force a re-fetch so the lists screen
      // shows the new list when the user pops back.
      ref.invalidate(myListsProvider);
      context.go('/lists/${newList.id}/items', extra: newList.name);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Liste konnte nicht erstellt werden.')),
      );
      setState(() => _isLoading = false);
    }
  }

  void _editItem(int index) {
    final item = _items[index];
    final nameCtrl = TextEditingController(text: item.name);
    final qtyCtrl = TextEditingController(text: item.quantity.toString());

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Zutat bearbeiten'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('edit_item_name_field'),
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            TextField(
              key: const ValueKey('edit_item_quantity_field'),
              controller: qtyCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Menge'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            key: const ValueKey('save_edit_button'),
            onPressed: () {
              final newQty =
                  int.tryParse(qtyCtrl.text.trim()) ?? item.quantity;
              final newName = nameCtrl.text.trim();
              if (newName.isNotEmpty) {
                setState(() =>
                    _items[index] = ParsedItem(quantity: newQty, name: newName));
              }
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('PDF importieren')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              key: const ValueKey('list_name_field'),
              controller: _nameController,
              style: theme.textTheme.titleLarge,
              decoration: const InputDecoration(labelText: 'Listenname'),
            ),
          ),
          const Divider(),
          Expanded(
            child: ListView.builder(
              itemCount: _items.length,
              itemBuilder: (context, i) {
                final item = _items[i];
                return ListTile(
                  leading: SizedBox(
                    width: 32,
                    child: Text(
                      '${item.quantity}x',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.end,
                    ),
                  ),
                  title: Text(item.name),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: ValueKey('edit_item_$i'),
                        icon: const Icon(Icons.edit),
                        onPressed: () => _editItem(i),
                      ),
                      IconButton(
                        key: ValueKey('delete_item_$i'),
                        icon: const Icon(Icons.delete),
                        onPressed: () =>
                            setState(() => _items.removeAt(i)),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: _isLoading
          ? const FloatingActionButton(
              heroTag: null,
              onPressed: null,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : FloatingActionButton.extended(
              key: const ValueKey('confirm_import_button'),
              heroTag: null,
              onPressed: _confirm,
              icon: const Icon(Icons.check),
              label: const Text('Erstellen'),
            ),
    );
  }
}
