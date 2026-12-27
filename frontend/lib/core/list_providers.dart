// <module>
// The list feature's use cases: a repository over Supabase, and the two live
// streams a user sees — their shopping lists and their recipes. Each is a
// standing query that keeps arriving, not a fetch that returns once.
// </module>

import 'package:einkaufsliste/core/auth_providers.dart';
import 'package:einkaufsliste/core/list_repository.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/core/supabase_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'list_providers.g.dart';

// <description>
// The list feature's use cases: a repository over Supabase, and the two live
// streams a user sees — their shopping lists and their recipes. Each is a
// standing query that keeps arriving, not a fetch that returns once.
// </description>
@riverpod
ListRepository listRepository(Ref ref) => ListRepository(supabase);

// Supabase already retries token refreshes. Failed loads stay available for
// explicit Retry instead of layering automatic provider retries on top.
Duration? _manualRetry(int retryCount, Object error) => null;

@Riverpod(retry: _manualRetry)
Stream<List<ShoppingList>> myLists(Ref ref) async* {
  final auth = ref.watch(authRepositoryProvider);
  final repository = ref.watch(listRepositoryProvider);
  await auth.ensureSession();
  if (!ref.mounted) return;
  yield* repository.watchMyLists();
}

@riverpod
Stream<List<ShoppingList>> myRecipes(Ref ref) =>
    ref.watch(listRepositoryProvider).watchMyRecipes();
