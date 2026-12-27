// <module>
// The recipes tab: the recipe-flagged lists as reorderable, swipe-to-delete
// rows, the placeholder shown when there are none, and the sole entry point
// into PDF import. `importPdf` is the picker-free half — read the PDF through
// the import service, open the preview or show the German refusal dialog —
// shared by the FAB, widget tests and the acceptance DSL; `RecipesScreen`'s
// FAB only adds the system file picker in front of it.
// </module>

import 'dart:async';

import 'package:einkaufsliste/core/crashlytics_reporter.dart';
import 'package:einkaufsliste/core/list_insets.dart';
import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/pdf_import/pdf_import.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/presentation/reorderable_drag_handle.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

// <description>
// The picker-free half of a PDF import: reads the recipe at [path] through
// the PDF import service and either opens the preview with the resulting
// draft, or shows the German dialog naming why the document was refused.
// Shared by the Recipes screen's FAB, its widget tests and the acceptance
// DSL — none of them drive the system file picker.
// </description>
/// Imports the PDF at [path] and navigates to the preview screen — or shows
/// an error dialog naming why the document was refused.
Future<void> importPdf(BuildContext context, String path) async {
  final service = await ProviderScope.containerOf(context, listen: false)
      .read(pdfImportServiceProvider.future);
  try {
    final draft = await service.readRecipe(path);
    if (!context.mounted) return;
    // Deliberately not awaited: `context.push`'s Future only completes when
    // the pushed route is later popped, so awaiting it here would block this
    // function — and every caller that awaits it — until the preview screen
    // closes.
    unawaited(context.push('/lists/pdf-preview', extra: draft));
  } on PdfImportException catch (e) {
    if (!context.mounted) return;
    switch (e) {
      case PdfUnreadableException():
        _showImportErrorDialog(
          context,
          title: 'PDF nicht lesbar',
          message: 'Aus dieser PDF konnte kein Text extrahiert werden.',
        );
      case NoZutatenSectionException():
        _showImportErrorDialog(
          context,
          title: 'Keine Zutaten gefunden',
          message: 'Diese PDF enthält keinen Abschnitt "Zutaten".',
        );
    }
  }
}

void _showImportErrorDialog(
  BuildContext context, {
  required String title,
  required String message,
}) {
  showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

// <description>
// The recipes tab: watches the recipe-flagged lists and chooses between the
// empty state and the tile list. Owns the entry point into the PDF import
// flow — picking a file and handing it to the preview route.
// </description>
class RecipesScreen extends ConsumerWidget {
  const RecipesScreen({super.key, this.onImportPdf});

  /// Injectable for testing; defaults to the real file-picker + import flow.
  final Future<void> Function(BuildContext)? onImportPdf;

  Future<void> _pickAndImport(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    final path = result?.files.single.path;
    if (path != null && context.mounted) {
      await importPdf(context, path);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recipesAsync = ref.watch(myRecipesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Rezepte')),
      body: recipesAsync.when(
        data: (recipes) => recipes.isEmpty
            ? const _EmptyState()
            : RecipeTilesList(recipes: recipes),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Fehler: $e')),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => (onImportPdf ?? _pickAndImport)(context),
        tooltip: 'PDF importieren',
        child: const Icon(Icons.picture_as_pdf),
      ),
    );
  }
}

// <description>
// The non-empty body of the recipes tab: renders a set of recipe lists as
// reorderable, swipe-to-delete rows that navigate into their items.
// </description>
class RecipeTilesList extends ConsumerStatefulWidget {
  const RecipeTilesList({super.key, required this.recipes});

  final List<ShoppingList> recipes;

  @override
  ConsumerState<RecipeTilesList> createState() => _RecipeTilesListState();
}

// <description>
// Holds the optimistic ordering shown while a reorder is being persisted, and
// knows when the incoming server order has caught up so the override can be
// dropped. Rolls back and warns on a failed reorder; confirms and performs
// deletion of a swiped recipe.
// </description>
class _RecipeTilesListState extends ConsumerState<RecipeTilesList> {
  List<ShoppingList>? _optimisticRecipes;

  @override
  void didUpdateWidget(RecipeTilesList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_optimisticRecipes != null) {
      final optIds = _optimisticRecipes!.map((l) => l.id).join();
      final incomingIds = widget.recipes.map((l) => l.id).join();
      if (optIds == incomingIds) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _optimisticRecipes = null);
        });
      }
    }
  }

  Future<void> _onReorder(
      BuildContext context, int oldIndex, int newIndex) async {
    final current = _optimisticRecipes ?? widget.recipes;
    final reordered = [...current];
    final moved = reordered.removeAt(oldIndex);
    final insertIndex = newIndex > oldIndex ? newIndex - 1 : newIndex;
    reordered.insert(insertIndex, moved);

    setState(() => _optimisticRecipes = reordered);

    try {
      await ref
          .read(listRepositoryProvider)
          .reorderLists(reordered.map((l) => l.id).toList());
    } catch (e, s) {
      unawaited(CrashlyticsReporter.recordError(e, s));
      if (mounted) setState(() => _optimisticRecipes = null);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Reihenfolge konnte nicht gespeichert werden.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final recipes = _optimisticRecipes ?? widget.recipes;
    return ReorderableListView.builder(
      padding: listPaddingBelowFab(context),
      buildDefaultDragHandles: false,
      itemCount: recipes.length,
      onReorder: (oldIndex, newIndex) =>
          _onReorder(context, oldIndex, newIndex),
      proxyDecorator: (child, index, animation) => Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: child,
      ),
      itemBuilder: (context, i) {
        final recipe = recipes[i];
        return Dismissible(
          key: ValueKey(recipe.id),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: Alignment.centerRight,
            color: Theme.of(context).colorScheme.error,
            padding: const EdgeInsets.only(right: 20),
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          confirmDismiss: (_) async {
            return await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Rezept löschen?'),
                content:
                    Text('"${recipe.name}" wird unwiderruflich gelöscht.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text('Abbrechen'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('Löschen'),
                  ),
                ],
              ),
            );
          },
          onDismissed: (_) async {
            try {
              await ref.read(listRepositoryProvider).deleteList(recipe.id);
              ref.invalidate(myRecipesProvider);
            } catch (e, s) {
              unawaited(CrashlyticsReporter.recordError(e, s));
              ref.invalidate(myRecipesProvider);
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
            }
          },
          child: ListTile(
            leading: ReorderableDragHandle(index: i),
            title: Text(recipe.name),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go(
              '/lists/${recipe.id}/items',
              extra: recipe.name,
            ),
          ),
        );
      },
    );
  }
}

// <description>
// The zero-recipes placeholder — explains that no recipes exist yet and
// points at PDF import as the way to get one.
// </description>
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.menu_book_outlined, size: 64, color: Colors.grey),
          SizedBox(height: 16),
          Text(
            'Noch keine Rezepte.',
            style: TextStyle(fontSize: 18, color: Colors.grey),
          ),
          SizedBox(height: 8),
          Text(
            'PDF importieren',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
