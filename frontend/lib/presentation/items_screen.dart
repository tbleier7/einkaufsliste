// <module>
// The screen for one shopping list, and every piece of state the realtime
// stream cannot supply: the search query, optimistic checks and reordering,
// the ids hidden after a swipe. Composes the rows, the app bar and the add-
// item bar around them, and says what to show when there is nothing to show.
// </module>

import 'dart:async';

import 'package:einkaufsliste/core/item_providers.dart';
import 'package:einkaufsliste/core/item_sort.dart';
import 'package:einkaufsliste/core/logger.dart';
import 'package:einkaufsliste/core/market_catalog/market_catalog.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/presentation/add_item_bar.dart';
import 'package:einkaufsliste/presentation/item_tile.dart';
import 'package:einkaufsliste/presentation/list_picker_dialog.dart';
import 'package:einkaufsliste/presentation/market_sort_dialog.dart';
import 'package:einkaufsliste/presentation/reorderable_drag_handle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// <description>
// The screen for one shopping list: knows the list's id and display name and
// composes the item slivers, the search/menu app bar and the add-item bar.
// </description>
class ItemsScreen extends ConsumerStatefulWidget {
  const ItemsScreen({super.key, required this.listId, this.listName});

  final String listId;
  final String? listName;

  @override
  ConsumerState<ItemsScreen> createState() => _ItemsScreenState();
}

// <description>
// Owns every piece of transient list state the realtime stream cannot supply:
// search query, per-item optimistic check overrides with their hold and pulse
// timers, the optimistic reorder order, and the ids hidden after a swipe.
// Serialises toggle writes, reconciles each override once the stream catches
// up, and drives clear-list, import and error snackbars.
// </description>
class _ItemsScreenState extends ConsumerState<ItemsScreen> {
  List<ShoppingItem>? _optimisticUnchecked;
  final Map<String, bool> _optimisticChecked = {};
  final Map<String, bool> _checkboxOverride = {};
  final Map<String, Future<void>> _inFlight = {};
  final Map<String, Timer> _holdTimers = {};
  final Map<String, Timer> _pulseCleanupTimers = {};
  final Map<String, DateTime> _pulseStartedAt = {};

  /// Ids hidden from view the instant a swipe-delete's own row-removal
  /// animation finishes (see [ItemTile.onDismissed], #37). Dismissible
  /// requires the underlying data to stop including a dismissed item by the
  /// time its animation completes; without this, the realtime DELETE echo
  /// (a network round-trip) can still be in flight when that animation
  /// finishes, so the item would still be present here and Flutter would
  /// assert. Cleared once the raw stream confirms the row is actually gone
  /// (see [_reconcileOptimisticState]) so a failed delete on the backend
  /// cannot hide a row forever.
  final Set<String> _optimisticallyDeletedIds = {};

