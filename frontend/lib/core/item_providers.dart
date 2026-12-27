// <module>
// The item feature's use cases: a repository over cache and Supabase, the live
// stream of one list's items, and the sorted view the screens actually render.
// Orchestration only — the ordering itself belongs to the domain.
// </module>

import 'package:einkaufsliste/core/core_providers.dart';
import 'package:einkaufsliste/core/item_repository.dart';
import 'package:einkaufsliste/core/item_sort.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:einkaufsliste/core/supabase_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'item_providers.g.dart';

// <description>
// The item feature's use cases: a repository over cache and Supabase, the live
// realtime stream of one list's items, and the sorted view screens actually
// render. Orchestration only — the ordering itself belongs to the domain.
// </description>
@riverpod
Future<ItemRepository> itemRepository(Ref ref) async {
  final cache = await ref.watch(localCacheProvider.future);
  return ItemRepository(supabase, cache);
}

@riverpod
Stream<List<ShoppingItem>> itemsStream(Ref ref, String listId) async* {
  final repo = await ref.watch(itemRepositoryProvider.future);
  yield* repo.watchItems(listId);
}

/// Derives sorted items from the live stream, unchecked items before checked.
@riverpod
AsyncValue<List<ShoppingItem>> sortedItems(Ref ref, String listId) {
  final itemsAsync = ref.watch(itemsStreamProvider(listId));
  return itemsAsync.whenData(sortItemsDefault);
}
