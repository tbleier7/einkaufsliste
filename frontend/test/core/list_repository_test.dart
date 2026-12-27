import 'dart:async';

import 'package:einkaufsliste/core/constants.dart';
import 'package:einkaufsliste/core/backend_failure.dart';
import 'package:einkaufsliste/core/crashlytics_reporter.dart';
import 'package:einkaufsliste/core/list_repository.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockSupabaseClient extends Mock implements SupabaseClient {}

class MockGoTrueClient extends Mock implements GoTrueClient {}

class MockSupabaseQueryBuilder extends Mock implements SupabaseQueryBuilder {}

/// Wraps a plain Dart stream to look like a [SupabaseStreamFilterBuilder].
/// Only implements the chain methods that [ListRepository.watchMyLists] uses:
/// eq(), order(), and map(). All other Stream methods throw via [Fake].
class _FakeStreamFilterBuilder extends Fake
    implements SupabaseStreamFilterBuilder {
  _FakeStreamFilterBuilder(this._inner);
  final Stream<List<Map<String, dynamic>>> _inner;

  @override
  SupabaseStreamBuilder eq(String column, Object value) => this;

  @override
  SupabaseStreamBuilder order(String column, {bool ascending = false}) => this;

  @override
  Stream<S> map<S>(S Function(List<Map<String, dynamic>> event) convert) =>
      _inner.map(convert);
}

class MockSession extends Mock implements Session {}

class MockUser extends Mock implements User {}

/// Fake for the `insert(...).select().single()` chain used by
/// [ListRepository.createList]. Resolves the final `single()` await with [_row].
// ignore: must_be_immutable
class _FakeInsertSelectSingle extends Fake
    implements PostgrestFilterBuilder<PostgrestList> {
  _FakeInsertSelectSingle(this._row);
  final Map<String, dynamic> _row;

  @override
  PostgrestTransformBuilder<PostgrestList> select([String columns = '*']) =>
      this;

  @override
  PostgrestTransformBuilder<PostgrestMap> single() =>
      _FakeSingleRow(_row);
}

class _FakeSingleRow extends Fake
    implements PostgrestTransformBuilder<PostgrestMap> {
  _FakeSingleRow(this._row);
  final Map<String, dynamic> _row;

  @override
  Future<U> then<U>(
    FutureOr<U> Function(PostgrestMap) onValue, {
    Function? onError,
  }) =>
      Future<PostgrestMap>.value(_row).then(onValue, onError: onError);
}

/// Awaitable fake for a fire-and-forget `.insert(...)` (no chained select).
class _FakeVoidInsert extends Fake
    implements PostgrestFilterBuilder<PostgrestList> {
  @override
  Future<U> then<U>(
    FutureOr<U> Function(PostgrestList) onValue, {
    Function? onError,
  }) =>
      Future<PostgrestList>.value(const []).then(onValue, onError: onError);
}

/// Awaitable fake for RPC calls that return void (resolves with null).
class _FakeRpcBuilder extends Fake
    implements PostgrestFilterBuilder<dynamic> {
  @override
  Future<U> then<U>(
    FutureOr<U> Function(dynamic) onValue, {
    Function? onError,
  }) =>
      Future<dynamic>.value(null).then(onValue, onError: onError);
}

/// Awaitable fake for RPC calls that throw on await.
class _ThrowingRpcBuilder extends Fake
    implements PostgrestFilterBuilder<dynamic> {
  _ThrowingRpcBuilder(this._error);
  final Object _error;

  @override
  Future<U> then<U>(
    FutureOr<U> Function(dynamic) onValue, {
    Function? onError,
  }) =>
      Future<dynamic>.error(_error).then(onValue, onError: onError);
}

