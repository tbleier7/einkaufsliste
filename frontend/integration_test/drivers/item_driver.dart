import 'package:einkaufsliste/core/item_repository.dart';
import 'package:einkaufsliste/core/local_cache.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:einkaufsliste/core/supabase_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Protocol Driver for the items feature.
///
/// Owns every repository-direct call that DSL helpers in
/// `integration_test/dsl/items_dsl.dart` use for seeding, teardown, and
/// out-of-band inspection. UI gestures live in the DSL itself (items_dsl)
/// rather than here because the items surface uses scoped text/icon
/// finders far more than dedicated keys.
///
/// Tests must never call into this class directly — they go through the
/// DSL, which expresses intent in the language of the problem domain.
///
/// `_repo` is constructed per-call rather than read from a Riverpod
/// container because `itemRepositoryProvider` is `autoDispose` and would
/// be torn down between uses outside a `ProviderScope`.
class ItemDriver {
  ItemDriver._();

  static final ItemDriver instance = ItemDriver._();

  Future<ItemRepository> get _repo async {
    final prefs = await SharedPreferences.getInstance();
    return ItemRepository(supabase, LocalCache(prefs));
  }

  // ---------- Repository-direct seed / teardown / inspection ----------

  Future<void> addItemViaRepo(String listId, String name,
      {int quantity = 1, bool checked = false}) async {
    final repo = await _repo;
    await repo.addItem(listId, name, quantity: quantity);
    if (checked) {
      final item = (await repo.readItems(listId)).singleWhere((i) => i.name == name);
      await repo.toggleCheck(item.id, false);
    }
  }

  /// Idempotent — swallows errors so a tearDown can call this even when the
  /// UI under test has already deleted the row.
  Future<void> deleteItemViaRepo(String id) {
    throw UnimplementedError('deleteItemViaRepo — filled in a later phase');
  }

  Future<List<ShoppingItem>> readItemsForList(String listId) async {
    final repo = await _repo;
    return repo.readItems(listId);
  }

  Future<void> clearListViaRepo(String listId) {
    throw UnimplementedError('clearListViaRepo — filled in a later phase');
  }

  Future<void> reorderItemsViaRepo(List<String> orderedIds) async {
    final repo = await _repo;
    await repo.reorderItems(orderedIds);
  }

  Future<void> renameItemViaRepo(String id, String name) async {
    final repo = await _repo;
    await repo.renameItem(id, name);
  }

  Future<void> importListIntoListViaRepo(
      String sourceListId, String targetListId) {
    throw UnimplementedError(
        'importListIntoListViaRepo — filled in a later phase');
  }
}
