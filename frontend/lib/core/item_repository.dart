// <module>
// Owns the `items` rows of a list — the only place they are read, mutated or
// deleted — and keeps the cached snapshot in step with those writes, so the
// list renders offline and a deleted row never comes back from stale cache.
// </module>

import 'package:einkaufsliste/core/constants.dart';
import 'package:einkaufsliste/core/local_cache.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// <description>
// Owns the `items` rows of a list — the only place they are read, mutated or
// deleted. Keeps the local cache snapshot in step with those writes so the
// list renders offline and a deleted row never comes back from stale cache.
// </description>
class ItemRepository {
  ItemRepository(this._client, this._cache);

  final SupabaseClient _client;
  final LocalCache _cache;

  /// Emits cached items immediately, then streams live data from Supabase.
  Stream<List<ShoppingItem>> watchItems(String listId) async* {
    final cacheKey = '$kPrefCachedItemsPrefix$listId';

    // Emit cached items first so the UI shows data instantly
    final cached = _cache.read<List<ShoppingItem>>(
      cacheKey,
      (json) => (json as List)
          .map((e) => ShoppingItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
    if (cached != null) yield cached;

    // Stream live data and keep cache up-to-date
    await for (final rows in _client
        .from(kTableItems)
        .stream(primaryKey: ['id'])
        .eq('list_id', listId)) {
      final items = rows.map(ShoppingItem.fromJson).toList();
      await _cache.write(cacheKey, items.map((i) => i.toJson()).toList());
      yield items;
    }
  }

  Future<void> addItem(String listId, String name, {int quantity = 1}) async {
    final userId = _client.auth.currentUser!.id;
    await _client.from(kTableItems).insert({
      'list_id': listId,
      'name': name,
      'is_checked': false,
      'added_by': userId,
      // seconds since epoch fits in PostgreSQL INT and provides natural ordering
      'default_order': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'quantity': quantity,
    });
  }

  Future<void> setQuantity(String id, int quantity) async {
    if (quantity < 1) {
      throw ArgumentError.value(quantity, 'quantity', 'must be at least 1');
    }
    await _client
        .from(kTableItems)
        .update({'quantity': quantity})
        .eq('id', id);
  }

  Future<void> toggleCheck(String id, bool current) async {
    await _client
        .from(kTableItems)
        .update({'is_checked': !current})
        .eq('id', id);
  }

  Future<void> renameItem(String id, String newName) async {
    await _client
        .from(kTableItems)
        .update({'name': newName})
        .eq('id', id);
  }

  Future<void> deleteItem(String id, {String? listId}) async {
    final deleted =
        await _client.from(kTableItems).delete().eq('id', id).select();
    if (deleted.isEmpty) {
      throw StateError(
        'deleteItem: backend deleted 0 rows for id=$id — '
        'check RLS DELETE policy on items',
      );
    }
    if (listId != null) await _evictFromCache(listId, id);
  }

  /// Removes [itemId] from the cached snapshot for [listId] so a re-read
  /// triggered by an `itemsStreamProvider` invalidate (see item_tile
  /// confirmDismiss) cannot resurrect a just-deleted row from the stale cache
  /// before the realtime DELETE echo arrives — which otherwise makes a
  /// swipe-delete flash the row back for the realtime round-trip.
  Future<void> _evictFromCache(String listId, String itemId) async {
    final cacheKey = '$kPrefCachedItemsPrefix$listId';
    final cached = _cache.read<List<ShoppingItem>>(
      cacheKey,
      (json) => (json as List)
          .map((e) => ShoppingItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
    if (cached == null) return;
    final pruned = cached.where((i) => i.id != itemId).toList();
    await _cache.write(cacheKey, pruned.map((i) => i.toJson()).toList());
  }

  /// Re-inserts [item] preserving its original [ShoppingItem.name],
  /// [ShoppingItem.isChecked], [ShoppingItem.addedBy],
  /// [ShoppingItem.defaultOrder], and [ShoppingItem.quantity].
  /// The DB generates a new `id` and `created_at`; the caller is responsible
  /// for invalidating [itemsStreamProvider] so the restored row surfaces.
  Future<void> restoreItem(ShoppingItem item) async {
    await _client.from(kTableItems).insert({
      'list_id': item.listId,
      'name': item.name,
      'is_checked': item.isChecked,
      'added_by': item.addedBy,
      'default_order': item.defaultOrder,
      'quantity': item.quantity,
    });
  }

  Future<void> clearList(String listId) async {
    await _client.from(kTableItems).delete().eq('list_id', listId);
  }

  Future<List<ShoppingItem>> readItems(String listId) async {
    final rows = await _client.from(kTableItems).select().eq('list_id', listId);
    return rows.map(ShoppingItem.fromJson).toList();
  }

  /// Saves only if the list and the selected market still match the snapshots.
  Future<bool> saveMarketOrder({
    required String listId,
    required String marketId,
    required int marketRevision,
    required List<ShoppingItem> snapshot,
    required List<String> orderedIds,
  }) async {
    final saved = await _client.rpc<bool>(
      'save_market_item_order',
      params: {
        'p_list_id': listId,
        'p_market_id': marketId,
        'p_market_revision': marketRevision,
        'p_expected': {
          for (final item in snapshot)
            item.id: [
              item.name,
              item.quantity,
              item.isChecked,
              item.defaultOrder,
            ],
        },
        'p_order': orderedIds,
      },
    );
    return saved;
  }

  /// Updates [defaultOrder] for each item id in [orderedIds] so that the list
  /// is persisted in the given order. Assigns consecutive integers starting at 0.
  Future<void> reorderItems(List<String> orderedIds) async {
    for (var i = 0; i < orderedIds.length; i++) {
      await _client
          .from(kTableItems)
          .update({'default_order': i})
          .eq('id', orderedIds[i]);
    }
  }

  /// Imports all items from [sourceListId] into [targetListId].
  /// Increments quantity of matching items (case-insensitive), inserts new ones.
  Future<void> importListIntoList(
    String sourceListId,
    String targetListId,
  ) async {
    await _client.rpc(kRpcImportListIntoList, params: {
      'p_source_list_id': sourceListId,
      'p_target_list_id': targetListId,
    });
  }
}