/// A [PostgrestFilterBuilder] that chains .eq().select() and resolves with [_rows].
// ignore: must_be_immutable
class _FakeDeleteBuilder extends Fake
    implements PostgrestFilterBuilder<PostgrestList> {
  _FakeDeleteBuilder(this._rows);

  final List<Map<String, dynamic>> _rows;
  String? capturedColumn;
  Object? capturedValue;

  @override
  PostgrestFilterBuilder<PostgrestList> eq(String column, Object value) {
    capturedColumn = column;
    capturedValue = value;
    return this;
  }

  @override
  PostgrestFilterBuilder<PostgrestList> select([
    String columns = '*',
    // ignore: avoid_positional_boolean_parameters
    bool referencedTable = false,
  ]) {
    return this;
  }

  @override
  Future<U> then<U>(
    FutureOr<U> Function(PostgrestList) onValue, {
    Function? onError,
  }) =>
      Future<PostgrestList>.value(_rows).then(onValue, onError: onError);
}

void main() {
  late MockSupabaseClient client;
  late MockGoTrueClient authClient;
  late MockSupabaseQueryBuilder queryBuilder;

  setUp(() {
    client = MockSupabaseClient();
    authClient = MockGoTrueClient();
    queryBuilder = MockSupabaseQueryBuilder();

    when(() => client.auth).thenReturn(authClient);
    when(() => authClient.currentSession).thenReturn(null);
    when(() => authClient.currentUser).thenReturn(null);
    when(() => client.from('shopping_lists')).thenAnswer((_) => queryBuilder);
  });

  group('ListRepository.deleteList (owner fallback)', () {
    test(
        'falls back to owner RPC when standard delete returns 0 rows '
        'and RPC succeeds', () async {
      // Standard delete returns 0 rows (RLS blocked — no membership row)
      final fakeBuilder = _FakeDeleteBuilder([]);
      when(() => queryBuilder.delete()).thenAnswer((_) => fakeBuilder);

      // Owner RPC succeeds
      when(
        () => client.rpc(
          kRpcDeleteListAsOwner,
          params: any(named: 'params'),
        ),
      ).thenAnswer((_) => _FakeRpcBuilder());

      final repo = ListRepository(client);
      await expectLater(repo.deleteList('list-1'), completes);
    });

    test(
        'throws StateError when standard delete returns 0 rows '
        'and owner RPC also fails (not the owner)', () async {
      final fakeBuilder = _FakeDeleteBuilder([]);
      when(() => queryBuilder.delete()).thenAnswer((_) => fakeBuilder);

      when(
        () => client.rpc(
          kRpcDeleteListAsOwner,
          params: any(named: 'params'),
        ),
      ).thenAnswer(
        (_) => _ThrowingRpcBuilder(
          PostgrestException(message: 'not owner'),
        ),
      );

      final repo = ListRepository(client);
      await expectLater(
        repo.deleteList('list-1'),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('ListRepository.reorderLists', () {
    test('calls save_list_sort_order RPC with the ordered list ids', () async {
      when(
        () => client.rpc(kRpcSaveListSortOrder, params: any(named: 'params')),
      ).thenAnswer((_) => _FakeRpcBuilder());

      final repo = ListRepository(client);
      await repo.reorderLists(['list-b', 'list-a', 'list-c']);

      verify(
        () => client.rpc(
          kRpcSaveListSortOrder,
          params: {
            'p_list_ids': ['list-b', 'list-a', 'list-c'],
          },
        ),
      ).called(1);
    });
  });

  group('ListRepository.deleteList', () {
    test('completes normally when backend confirms 1 row deleted', () async {
      final deletedRow = {
        'id': 'list-1',
        'name': 'Test',
        'owner_id': 'user-1',
        'invite_code': 'ABC123',
        'created_at': '2024-01-01T00:00:00.000Z',
      };
      final fakeBuilder = _FakeDeleteBuilder([deletedRow]);
      when(() => queryBuilder.delete()).thenAnswer((_) => fakeBuilder);

      final repo = ListRepository(client);
      await expectLater(repo.deleteList('list-1'), completes);

      expect(fakeBuilder.capturedColumn, 'id');
      expect(fakeBuilder.capturedValue, 'list-1');
    });

    test('throws StateError when backend deletes 0 rows (blocked by RLS)',
        () async {
      final fakeBuilder = _FakeDeleteBuilder([]);
      when(() => queryBuilder.delete()).thenAnswer((_) => fakeBuilder);

      final repo = ListRepository(client);
      await expectLater(
        repo.deleteList('list-1'),
        throwsA(isA<StateError>()),
      );
    });

    test('propagates PostgrestException from the backend', () async {
      when(() => queryBuilder.delete()).thenAnswer(
        (_) => throw PostgrestException(message: 'rls violation'),
      );

      final repo = ListRepository(client);
      await expectLater(
        repo.deleteList('list-1'),
        throwsA(isA<PostgrestException>()),
      );
    });
  });

  group('ShoppingList.fromJson — #25 AC1: is_recipe column', () {
    final baseRow = <String, dynamic>{
      'id': 'list-1',
      'name': 'Test',
      'owner_id': 'user-1',
      'created_at': '2024-01-01T00:00:00.000Z',
      'sort_position': 0,
    };

    test('defaults isRecipe to false when is_recipe key is absent', () {
      final list = ShoppingList.fromJson(baseRow);
      expect(list.isRecipe, isFalse,
          reason: 'pre-existing rows without is_recipe must parse as false '
              '— matches the DB default of false');
    });

    test('parses is_recipe: false as false', () {
      final list = ShoppingList.fromJson({...baseRow, 'is_recipe': false});
      expect(list.isRecipe, isFalse);
    });

    test('parses is_recipe: true as true', () {
      final list = ShoppingList.fromJson({...baseRow, 'is_recipe': true});
      expect(list.isRecipe, isTrue,
          reason: 'PDF-imported recipes must round-trip the true value');
    });
  });

  group('ListRepository.createList — #25 AC2: is_recipe on insert', () {
    late MockUser user;
    late MockSupabaseQueryBuilder listsBuilder;
    late MockSupabaseQueryBuilder membersBuilder;

    setUp(() {
      user = MockUser();
      when(() => authClient.currentUser).thenReturn(user);
      when(() => user.id).thenReturn('user-1');

      listsBuilder = MockSupabaseQueryBuilder();
      membersBuilder = MockSupabaseQueryBuilder();
      when(() => client.from('shopping_lists'))
          .thenAnswer((_) => listsBuilder);
      when(() => client.from('list_members'))
          .thenAnswer((_) => membersBuilder);

      registerFallbackValue(<String, dynamic>{});
    });

    test(
        'default createList call inserts is_recipe: false so the row '
        'appears on the Lists screen, not the Recipes screen', () async {
      Map<String, dynamic>? captured;
      when(() => listsBuilder.insert(any())).thenAnswer((inv) {
        captured = inv.positionalArguments[0] as Map<String, dynamic>;
        return _FakeInsertSelectSingle({
          'id': 'list-1',
          'name': 'Test',
          'owner_id': 'user-1',
          'sort_position': 0,
          'is_recipe': false,
          'created_at': '2024-01-01T00:00:00.000Z',
        });
      });
      when(() => membersBuilder.insert(any()))
          .thenAnswer((_) => _FakeVoidInsert());

      final repo = ListRepository(client);
      await repo.createList('Test');

      expect(captured, isNotNull);
      expect(captured!['is_recipe'], isFalse,
          reason: 'manual list creation sends is_recipe: false');
    });

    test(
        'createList with isRecipe: true inserts is_recipe: true so the '
        'row appears on the Recipes screen', () async {
      Map<String, dynamic>? captured;
      when(() => listsBuilder.insert(any())).thenAnswer((inv) {
        captured = inv.positionalArguments[0] as Map<String, dynamic>;
        return _FakeInsertSelectSingle({
          'id': 'list-2',
          'name': 'Rezept',
          'owner_id': 'user-1',
          'sort_position': 0,
          'is_recipe': true,
          'created_at': '2024-01-01T00:00:00.000Z',
        });
      });
      when(() => membersBuilder.insert(any()))
          .thenAnswer((_) => _FakeVoidInsert());

      final repo = ListRepository(client);
      await repo.createList('Rezept', isRecipe: true);

      expect(captured, isNotNull);
      expect(captured!['is_recipe'], isTrue,
          reason: 'PDF import path sends is_recipe: true');
    });
  });

  group('ListRepository.watchMyLists — #25 AC3: is_recipe filter', () {
    test('a stalled first snapshot times out and cancels its subscription', () async {
      var cancelled = false;
      final source = StreamController<List<Map<String, dynamic>>>(
        onCancel: () { cancelled = true; },
      );
      addTearDown(source.close);
      final fakeBuilder = _FakeStreamFilterBuilder(source.stream);
      when(() => queryBuilder.stream(primaryKey: any(named: 'primaryKey')))
          .thenAnswer((_) => fakeBuilder);
      final repo = ListRepository(client,
          initialLoadTimeout: const Duration(milliseconds: 20));

      await expectLater(repo.watchMyLists().first,
          throwsA(isA<BackendFailure>().having((e) => e.operation, 'operation', 'load_lists')));
      expect(cancelled, isTrue);
    });

    test('an idle healthy stream does not time out after its first snapshot', () async {
      final source = StreamController<List<Map<String, dynamic>>>();
      addTearDown(source.close);
      final fakeBuilder = _FakeStreamFilterBuilder(source.stream);
      when(() => queryBuilder.stream(primaryKey: any(named: 'primaryKey')))
          .thenAnswer((_) => fakeBuilder);
      final repo = ListRepository(client,
          initialLoadTimeout: const Duration(milliseconds: 20));
      final events = <List<ShoppingList>>[];
      final errors = <Object>[];
      final subscription = repo.watchMyLists().listen(events.add, onError: errors.add);
      source.add([]);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(events, hasLength(1));
      expect(errors, isEmpty);
      await subscription.cancel();
    });

    test('reports safe metadata for a failed subscription', () async {
      final recorded = <Object>[];
      CrashlyticsReporter.recordError = (error, stack, {fatal = false}) async {
        recorded.add(error);
      };
      addTearDown(() {
        CrashlyticsReporter.recordError =
            CrashlyticsReporter.defaultRecordError;
      });
      final fakeBuilder = _FakeStreamFilterBuilder(
        Stream.error(
          const PostgrestException(
            message: 'secret-access-token',
            code: '526',
            details: 'secret-refresh-token',
            hint: 'secret-password',
          ),
        ),
      );
      when(
        () => queryBuilder.stream(primaryKey: any(named: 'primaryKey')),
      ).thenAnswer((_) => fakeBuilder);

      await expectLater(
        ListRepository(client).watchMyLists().first,
        throwsA(
          isA<BackendFailure>().having((e) => e.statusCode, 'status', 526),
        ),
      );
      expect(recorded.single.toString(), contains('load_lists'));
      expect(recorded.single.toString(), isNot(contains('secret-')));
    });

    test(
        'only emits rows where is_recipe is false — recipes are hidden from '
        'the Lists screen', () async {
      final rows = [
        {
          'id': 'list-1',
          'name': 'Wocheneinkauf',
          'owner_id': 'user-1',
          'created_at': '2024-01-01T00:00:00.000Z',
          'sort_position': 1,
          'is_recipe': false,
        },
        {
          'id': 'list-2',
          'name': 'Lasagne',
          'owner_id': 'user-1',
          'created_at': '2024-01-01T00:00:00.000Z',
          'sort_position': 2,
          'is_recipe': true,
        },
      ];

      final fakeBuilder = _FakeStreamFilterBuilder(Stream.value(rows));
      when(() => queryBuilder.stream(primaryKey: any(named: 'primaryKey')))
          .thenAnswer((_) => fakeBuilder);

      final repo = ListRepository(client);
      final result = await repo.watchMyLists().first;

      expect(
        result.length,
        1,
        reason: 'the recipe row must be filtered out — '
            'watchMyLists supplies the Lists screen only',
      );
      expect(result[0].name, 'Wocheneinkauf');
      expect(result[0].isRecipe, isFalse);
    });
  });

  group('ListRepository.watchMyRecipes — #25 AC4: is_recipe filter', () {
    test(
        'only emits rows where is_recipe is true — regular lists are hidden '
        'from the Recipes screen', () async {
      final rows = [
        {
          'id': 'list-1',
          'name': 'Wocheneinkauf',
          'owner_id': 'user-1',
          'created_at': '2024-01-01T00:00:00.000Z',
          'sort_position': 1,
          'is_recipe': false,
        },
        {
          'id': 'list-2',
          'name': 'Lasagne',
          'owner_id': 'user-1',
          'created_at': '2024-01-01T00:00:00.000Z',
          'sort_position': 2,
          'is_recipe': true,
        },
      ];

      final fakeBuilder = _FakeStreamFilterBuilder(Stream.value(rows));
      when(() => queryBuilder.stream(primaryKey: any(named: 'primaryKey')))
          .thenAnswer((_) => fakeBuilder);

      final repo = ListRepository(client);
      final result = await repo.watchMyRecipes().first;

      expect(
        result.length,
        1,
        reason: 'the regular list row must be filtered out — '
            'watchMyRecipes supplies the Recipes screen only',
      );
      expect(result[0].name, 'Lasagne');
      expect(result[0].isRecipe, isTrue);
    });
  });

  group('ListRepository.createList — #25 AC7: recipe inherits list_members sharing', () {
    late MockUser user;
    late MockSupabaseQueryBuilder listsBuilder;
    late MockSupabaseQueryBuilder membersBuilder;

    setUp(() {
      user = MockUser();
      when(() => authClient.currentUser).thenReturn(user);
      when(() => user.id).thenReturn('user-a');

      listsBuilder = MockSupabaseQueryBuilder();
      membersBuilder = MockSupabaseQueryBuilder();
      when(() => client.from('shopping_lists'))
          .thenAnswer((_) => listsBuilder);
      when(() => client.from('list_members'))
          .thenAnswer((_) => membersBuilder);

      registerFallbackValue(<String, dynamic>{});
    });

    test(
        'creating a recipe inserts a list_members row with the correct '
        'list_id and user_id — same mechanism as a regular list', () async {
      Map<String, dynamic>? capturedMemberPayload;

      when(() => listsBuilder.insert(any())).thenAnswer((_) =>
          _FakeInsertSelectSingle({
            'id': 'recipe-1',
            'name': 'Lasagne',
            'owner_id': 'user-a',
            'sort_position': 0,
            'is_recipe': true,
            'created_at': '2024-01-01T00:00:00.000Z',
          }));
      when(() => membersBuilder.insert(any())).thenAnswer((inv) {
        capturedMemberPayload =
            inv.positionalArguments[0] as Map<String, dynamic>;
        return _FakeVoidInsert();
      });

      final repo = ListRepository(client);
      await repo.createList('Lasagne', isRecipe: true);

      expect(
        capturedMemberPayload,
        isNotNull,
        reason: 'a list_members row must be inserted so the creating user '
            'can see the recipe and household members share it via RLS',
      );
      expect(
        capturedMemberPayload!['list_id'],
        'recipe-1',
        reason: 'membership must reference the new recipe id',
      );
      expect(
        capturedMemberPayload!['user_id'],
        'user-a',
        reason: 'membership must reference the creating user id',
      );
    });

    test(
        'recipe membership payload is structurally identical to a regular '
        'list membership — no separate recipe table or RLS change needed',
        () async {
      final memberPayloads = <Map<String, dynamic>>[];
      var callCount = 0;

      when(() => listsBuilder.insert(any())).thenAnswer((_) {
        callCount++;
        return _FakeInsertSelectSingle({
          'id': callCount == 1 ? 'list-1' : 'recipe-1',
          'name': callCount == 1 ? 'Wocheneinkauf' : 'Lasagne',
          'owner_id': 'user-a',
          'sort_position': 0,
          'is_recipe': callCount != 1,
          'created_at': '2024-01-01T00:00:00.000Z',
        });
      });
      when(() => membersBuilder.insert(any())).thenAnswer((inv) {
        memberPayloads.add(inv.positionalArguments[0] as Map<String, dynamic>);
        return _FakeVoidInsert();
      });

      final repo = ListRepository(client);
      await repo.createList('Wocheneinkauf');
      await repo.createList('Lasagne', isRecipe: true);

      expect(
        memberPayloads.length,
        2,
        reason: 'both a list and a recipe must produce a list_members row',
      );
      expect(
        memberPayloads[0].keys,
        unorderedEquals(memberPayloads[1].keys),
        reason: 'recipe membership uses the same list_members columns as a '
            'regular list — RLS policies apply uniformly to both',
      );
      expect(
        memberPayloads[0]['user_id'],
        memberPayloads[1]['user_id'],
        reason: 'both memberships reference the same creating user',
      );
    });
  });

  group('ListRepository.createList — #24 AC2: sort_position ordering', () {
    late MockUser user;
    late MockSupabaseQueryBuilder listsBuilder;
    late MockSupabaseQueryBuilder membersBuilder;

    setUp(() {
      user = MockUser();
      when(() => authClient.currentUser).thenReturn(user);
      when(() => user.id).thenReturn('user-1');

      listsBuilder = MockSupabaseQueryBuilder();
      membersBuilder = MockSupabaseQueryBuilder();
      // Override the default file-level stub that returns the shared
      // `queryBuilder` so we can route the two `from()` calls separately.
      when(() => client.from('shopping_lists'))
          .thenAnswer((_) => listsBuilder);
      when(() => client.from('list_members'))
          .thenAnswer((_) => membersBuilder);

      registerFallbackValue(<String, dynamic>{});
    });

    test(
        'inserts new list with a monotonically-increasing sort_position '
        'so it lands after existing back-filled / re-numbered lists',
        () async {
      Map<String, dynamic>? capturedListPayload;
      when(() => listsBuilder.insert(any())).thenAnswer((inv) {
        capturedListPayload =
            inv.positionalArguments[0] as Map<String, dynamic>;
        return _FakeInsertSelectSingle({
          'id': 'list-99',
          'name': 'Rezept',
          'owner_id': 'user-1',
          'sort_position': capturedListPayload!['sort_position'],
          'created_at': '2024-01-01T00:00:00.000Z',
        });
      });
      when(() => membersBuilder.insert(any()))
          .thenAnswer((_) => _FakeVoidInsert());

      final beforeEpoch = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final repo = ListRepository(client);
      await repo.createList('Rezept');
      final afterEpoch = DateTime.now().millisecondsSinceEpoch ~/ 1000;

      expect(capturedListPayload, isNotNull);
      expect(
        capturedListPayload!['sort_position'],
        isA<int>(),
        reason: 'createList must set sort_position explicitly — the DB '
            'default of 0 places new lists ABOVE every back-filled list '
            '(epoch-seconds positions ~1.7B), which surfaces as the #24 bug',
      );
      expect(
        capturedListPayload!['sort_position'],
        inInclusiveRange(beforeEpoch, afterEpoch),
        reason: 'sort_position should be current epoch seconds — '
            'consistent with the back-fill in '
            '20260429_add_sort_position_to_shopping_lists.sql so the new '
            'list lands at the bottom of the lists screen',
      );
    });
  });
}