  bool _isSearching = false;
  bool _isSortingByMarket = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    for (final t in _holdTimers.values) {
      t.cancel();
    }
    for (final t in _pulseCleanupTimers.values) {
      t.cancel();
    }
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _clearList() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Liste leeren?'),
        content: const Text('Alle Artikel werden dauerhaft gelöscht.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leeren'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final repo = await ref.read(itemRepositoryProvider.future);
      await repo.clearList(widget.listId);
      ref.invalidate(itemsStreamProvider(widget.listId));
    } catch (e, s) {
      log.e('clearList failed', error: e, stackTrace: s);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler: $e')),
        );
      }
    }
  }

  Future<void> _importList() async {
    final sourceList = await showDialog<ShoppingList>(
      context: context,
      builder: (_) => ListPickerDialog(currentListId: widget.listId),
    );
    if (sourceList == null) return;

    try {
      final repo = await ref.read(itemRepositoryProvider.future);
      await repo.importListIntoList(sourceList.id, widget.listId);
      ref.invalidate(itemsStreamProvider(widget.listId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Liste importiert'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e, s) {
      log.e('importList failed', error: e, stackTrace: s);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler: $e')),
        );
      }
    }
  }

  Future<void> _onToggle(ShoppingItem item) async {
    final current = _checkboxOverride[item.id]
        ?? _optimisticChecked[item.id]
        ?? item.isChecked;
    final newChecked = !current;
    setState(() => _checkboxOverride[item.id] = newChecked);

    // Pulse starts at the origin row (Stage 1), before the sliver move.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _pulseStartedAt[item.id] = DateTime.now());
      _pulseCleanupTimers[item.id]?.cancel();
      _pulseCleanupTimers[item.id] = Timer(const Duration(milliseconds: 450), () {
        if (!mounted) return;
        setState(() => _pulseStartedAt.remove(item.id));
        _pulseCleanupTimers.remove(item.id);
      });
    });

    _holdTimers[item.id]?.cancel();
    _holdTimers[item.id] = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      setState(() {
        _optimisticChecked[item.id] = newChecked;
        _checkboxOverride.remove(item.id);
      });
      _holdTimers.remove(item.id);
    });

    final prior = (_inFlight[item.id] ?? Future<void>.value())
        .catchError((_) {}); // upstream failures are not this tap's problem
    final next = prior.then((_) async {
      final repo = await ref.read(itemRepositoryProvider.future);
      await repo
          .toggleCheck(item.id, current)
          .timeout(const Duration(seconds: 2));
    });
    _inFlight[item.id] = next;

    try {
      await next;
      if (mounted) ref.invalidate(itemsStreamProvider(widget.listId));
    } catch (e, s) {
      log.e('toggleCheck failed', error: e, stackTrace: s);
      if (mounted) {
        _holdTimers[item.id]?.cancel();
        _holdTimers.remove(item.id);
        setState(() {
          _optimisticChecked.remove(item.id);
          _checkboxOverride.remove(item.id);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler: $e')),
        );
      }
    } finally {
      if (identical(_inFlight[item.id], next)) _inFlight.remove(item.id);
    }
  }

  Future<void> _sortByMarket() async {
    if (_isSortingByMarket) return;
    final market = await showDialog<Market>(
      context: context,
      builder: (_) => const MarketSortDialog(),
    );
    if (market == null || !mounted) return;

    setState(() => _isSortingByMarket = true);
    final previousDrag = _optimisticUnchecked;
    try {
      final listId = widget.listId;
      final sorter = ref.read(marketSorterProvider);
      final repository = await ref.read(itemRepositoryProvider.future);
      final snapshot = await repository.readItems(listId);
      final result = await sorter.sort(listId, market, snapshot);
      if (!mounted) return;

      final openCount = snapshot.where((item) => !item.isChecked).length;
      if (result.failure == null && result.unassignedIds.length < openCount) {
        final saved = await repository.saveMarketOrder(
          listId: listId,
          marketId: market.id,
          marketRevision: market.revision,
          snapshot: snapshot,
          orderedIds: result.orderedIds,
        );
        if (!saved) throw const MarketChanged();
        if (mounted) {
          // A delayed realtime echo must not keep an older drag on screen.
          if (identical(_optimisticUnchecked, previousDrag)) {
            setState(() => _optimisticUnchecked = null);
          }
          ref.invalidate(itemsStreamProvider(listId));
        }
      }

      if (!mounted ||
          (result.failure == null && result.unassignedIds.isEmpty)) {
        return;
      }
      setState(() => _isSortingByMarket = false);
      final namesById = {for (final item in snapshot) item.id: item.name};
      final allUnassigned = result.unassignedIds.length == openCount;
      final (title, message) = switch (result.failure) {
        final reason? => (
          'Marktsortierung fehlgeschlagen',
          '$reason\nDie bisherige Reihenfolge bleibt erhalten.',
        ),
        null when market.categories.isEmpty => (
          'Keine Kategorien',
          'Für ${market.name} sind noch keine Kategorien hinterlegt.',
        ),
        null when allUnassigned => (
          'Keine Artikel zugeordnet',
          'Für keinen offenen Artikel wurde eine passende Kategorie in '
              '${market.name} gefunden. Die bisherige Reihenfolge bleibt erhalten.',
        ),
        null => (
          'Nicht zugeordnet',
          [
            'Bitte manuell einsortieren:',
            for (final id in result.unassignedIds) '• ${namesById[id]}',
          ].join('\n'),
        ),
      };
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(message)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } on MarketChanged {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Liste oder Markt wurden geändert. Bitte erneut sortieren.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Die Marktsortierung konnte nicht gespeichert werden.',
            ),
          ),
        );
      }
    } finally {
      if (mounted && _isSortingByMarket) {
        setState(() => _isSortingByMarket = false);
      }
    }
  }

  Future<void> _onReorder(int oldIndex, int newIndex) async {
    final sortedAsync = ref.read(sortedItemsProvider(widget.listId));
    List<ShoppingItem>? items;
    sortedAsync.whenData((data) => items = data);
    if (items == null) return;

    // Use optimistic state as the base when available — the drag indices
    // correspond to the visual (optimistic) order, not the stream order.
    final streamUnchecked = items!.where((i) => !i.isChecked).toList();
    final unchecked = _optimisticUnchecked ?? streamUnchecked;
    if (oldIndex >= unchecked.length || newIndex > unchecked.length) return;

    final reordered = [...unchecked];
    final moved = reordered.removeAt(oldIndex);
    final insertIndex = newIndex > oldIndex ? newIndex - 1 : newIndex;
    reordered.insert(insertIndex, moved);

    // Show new order immediately so the list doesn't snap back while the
    // DB write is in flight. The live stream will settle to the same order.
    setState(() => _optimisticUnchecked = reordered);

    try {
      final repo = await ref.read(itemRepositoryProvider.future);
      await repo.reorderItems(reordered.map((i) => i.id).toList());
    } catch (e, s) {
      if (mounted) setState(() => _optimisticUnchecked = null);
      log.e('reorderItems failed', error: e, stackTrace: s);
    }
  }

  void _reconcileOptimisticState({
    required List<ShoppingItem> rawItems,
    required List<ShoppingItem> viewUnchecked,
  }) {
    // Clear reorder optimistic state once the stream's unchecked order matches
    // the optimistic one. Compare against the override-applied view so a toggle
    // mid-drag-settlement does not coincidentally satisfy the equality.
    if (_optimisticUnchecked != null) {
      final optIds = _optimisticUnchecked!.map((i) => i.id).join();
      final viewIds = viewUnchecked.map((i) => i.id).join();
      if (optIds == viewIds) {
        final snapshot = _optimisticUnchecked;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && identical(_optimisticUnchecked, snapshot)) {
            setState(() => _optimisticUnchecked = null);
          }
        });
      }
    }

    // Clear per-id optimistic toggle state once the raw stream catches up.
    if (_optimisticChecked.isNotEmpty) {
      final mapSnapshot = _optimisticChecked;
      final rawById = {for (final i in rawItems) i.id: i};
      for (final id in _optimisticChecked.keys.toList()) {
        final raw = rawById[id];
        if (raw == null) continue;
        if (raw.isChecked == _optimisticChecked[id]) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                identical(_optimisticChecked, mapSnapshot) &&
                _optimisticChecked[id] == raw.isChecked) {
              setState(() => _optimisticChecked.remove(id));
            }
          });
        }
      }
    }

    // Clear optimistic-delete state once the raw stream confirms the row is
    // actually gone (realtime DELETE echo caught up). If a delete somehow
    // failed to ever remove the backend row, this lets it resurface instead
    // of staying hidden forever.
    if (_optimisticallyDeletedIds.isNotEmpty) {
      final rawIds = rawItems.map((i) => i.id).toSet();
      final stillGone = _optimisticallyDeletedIds
          .where((id) => !rawIds.contains(id))
          .toList();
      if (stillGone.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _optimisticallyDeletedIds.removeAll(stillGone));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sortedAsync = ref.watch(sortedItemsProvider(widget.listId));

    final bool isListEmpty = sortedAsync.when(
      data: (items) => items.isEmpty,
      loading: () => true,
      error: (e, _) => true,
    );

    return Scaffold(
      appBar: AppBar(
        bottom: _isSortingByMarket
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(
                  semanticsLabel: 'Marktsortierung läuft',
                ),
              )
            : null,
        title: _isSearching
            ? TextField(
                key: const ValueKey('item_search_field'),
                controller: _searchController,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Suchen…',
                  border: InputBorder.none,
                ),
                onChanged: (_) => setState(() {}),
              )
            : Text(widget.listName ?? 'Einkaufsliste'),
        actions: _isSearching
            ? [
                IconButton(
                  key: const ValueKey('item_search_close'),
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() {
                    _isSearching = false;
                    _searchController.clear();
                  }),
                ),
              ]
            : [
                IconButton(
                  key: const ValueKey('item_search_button'),
                  icon: const Icon(Icons.search),
                  onPressed: () => setState(() => _isSearching = true),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'import_list') _importList();
                    if (value == 'clear_list') _clearList();
                    if (value == 'market_sort') _sortByMarket();
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'market_sort',
                      enabled: !_isSortingByMarket,
                      child: const ListTile(
                        leading: Icon(Icons.sort),
                        title: Text('Nach Markt sortieren'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'import_list',
                      child: ListTile(
                        leading: Icon(Icons.download_outlined),
                        title: Text('Liste importieren'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'clear_list',
                      enabled: !isListEmpty,
                      child: const ListTile(
                        leading: Icon(Icons.delete_sweep_outlined),
                        title: Text('Liste leeren'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ],
      ),
      body: Column(
        children: [
          Expanded(
            child: sortedAsync.when(
              data: (items) {
                if (items.isEmpty) return const _EmptyState();

                // Hide rows whose swipe-delete animation has already finished
                // locally, even if the realtime DELETE echo hasn't caught up
                // in the raw stream yet (see #37 / ItemTile.onDismissed).
                // Reconciliation below still compares against the raw
                // `items`, not this filtered view.
                final visibleItems = _optimisticallyDeletedIds.isEmpty
                    ? items
                    : items
                        .where((i) => !_optimisticallyDeletedIds.contains(i.id))
                        .toList();

                // Materialize the optimistic-override view before sorting and
                // splitting, so the checkbox state, the strikethrough, and the
                // sliver split all derive from the override.
                final view = sortItemsDefault([
                  for (final i in visibleItems)
                    _optimisticChecked.containsKey(i.id)
                        ? i.copyWith(isChecked: _optimisticChecked[i.id]!)
                        : i,
                ]);

                final viewUnchecked =
                    view.where((i) => !i.isChecked).toList();
                final fullChecked = view.where((i) => i.isChecked).toList();

                _reconcileOptimisticState(
                  rawItems: items,
                  viewUnchecked: viewUnchecked,
                );

                final fullUnchecked = _optimisticUnchecked ?? viewUnchecked;

                // Apply the transient search filter as the last step, after the
                // optimistic reconciliation has run against the full sets so
                // index math never sees a filtered subset. Empty query → no-op.
                final query = _searchController.text.trim().toLowerCase();
                final unchecked = query.isEmpty
                    ? fullUnchecked
                    : fullUnchecked
                        .where((i) => i.name.toLowerCase().contains(query))
                        .toList();
                final checked = query.isEmpty
                    ? fullChecked
                    : fullChecked
                        .where((i) => i.name.toLowerCase().contains(query))
                        .toList();

                // List has items but the active query matches none → show the
                // distinct "Keine Treffer" state while the search field stays
                // open (AppBar untouched). Distinct from items.isEmpty above.
                if (query.isNotEmpty && unchecked.isEmpty && checked.isEmpty) {
                  return const _NoMatchesState();
                }

                return CustomScrollView(
                  slivers: [
                    // Unchecked items. While a query is active they render in a
                    // plain, non-reorderable SliverList (no drag handle, no
                    // onReorder) so the reorder index math is unreachable on a
                    // filtered subset; without a query the reorderable sliver
                    // is used unchanged.
                    if (query.isEmpty)
                      SliverReorderableList(
                        itemCount: unchecked.length,
                        onReorder: _onReorder,
                        proxyDecorator: (child, index, animation) => Material(
                          elevation: 4,
                          color: Theme.of(context).colorScheme.surface,
                          child: ItemTile(
                            item: unchecked[index],
                            dragHandle: const ReorderableDragHandle(),
                            showDismissible: false,
                            onToggle: () => _onToggle(unchecked[index]),
                            pulseStartedAt: _pulseStartedAt[unchecked[index].id],
                            checkboxOverride:
                                _checkboxOverride[unchecked[index].id],
                          ),
                        ),
                        itemBuilder: (context, index) {
                          final item = unchecked[index];
                          return ItemTile(
                            key: ValueKey(item.id),
                            item: item,
                            dragHandle: ReorderableDragHandle(index: index),
                            onToggle: () => _onToggle(item),
                            pulseStartedAt: _pulseStartedAt[item.id],
                            checkboxOverride: _checkboxOverride[item.id],
                            onDismissed: () => setState(
                              () => _optimisticallyDeletedIds.add(item.id),
                            ),
                          );
                        },
                      )
                    else
                      SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final item = unchecked[index];
                            // showDismissible:false — these are unchecked rows;
                            // suppressing the transient swipe affordance during
                            // the optimistic check-hold keeps the Dismissible
                            // confined to the checked sliver, matching the
                            // reorderable path's proxyDecorator.
                            return ItemTile(
                              key: ValueKey(item.id),
                              item: item,
                              showDismissible: false,
                              onToggle: () => _onToggle(item),
                              pulseStartedAt: _pulseStartedAt[item.id],
                              checkboxOverride: _checkboxOverride[item.id],
                            );
                          },
                          childCount: unchecked.length,
                        ),
                      ),
                    // Checked items — fixed at bottom, not reorderable
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => ItemTile(
                          item: checked[index],
                          onToggle: () => _onToggle(checked[index]),
                          pulseStartedAt: _pulseStartedAt[checked[index].id],
                          checkboxOverride: _checkboxOverride[checked[index].id],
                          onDismissed: () => setState(
                            () => _optimisticallyDeletedIds
                                .add(checked[index].id),
                          ),
                        ),
                        childCount: checked.length,
                      ),
                    ),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Fehler: $e')),
            ),
          ),
          AddItemBar(listId: widget.listId),
        ],
      ),
    );
  }
}

// <description>
// The placeholder shown when the list genuinely holds no items, pointing the
// user at the add-item bar below.
// </description>
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.add_shopping_cart, size: 64, color: Colors.grey),
          SizedBox(height: 16),
          Text(
            'Noch keine Artikel.',
            style: TextStyle(fontSize: 18, color: Colors.grey),
          ),
          SizedBox(height: 8),
          Text(
            'Tippe unten auf + zum Hinzufügen.',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

// <description>
// The placeholder shown when the list has items but the active search query
// matches none of them — deliberately distinct from the truly-empty state.
// </description>
class _NoMatchesState extends StatelessWidget {
  const _NoMatchesState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off, size: 64, color: Colors.grey),
          SizedBox(height: 16),
          Text(
            'Keine Treffer',
            style: TextStyle(fontSize: 18, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
