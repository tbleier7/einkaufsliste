// <module>
// The household's list overview and the app's home screen: every list the user
// belongs to, the way into a list, into recipes and into settings, and the
// drag, swipe and tap each row carries.
// </module>

import 'dart:async';

import 'package:einkaufsliste/core/backend_failure.dart';
import 'package:einkaufsliste/core/crashlytics_reporter.dart';
import 'package:einkaufsliste/core/list_insets.dart';
import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/presentation/create_list_dialog.dart';
import 'package:einkaufsliste/presentation/reorderable_drag_handle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

// <description>
// The household's list overview and the app's home screen: shows every list
// the user belongs to and is the way into a list, into recipes and settings,
// and into creating a new list.
// </description>
class ListsScreen extends ConsumerStatefulWidget {
  const ListsScreen({super.key});

  @override
  ConsumerState<ListsScreen> createState() => _ListsScreenState();
}

// <description>
// Shows session restoration and list loading through one recoverable state,
// with a read-only retry, and opens the create-list dialog on request.
// </description>
class _ListsScreenState extends ConsumerState<ListsScreen> {
  @override
  Widget build(BuildContext context) {
    final listsAsync = ref.watch(myListsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Einkaufsliste'),
        actions: [
          IconButton(
            key: const ValueKey('recipes_button'),
            icon: const Icon(Icons.menu_book),
            tooltip: 'Rezepte',
            onPressed: () => context.push('/recipes'),
          ),
          IconButton(
            key: const ValueKey('settings_button'),
            icon: const Icon(Icons.settings),
            tooltip: 'Einstellungen',
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: listsAsync.when(
        skipLoadingOnRefresh: false,
        data: (lists) => lists.isEmpty
            ? ListsEmptyState(onCreate: () => _showCreateDialog(context))
            : ListTilesList(lists: lists),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) {
          final failure = BackendFailure.from(error, operation: 'load_lists');
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Listen konnten nicht geladen werden.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(failure.userMessage, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const ValueKey('retry_lists_button'),
                    onPressed: () => ref.invalidate(myListsProvider),
                    child: const Text('Erneut versuchen'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        key: const ValueKey('create_list_fab'),
        onPressed:
            listsAsync.hasValue && !listsAsync.hasError && !listsAsync.isLoading
            ? () => _showCreateDialog(context)
            : null,
        tooltip: 'Neue Liste',
        child: const Icon(Icons.add),
      ),
    );
  }

  void _showCreateDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => const CreateListDialog(),
    );
  }
}

// <description>
// Renders the overview's rows for a given set of lists and carries the
// per-row gestures: drag to reorder, swipe to delete, tap to open.
// </description>
/// Public widget — visible for widget tests.
class ListTilesList extends ConsumerStatefulWidget {
  const ListTilesList({super.key, required this.lists});

  final List<ShoppingList> lists;

  @override
  ConsumerState<ListTilesList> createState() => _ListTilesListState();
}

// <description>
// Owns the optimistic view of the rows: applies a reorder or a swipe-delete
// locally at once, persists it through the list repository, and rolls back
// with a message when the write fails. Knows to confirm a delete first and
// to drop the optimistic copy once the server order catches up.
// </description>
class _ListTilesListState extends ConsumerState<ListTilesList> {
  List<ShoppingList>? _optimisticLists;

  @override
  void didUpdateWidget(ListTilesList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_optimisticLists != null) {
      final optIds = _optimisticLists!.map((l) => l.id).join();
      final incomingIds = widget.lists.map((l) => l.id).join();
      if (optIds == incomingIds) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _optimisticLists = null);
        });
      }
    }
  }

  Future<void> _onReorder(
    BuildContext context,
    int oldIndex,
    int newIndex,
  ) async {
    final current = _optimisticLists ?? widget.lists;
    final reordered = [...current];
    final moved = reordered.removeAt(oldIndex);
    final insertIndex = newIndex > oldIndex ? newIndex - 1 : newIndex;
    reordered.insert(insertIndex, moved);

    setState(() => _optimisticLists = reordered);

    try {
      await ref
          .read(listRepositoryProvider)
          .reorderLists(reordered.map((l) => l.id).toList());
    } catch (e, s) {
      unawaited(CrashlyticsReporter.recordError(e, s));
      if (mounted) setState(() => _optimisticLists = null);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Reihenfolge konnte nicht gespeichert werden.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lists = _optimisticLists ?? widget.lists;
    return ReorderableListView.builder(
      padding: listPaddingBelowFab(context),
      buildDefaultDragHandles: false,
      itemCount: lists.length,
      onReorder: (oldIndex, newIndex) =>
          _onReorder(context, oldIndex, newIndex),
      proxyDecorator: (child, index, animation) => Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: child,
      ),
      itemBuilder: (context, i) {
        final list = lists[i];
        return Dismissible(
          key: ValueKey(list.id),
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
                title: const Text('Liste löschen?'),
                content: Text('"${list.name}" wird unwiderruflich gelöscht.'),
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
            // Drop the row synchronously so the dismissed Dismissible is gone
            // from the tree on the next frame — before the backend round-trip.
            // Otherwise Flutter asserts "a dismissed Dismissible is still part
            // of the tree" whenever the delete is slower than the animation.
            final current = _optimisticLists ?? widget.lists;
            setState(
              () => _optimisticLists = current
                  .where((l) => l.id != list.id)
                  .toList(),
            );
            try {
              await ref.read(listRepositoryProvider).deleteList(list.id);
              ref.invalidate(myListsProvider);
            } catch (e, s) {
              unawaited(CrashlyticsReporter.recordError(e, s));
              // Roll back the optimistic removal — but only after the current
              // frame, where the row is absent, has rendered. That frame
              // unmounts the just-dismissed Dismissible; restoring the list in
              // the same frame would rebuild it while still dismissed and trip
              // "a dismissed Dismissible is still part of the tree". (A failing
              // delete can resolve before the next frame — e.g. synchronously
              // in tests — so the removal must be flushed via a post-frame
              // callback, not left to the await alone.)
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                setState(() => _optimisticLists = null);
                ref.invalidate(myListsProvider);
              });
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
            key: ValueKey('list_tile_${list.id}'),
            leading: ReorderableDragHandle(index: i),
            title: Text(list.name),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                context.go('/lists/${list.id}/items', extra: list.name),
          ),
        );
      },
    );
  }
}

// <description>
// What the overview shows a household with no lists yet: says so plainly and
// offers the single next step, creating the first list.
// </description>
class ListsEmptyState extends StatelessWidget {
  const ListsEmptyState({super.key, required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.shopping_cart_outlined,
            size: 64,
            color: Colors.grey,
          ),
          const SizedBox(height: 16),
          const Text(
            'Noch keine Listen.',
            style: TextStyle(fontSize: 18, color: Colors.grey),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onCreate,
            child: const Text('Erste Liste erstellen'),
          ),
        ],
      ),
    );
  }
}
