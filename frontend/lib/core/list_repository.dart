// <module>
// The only door between the app and the `shopping_lists` tables: creates lists
// and recipes, hands out ordered views of them (streamed or one-shot),
// persists a manual ordering, and deletes — falling back to the owner RPC when
// RLS refuses.
// </module>

import 'dart:async';

import 'package:einkaufsliste/core/backend_failure.dart';
import 'package:einkaufsliste/core/constants.dart';
import 'package:einkaufsliste/core/logger.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// <description>
// The only door between the app and the `shopping_lists` tables: creates
// lists and recipes, hands out ordered views of them (streamed or one-shot),
// persists a manual ordering, and deletes — falling back to the owner RPC
// when RLS refuses.
// </description>
class ListRepository {
  ListRepository(
    this._client, {
    Duration initialLoadTimeout = const Duration(seconds: 15),
  }) : _initialLoadTimeout = initialLoadTimeout;

  final SupabaseClient _client;
  final Duration _initialLoadTimeout;

  Future<ShoppingList> createList(String name, {bool isRecipe = false}) async {
    log.i(
      'createList: name="$name" isRecipe=$isRecipe ${describeSession(_client.auth)}',
    );
    try {
      final listRow = await _client
          .from(kTableShoppingLists)
          .insert({
            'name': name,
            'owner_id': _client.auth.currentUser!.id,
            // Epoch seconds — monotonically increasing, so a new list always
            // sorts after existing ones. Matches the back-fill in
            // 20260429_add_sort_position_to_shopping_lists.sql; without this
            // the DB default (0) would place new lists at the top.
            'sort_position': DateTime.now().millisecondsSinceEpoch ~/ 1000,
            'is_recipe': isRecipe,
          })
          .select()
          .single();

      await _client.from(kTableListMembers).insert({
        'list_id': listRow['id'],
        'user_id': _client.auth.currentUser!.id,
      });

      log.i('createList: success id=${listRow['id']}');
      return ShoppingList.fromJson(listRow);
    } catch (e, s) {
      log.e(
        'createList failed ${describeSession(_client.auth)}',
        error: e,
        stackTrace: s,
      );
      rethrow;
    }
  }

  Stream<List<ShoppingList>> watchMyLists() async* {
    log.i('watchMyLists ${describeSession(_client.auth)}');
    try {
      yield* _guardInitialLoad(
        _client
            .from(kTableShoppingLists)
            .stream(primaryKey: ['id'])
            .eq('is_recipe', false)
            .order('sort_position', ascending: true)
            .map(
              (rows) => rows
                  .map((r) => ShoppingList.fromJson(r))
                  .where((list) => !list.isRecipe)
                  .toList(),
            ),
        'load_lists',
      );
    } catch (e, s) {
      final failure = BackendFailure.from(e, operation: 'load_lists');
      failure.report(s);
      Error.throwWithStackTrace(failure, s);
    }
  }

  Stream<List<ShoppingList>> watchMyRecipes() async* {
    log.i('watchMyRecipes ${describeSession(_client.auth)}');
    try {
      yield* _guardInitialLoad(
        _client
            .from(kTableShoppingLists)
            .stream(primaryKey: ['id'])
            .eq('is_recipe', true)
            .order('sort_position', ascending: true)
            .map(
              (rows) => rows
                  .map((r) => ShoppingList.fromJson(r))
                  .where((list) => list.isRecipe)
                  .toList(),
            ),
        'load_recipes',
      );
    } catch (e, s) {
      final failure = BackendFailure.from(e, operation: 'load_recipes');
      failure.report(s);
      Error.throwWithStackTrace(failure, s);
    }
  }

  // yield* forwards stream error events; they do not throw into its surrounding
  // try/catch. Translate/report events explicitly and time out only the first
  // snapshot, never a healthy realtime connection that simply has no changes.
  Stream<List<ShoppingList>> _guardInitialLoad(
    Stream<List<ShoppingList>> source,
    String operation,
  ) {
    return Stream.multi((controller) {
      late final StreamSubscription<List<ShoppingList>> subscription;
      final timer = Timer(_initialLoadTimeout, () {
        final failure = BackendFailure(operation: operation);
        final stack = StackTrace.current;
        failure.report(stack);
        controller.addError(failure, stack);
        controller.close();
        unawaited(subscription.cancel());
      });
      subscription = source.listen(
        (lists) {
          timer.cancel();
          controller.add(lists);
        },
        onError: (Object error, StackTrace stack) {
          timer.cancel();
          final failure = BackendFailure.from(error, operation: operation);
          failure.report(stack);
          controller.addError(failure, stack);
        },
        onDone: () {
          timer.cancel();
          controller.close();
        },
      );
      controller.onCancel = () {
        timer.cancel();
        return subscription.cancel();
      };
    });
  }

  /// One-shot REST read of all non-recipe lists for the current user.
  ///
  /// Mirrors [watchMyLists] (same filter/order/post-filter) but uses a single
  /// `.select()` call instead of `.stream()`, so it opens no realtime websocket.
  /// Used by the test driver's seed read-back to avoid per-poll channel churn.
  Future<List<ShoppingList>> readMyListsRest() async {
    final rows = await _client
        .from(kTableShoppingLists)
        .select()
        .eq('is_recipe', false)
        .order('sort_position', ascending: true);
    return rows
        .map((r) => ShoppingList.fromJson(r))
        .where((l) => !l.isRecipe)
        .toList();
  }

  /// One-shot REST read of all recipe lists for the current user.
  ///
  /// Mirrors [watchMyRecipes] but via `.select()` — no realtime websocket.
  /// Used by the test driver's seed read-back to avoid per-poll channel churn.
  Future<List<ShoppingList>> readMyRecipesRest() async {
    final rows = await _client
        .from(kTableShoppingLists)
        .select()
        .eq('is_recipe', true)
        .order('sort_position', ascending: true);
    return rows
        .map((r) => ShoppingList.fromJson(r))
        .where((l) => l.isRecipe)
        .toList();
  }

  /// Persists the given list ordering by calling the [kRpcSaveListSortOrder] RPC.
  Future<void> reorderLists(List<String> orderedIds) async {
    await _client.rpc(
      kRpcSaveListSortOrder,
      params: {'p_list_ids': orderedIds},
    );
  }

  Future<void> deleteList(String id) async {
    log.i('deleteList: id=$id ${describeSession(_client.auth)}');
    try {
      final deleted = await _client
          .from(kTableShoppingLists)
          .delete()
          .eq('id', id)
          .select();
      if (deleted.isNotEmpty) {
        log.i('deleteList: success id=$id');
        return;
      }
      // Standard delete returned 0 rows — RLS blocked it (e.g. orphaned list
      // with no membership row). Try the owner-fallback RPC which allows the
      // list owner to delete their own list regardless of membership.
      log.i('deleteList: 0 rows — trying owner RPC id=$id');
      try {
        await _client.rpc(kRpcDeleteListAsOwner, params: {'p_list_id': id});
        log.i('deleteList: owner RPC success id=$id');
      } catch (rpcError, rpcStack) {
        log.e(
          'deleteList: owner RPC failed id=$id',
          error: rpcError,
          stackTrace: rpcStack,
        );
        throw StateError(
          'deleteList: backend deleted 0 rows for id=$id and owner RPC also '
          'failed — check RLS policies on shopping_lists',
        );
      }
    } catch (e, s) {
      log.e(
        'deleteList failed ${describeSession(_client.auth)}',
        error: e,
        stackTrace: s,
      );
      rethrow;
    }
  }
}
