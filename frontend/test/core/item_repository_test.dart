import 'dart:async';

import 'package:einkaufsliste/core/item_repository.dart';
import 'package:einkaufsliste/core/local_cache.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockSupabaseClient extends Mock implements SupabaseClient {}

class MockSupabaseQueryBuilder extends Mock implements SupabaseQueryBuilder {}

class MockSupabaseStreamFilterBuilder extends Mock
    implements SupabaseStreamFilterBuilder {}

class MockGoTrueClient extends Mock implements GoTrueClient {}

class MockUser extends Mock implements User {}

/// A Fake [PostgrestFilterBuilder] that completes immediately with an empty
/// list. We capture which [column]/[value] was passed to [eq] so we can
/// assert on it without using `when` inside a stub callback.
// ignore: must_be_immutable
class _FakeFilterBuilder extends Fake
    implements PostgrestFilterBuilder<PostgrestList> {
  String? capturedEqColumn;
  Object? capturedEqValue;

  @override
  PostgrestFilterBuilder<PostgrestList> eq(String column, Object value) {
    capturedEqColumn = column;
    capturedEqValue = value;
    return this;
  }

  // Make the builder awaitable with an empty result.
  @override
  Future<U> then<U>(
    FutureOr<U> Function(PostgrestList) onValue, {
    Function? onError,
  }) =>
      Future<PostgrestList>.value([]).then(onValue, onError: onError);
}

/// Awaitable fake for RPC calls that return [PostgrestFilterBuilder<dynamic>].
class _FakeDynamicFilterBuilder extends Fake
    implements PostgrestFilterBuilder<dynamic> {
  @override
  Future<U> then<U>(
    FutureOr<U> Function(dynamic) onValue, {
    Function? onError,
  }) =>
      Future<dynamic>.value(null).then(onValue, onError: onError);
}

