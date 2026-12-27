// <module>
// Loads and mutates the shared catalog, keeping session handling, storage and
// concurrent edits behind its public operations.
// </module>

import 'dart:async';

import 'package:einkaufsliste/core/auth_providers.dart';
import 'package:einkaufsliste/core/supabase_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

const _markets = 'market_catalog_markets';
const _members = 'market_catalog_members';
const _marketFields = 'id,name,categories,revision';

// <description>
// A market snapshot with the category order and revision it was read at.
// </description>
class Market {
  Market({
    required this.id,
    required this.name,
    required List<MarketCategory> categories,
    int revision = 0,
  }) : categories = List.unmodifiable(categories),
       _revision = revision;

  factory Market._fromRow(Map<String, dynamic> row) => Market(
    id: row['id'] as String,
    name: row['name'] as String,
    categories: (row['categories'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(MarketCategory._fromRow)
        .toList(),
    revision: row['revision'] as int,
  );

  final String id;
  final String name;
  final List<MarketCategory> categories;
  final int _revision;
}

// <description>
// A stable category identity with the details used to describe its contents.
// </description>
class MarketCategory {
  const MarketCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.examples,
  });

  factory MarketCategory._fromRow(Map<String, dynamic> row) => MarketCategory(
    id: row['id'] as String,
    name: row['name'] as String,
    description: row['description'] as String,
    examples: row['examples'] as String,
  );

  final String id;
  final String name;
  final String description;
  final String examples;

  Map<String, String> _toRow() => {
    'id': id,
    'name': name,
    'description': description,
    'examples': examples,
  };
}

// <description>
// Signals that the signed-in account has no catalog membership.
// </description>
class MarketCatalogUnavailable implements Exception {
  const MarketCatalogUnavailable();
}

// <description>
// Signals that a market changed or was removed since the user opened it.
// </description>
class MarketChanged implements Exception {
  const MarketChanged();
}

final marketCatalogRepositoryProvider =
    Provider.autoDispose<MarketCatalogRepository>(
      (ref) => _SupabaseMarketCatalogRepository(supabase),
    );

Duration? _manualRetry(int retryCount, Object error) => null;

final marketCatalogProvider = StreamProvider.autoDispose<List<Market>>((
  ref,
) async* {
  final auth = ref.watch(authRepositoryProvider);
  final repository = ref.watch(marketCatalogRepositoryProvider);
  await auth.ensureSession();
  if (!ref.mounted) return;
  yield await repository.readMarkets();
  // Refresh only while the catalog is watched. Every read enforces RLS,
  // including discovery of market deletions and revoked accounts.
  yield* Stream<void>.periodic(
    const Duration(seconds: 5),
  ).asyncMap((_) => repository.readMarkets());
}, retry: _manualRetry);

// <description>
// The catalog's read and edit operations, independent of storage.
// </description>
abstract interface class MarketCatalogRepository {
  Future<List<Market>> readMarkets();
  Future<void> createMarket(String name);
  Future<void> renameMarket(Market market, String name);
  Future<void> deleteMarket(Market market);
  Future<void> saveCategory(
    Market market, {
    String? categoryId,
    required String name,
    required String description,
    required String examples,
  });
  Future<void> deleteCategory(Market market, String categoryId);
  Future<void> moveCategory(Market market, int from, int to);
}

// <description>
// Restricts writes by the snapshot revision so two devices cannot silently
// overwrite each other's changes to the same market.
// </description>
class _SupabaseMarketCatalogRepository implements MarketCatalogRepository {
  _SupabaseMarketCatalogRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Market>> readMarkets() async {
    final rows = await _client
        .from(_markets)
        .select(_marketFields)
        .order('name', ascending: true)
        .order('id', ascending: true);
    if (rows.isEmpty) {
      final membership = await _client
          .from(_members)
          .select('user_id')
          .maybeSingle();
      if (membership == null) throw const MarketCatalogUnavailable();
    }
    return rows.map(Market._fromRow).toList(growable: false);
  }

  @override
  Future<void> createMarket(String name) async {
    await _client.from(_markets).insert({'name': name.trim()});
  }

  @override
  Future<void> renameMarket(Market market, String name) =>
      _update(market, {'name': name.trim()});

  @override
  Future<void> deleteMarket(Market market) async {
    final deleted = await _client
        .from(_markets)
        .delete()
        .eq('id', market.id)
        .eq('revision', market._revision)
        .select('id')
        .maybeSingle();
    if (deleted == null) throw const MarketChanged();
  }

  @override
  Future<void> saveCategory(
    Market market, {
    String? categoryId,
    required String name,
    required String description,
    required String examples,
  }) {
    final category = MarketCategory(
      id: categoryId ?? const Uuid().v4(),
      name: name.trim(),
      description: description.trim(),
      examples: examples.trim(),
    );
    final categories = [...market.categories];
    if (categoryId == null) {
      categories.add(category);
    } else {
      final index = categories.indexWhere(
        (candidate) => candidate.id == categoryId,
      );
      if (index < 0) throw const MarketChanged();
      categories[index] = category;
    }
    return _saveCategories(market, categories);
  }

  @override
  Future<void> deleteCategory(Market market, String categoryId) =>
      _saveCategories(
        market,
        market.categories.where((category) => category.id != categoryId),
      );

  @override
  Future<void> moveCategory(Market market, int from, int to) {
    if (from == to) return Future.value();
    final categories = [...market.categories];
    final moved = categories.removeAt(from);
    categories.insert(to, moved);
    return _saveCategories(market, categories);
  }

  Future<void> _saveCategories(
    Market market,
    Iterable<MarketCategory> categories,
  ) => _update(market, {
    'categories': categories.map((category) => category._toRow()).toList(),
  });

  Future<void> _update(Market market, Map<String, Object> values) async {
    final updated = await _client
        .from(_markets)
        .update(values)
        .eq('id', market.id)
        .eq('revision', market._revision)
        .select('id')
        .maybeSingle();
    if (updated == null) throw const MarketChanged();
  }
}
