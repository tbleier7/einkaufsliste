// <module>
// Asks which list to import from: shows the household's recipes and its plain
// lists as two labelled sections, keeps the current list out of the choices,
// and answers with the picked list or with nothing.
// </module>

import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// <description>
// Asks the user to choose a source list to import from: knows the recipes
// and lists the household belongs to, keeps the current list out of the
// choices, and answers with the picked list (or nothing).
// </description>
/// Shows recipes first, then regular lists (excluding [currentListId]).
/// Returns the tapped [ShoppingList] or null if dismissed.
class ListPickerDialog extends ConsumerWidget {
  const ListPickerDialog({super.key, required this.currentListId});

  final String currentListId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listsAsync = ref.watch(myListsProvider);
    final recipesAsync = ref.watch(myRecipesProvider);

    return AlertDialog(
      title: const Text('Importieren'),
      content: SizedBox(
        width: double.maxFinite,
        child: _buildContent(context, listsAsync, recipesAsync),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop<ShoppingList>(null),
          child: const Text('Abbrechen'),
        ),
      ],
    );
  }

  Widget _buildContent(
    BuildContext context,
    AsyncValue<List<ShoppingList>> listsAsync,
    AsyncValue<List<ShoppingList>> recipesAsync,
  ) {
    if (listsAsync.isLoading || recipesAsync.isLoading) {
      return const SizedBox(
        height: 80,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (listsAsync.hasError) return Text('Fehler: ${listsAsync.error}');
    if (recipesAsync.hasError) return Text('Fehler: ${recipesAsync.error}');

    final recipes = recipesAsync.requireValue
        .where((l) => l.id != currentListId)
        .toList();
    final lists = listsAsync.requireValue
        .where((l) => l.id != currentListId)
        .toList();

    if (recipes.isEmpty && lists.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text('Keine weiteren Listen vorhanden.'),
      );
    }

    return ListView(
      shrinkWrap: true,
      children: [
        if (recipes.isNotEmpty) ...[
          const _SectionHeader('Rezepte'),
          for (final r in recipes)
            ListTile(
              title: Text(r.name),
              onTap: () => Navigator.of(context).pop<ShoppingList>(r),
            ),
        ],
        if (lists.isNotEmpty) ...[
          const _SectionHeader('Listen'),
          for (final l in lists)
            ListTile(
              title: Text(l.name),
              onTap: () => Navigator.of(context).pop<ShoppingList>(l),
            ),
        ],
      ],
    );
  }
}

// <description>
// Labels one group inside the picker — recipes versus plain lists — so the
// two kinds of source read as separate sections.
// </description>
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 4),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}