/// A [PostgrestFilterBuilder] that supports the .eq().select() chain used by
/// [ItemRepository.deleteItem] and resolves with [_rows].
// ignore: must_be_immutable
class _FakeDeleteBuilder extends Fake
    implements PostgrestFilterBuilder<PostgrestList> {
  _FakeDeleteBuilder(this._rows);

  final List<Map<String, dynamic>> _rows;
  String? capturedEqColumn;
  Object? capturedEqValue;

  @override
  PostgrestFilterBuilder<PostgrestList> eq(String column, Object value) {
    capturedEqColumn = column;
    capturedEqValue = value;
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

/// A [PostgrestFilterBuilder] that captures both the update data and the eq filter.
// ignore: must_be_immutable
class _CapturingFilterBuilder extends Fake
    implements PostgrestFilterBuilder<PostgrestList> {
  Map<String, dynamic>? capturedUpdateData;
  String? capturedEqColumn;
  Object? capturedEqValue;

  // Called by reorderItems: update({'default_order': n})
  // Actually update is called on queryBuilder, not this — this is the result of update()
  // So we capture eq() here.
  @override
  PostgrestFilterBuilder<PostgrestList> eq(String column, Object value) {
    capturedEqColumn = column;
    capturedEqValue = value;
    return this;
  }

  @override
  Future<U> then<U>(
    FutureOr<U> Function(PostgrestList) onValue, {
    Function? onError,
  }) =>
      Future<PostgrestList>.value([]).then(onValue, onError: onError);
}

/// Real subclass (not a mock) that forwards [listen] to an inner test
/// stream — avoids nested `when(...)` inside stub responses.
class _FakeStreamBuilder extends Fake implements SupabaseStreamBuilder {
  _FakeStreamBuilder(this._inner);

  final Stream<List<Map<String, dynamic>>> _inner;

  @override
  StreamSubscription<List<Map<String, dynamic>>> listen(
    void Function(List<Map<String, dynamic>>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return _inner.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

Map<String, dynamic> _itemJson({
  required String id,
  required String name,
  bool isChecked = false,
  int defaultOrder = 0,
}) =>
    {
      'id': id,
      'list_id': 'list-1',
      'name': name,
      'is_checked': isChecked,
      'added_by': 'user-1',
      'default_order': defaultOrder,
      'created_at': '2024-01-01T00:00:00.000Z',
      'quantity': 1,
    };

_FakeStreamBuilder _streamBuilderFrom(
  Stream<List<Map<String, dynamic>>> source,
) =>
    _FakeStreamBuilder(source);

void main() {
  late MockSupabaseClient client;
  late MockSupabaseQueryBuilder queryBuilder;
  late MockSupabaseStreamFilterBuilder streamFilterBuilder;
  late LocalCache cache;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    cache = LocalCache(prefs);

    client = MockSupabaseClient();
    queryBuilder = MockSupabaseQueryBuilder();
    streamFilterBuilder = MockSupabaseStreamFilterBuilder();

    when(() => client.from('items')).thenAnswer((_) => queryBuilder);
    when(() => queryBuilder.stream(primaryKey: ['id']))
        .thenAnswer((_) => streamFilterBuilder);
  });

  group('ItemRepository.setQuantity', () {
    test('calls update with correct quantity', () async {
      final fakeFilter = _FakeFilterBuilder();
      when(() => queryBuilder.update(any())).thenAnswer((_) => fakeFilter);

      final repo = ItemRepository(client, cache);
      await repo.setQuantity('item-1', 3);

      verify(() => queryBuilder.update({'quantity': 3})).called(1);
      expect(fakeFilter.capturedEqColumn, 'id');
      expect(fakeFilter.capturedEqValue, 'item-1');
    });

    test('throws ArgumentError when quantity < 1', () {
      final repo = ItemRepository(client, cache);
      expect(
        () => repo.setQuantity('item-1', 0),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  group('ItemRepository.addItem', () {
    late MockGoTrueClient mockAuth;
    late MockUser mockUser;

    setUp(() {
      mockAuth = MockGoTrueClient();
      mockUser = MockUser();
      when(() => client.auth).thenReturn(mockAuth);
      when(() => mockAuth.currentUser).thenReturn(mockUser);
      when(() => mockUser.id).thenReturn('user-1');
    });

    test('inserts item with correct fields', () async {
      Map<String, dynamic>? captured;
      when(() => queryBuilder.insert(any())).thenAnswer((inv) {
        captured = inv.positionalArguments[0] as Map<String, dynamic>;
        return _FakeFilterBuilder();
      });

      final repo = ItemRepository(client, cache);
      await repo.addItem('list-1', 'Milch', quantity: 2);

      expect(captured, isNotNull);
      expect(captured!['list_id'], 'list-1');
      expect(captured!['name'], 'Milch');
      expect(captured!['is_checked'], false);
      expect(captured!['added_by'], 'user-1');
      expect(captured!['quantity'], 2);
      expect(captured!['default_order'], isA<int>());
    });

    test('defaults quantity to 1', () async {
      Map<String, dynamic>? captured;
      when(() => queryBuilder.insert(any())).thenAnswer((inv) {
        captured = inv.positionalArguments[0] as Map<String, dynamic>;
        return _FakeFilterBuilder();
      });

      final repo = ItemRepository(client, cache);
      await repo.addItem('list-1', 'Brot');

      expect(captured!['quantity'], 1);
    });
  });

  group('ItemRepository.toggleCheck', () {
    test('updates is_checked to opposite value', () async {
      final fakeFilter = _FakeFilterBuilder();
      when(() => queryBuilder.update(any())).thenAnswer((_) => fakeFilter);

      final repo = ItemRepository(client, cache);
      await repo.toggleCheck('item-1', true);

      verify(() => queryBuilder.update({'is_checked': false})).called(1);
      expect(fakeFilter.capturedEqColumn, 'id');
      expect(fakeFilter.capturedEqValue, 'item-1');
    });

    test('toggles false to true', () async {
      final fakeFilter = _FakeFilterBuilder();
      when(() => queryBuilder.update(any())).thenAnswer((_) => fakeFilter);

      final repo = ItemRepository(client, cache);
      await repo.toggleCheck('item-2', false);

      verify(() => queryBuilder.update({'is_checked': true})).called(1);
      expect(fakeFilter.capturedEqValue, 'item-2');
    });
  });

  group('ItemRepository.renameItem', () {
    test('updates name field', () async {
      final fakeFilter = _FakeFilterBuilder();
      when(() => queryBuilder.update(any())).thenAnswer((_) => fakeFilter);

      final repo = ItemRepository(client, cache);
      await repo.renameItem('item-1', 'Vollmilch');

      verify(() => queryBuilder.update({'name': 'Vollmilch'})).called(1);
      expect(fakeFilter.capturedEqColumn, 'id');
      expect(fakeFilter.capturedEqValue, 'item-1');
    });
  });

  group('ItemRepository.deleteItem', () {
    test('completes normally when backend confirms 1 row deleted', () async {
      final deletedRow = {
        'id': 'item-1',
        'list_id': 'list-1',
        'name': 'Milch',
        'is_checked': false,
        'added_by': 'user-1',
        'default_order': 0,
        'created_at': '2024-01-01T00:00:00.000Z',
        'quantity': 1,
      };
      final fakeBuilder = _FakeDeleteBuilder([deletedRow]);
      when(() => queryBuilder.delete()).thenAnswer((_) => fakeBuilder);

      final repo = ItemRepository(client, cache);
      await repo.deleteItem('item-1');

      verify(() => queryBuilder.delete()).called(1);
      expect(fakeBuilder.capturedEqColumn, 'id');
      expect(fakeBuilder.capturedEqValue, 'item-1');
    });

    test('throws StateError when backend deletes 0 rows (blocked by RLS)',
        () async {
      final fakeBuilder = _FakeDeleteBuilder([]);
      when(() => queryBuilder.delete()).thenAnswer((_) => fakeBuilder);

      final repo = ItemRepository(client, cache);
      await expectLater(
        repo.deleteItem('item-1'),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('ItemRepository.clearList', () {
    test('deletes all items filtered by list_id', () async {
      final fakeBuilder = _FakeFilterBuilder();
      when(() => queryBuilder.delete()).thenAnswer((_) => fakeBuilder);

      final repo = ItemRepository(client, cache);
      await repo.clearList('list-1');

      verify(() => queryBuilder.delete()).called(1);
      expect(fakeBuilder.capturedEqColumn, 'list_id');
      expect(fakeBuilder.capturedEqValue, 'list-1');
    });
  });

  group('ItemRepository.importListIntoList', () {
    test('calls RPC with correct params', () async {
      when(
        () => client.rpc(any(), params: any(named: 'params')),
      ).thenAnswer((_) => _FakeDynamicFilterBuilder());

      final repo = ItemRepository(client, cache);
      await repo.importListIntoList('src-list', 'dst-list');

      verify(
        () => client.rpc(
          'import_list_into_list',
          params: {
            'p_source_list_id': 'src-list',
            'p_target_list_id': 'dst-list',
          },
        ),
      ).called(1);
    });
  });

  group('ItemRepository.watchItems', () {
    test('emits cached items before the live stream', () async {
      final cachedJson = _itemJson(id: 'cached', name: 'Milch');
      await cache.write('cache_items_list-1', [cachedJson]);

      final builder = _streamBuilderFrom(
        const Stream<List<Map<String, dynamic>>>.empty(),
      );
      when(() => streamFilterBuilder.eq('list_id', 'list-1'))
          .thenAnswer((_) => builder);

      final repo = ItemRepository(client, cache);
      final emissions = await repo.watchItems('list-1').take(1).toList();

      expect(emissions, hasLength(1));
      expect(emissions.first.map((i) => i.id).toList(), ['cached']);
      expect(emissions.first.first.name, 'Milch');
    });

    test('skips cache emission when cache is empty', () async {
      final liveJson = _itemJson(id: 'live', name: 'Brot');
      final builder = _streamBuilderFrom(
        Stream<List<Map<String, dynamic>>>.value([liveJson]),
      );
      when(() => streamFilterBuilder.eq('list_id', 'list-1'))
          .thenAnswer((_) => builder);

      final repo = ItemRepository(client, cache);
      final emissions = await repo.watchItems('list-1').take(1).toList();

      expect(emissions, hasLength(1));
      expect(emissions.first.map((i) => i.name).toList(), ['Brot']);
    });

    test('writes live emissions to the cache', () async {
      final liveJson = _itemJson(id: 'live', name: 'Käse');
      final builder = _streamBuilderFrom(
        Stream<List<Map<String, dynamic>>>.value([liveJson]),
      );
      when(() => streamFilterBuilder.eq('list_id', 'list-1'))
          .thenAnswer((_) => builder);

      final repo = ItemRepository(client, cache);
      await repo.watchItems('list-1').take(1).toList();

      final persisted = cache.read<List<ShoppingItem>>(
        'cache_items_list-1',
        (json) => (json as List)
            .map((e) => ShoppingItem.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
      expect(persisted, isNotNull);
      expect(persisted!.single.name, 'Käse');
    });

    test('emits cached items first, then live data', () async {
      final cachedJson = _itemJson(id: 'cached', name: 'Milch');
      await cache.write('cache_items_list-1', [cachedJson]);

      final builder = _streamBuilderFrom(
        Stream<List<Map<String, dynamic>>>.fromIterable([
          [_itemJson(id: 'live', name: 'Brot')],
        ]),
      );
      when(() => streamFilterBuilder.eq('list_id', 'list-1'))
          .thenAnswer((_) => builder);

      final repo = ItemRepository(client, cache);
      final emissions = await repo.watchItems('list-1').take(2).toList();

      expect(emissions, hasLength(2));
      expect(emissions[0].first.name, 'Milch');
      expect(emissions[1].first.name, 'Brot');
    });
  });

  group('ItemRepository.restoreItem', () {
    late MockGoTrueClient mockAuth;
    late MockUser mockUser;

    setUp(() {
      mockAuth = MockGoTrueClient();
      mockUser = MockUser();
      when(() => client.auth).thenReturn(mockAuth);
      when(() => mockAuth.currentUser).thenReturn(mockUser);
      when(() => mockUser.id).thenReturn('user-1');
    });

    test('inserts the item preserving is_checked, default_order, name, quantity, added_by, list_id — omitting id and created_at', () async {
      Map<String, dynamic>? captured;
      when(() => queryBuilder.insert(any())).thenAnswer((inv) {
        captured = inv.positionalArguments[0] as Map<String, dynamic>;
        return _FakeFilterBuilder();
      });

      final item = ShoppingItem(
        id: 'old-id',
        listId: 'list-42',
        name: 'Tomaten',
        isChecked: true,
        addedBy: 'user-7',
        defaultOrder: 5,
        createdAt: DateTime.parse('2024-03-01T10:00:00.000Z'),
        quantity: 3,
      );

      final repo = ItemRepository(client, cache);
      await repo.restoreItem(item);

      expect(captured, isNotNull);
      expect(captured!['list_id'], 'list-42');
      expect(captured!['name'], 'Tomaten');
      expect(captured!['is_checked'], true);
      expect(captured!['added_by'], 'user-7');
      expect(captured!['default_order'], 5);
      expect(captured!['quantity'], 3);
      expect(captured!.containsKey('id'), isFalse);
      expect(captured!.containsKey('created_at'), isFalse);
    });

    test('restores an unchecked item preserving is_checked=false', () async {
      Map<String, dynamic>? captured;
      when(() => queryBuilder.insert(any())).thenAnswer((inv) {
        captured = inv.positionalArguments[0] as Map<String, dynamic>;
        return _FakeFilterBuilder();
      });

      final item = ShoppingItem(
        id: 'some-id',
        listId: 'list-1',
        name: 'Brot',
        isChecked: false,
        addedBy: 'user-1',
        defaultOrder: 0,
        createdAt: DateTime.parse('2024-01-01T00:00:00.000Z'),
      );

      final repo = ItemRepository(client, cache);
      await repo.restoreItem(item);

      expect(captured!['is_checked'], false);
      expect(captured!['name'], 'Brot');
    });
  });

  group('ItemRepository.reorderItems', () {
    test('updates defaultOrder for each item id in the given order', () async {
      final capturedUpdatePayloads = <Map<String, dynamic>>[];
      final fakeBuilders = <_CapturingFilterBuilder>[];

      when(() => queryBuilder.update(any())).thenAnswer((inv) {
        capturedUpdatePayloads.add(
          Map<String, dynamic>.from(
            inv.positionalArguments[0] as Map,
          ),
        );
        final builder = _CapturingFilterBuilder();
        fakeBuilders.add(builder);
        return builder;
      });

      final repo = ItemRepository(client, cache);
      await repo.reorderItems(['item-c', 'item-a', 'item-b']);

      expect(fakeBuilders, hasLength(3));
      expect(fakeBuilders[0].capturedEqValue, 'item-c');
      expect(fakeBuilders[1].capturedEqValue, 'item-a');
      expect(fakeBuilders[2].capturedEqValue, 'item-b');

      // defaultOrder values must be strictly increasing
      final orders = capturedUpdatePayloads
          .map((p) => p['default_order'] as int)
          .toList();
      expect(orders[0] < orders[1], isTrue);
      expect(orders[1] < orders[2], isTrue);
    });
  });
}
