// <module>
// Computes a market's walking order from validated category assignments.
// </module>

import 'dart:async';

import 'package:einkaufsliste/core/item_sort.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:einkaufsliste/core/supabase_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'catalog_repository.dart';

final marketSorterProvider = Provider.autoDispose<MarketSorter>(
  (_) => MarketSorter((listId, market, names) async {
    final response = await supabase.functions.invoke(
      'market-sort',
      body: {
        'listId': listId,
        'marketId': market.id,
        'revision': market.revision,
        'names': names,
      },
    );
    final data = response.data;
    if (data is! Map || data['assignments'] is! List) {
      throw const FormatException('Missing market assignments');
    }
    return data['assignments'] as List<Object?>;
  }),
);

// <description>
// Returns the computed order and the items that need manual placement.
// </description>
typedef MarketSortResult = ({
  List<String> orderedIds,
  List<String> unassignedIds,
  bool unavailable,
});

// <description>
// Keeps the prior order within a category and places unassigned items after
// assigned items. Checked items never go to the assignment service.
// </description>
class MarketSorter {
  const MarketSorter(this._assign);

  final Future<List<Object?>> Function(
    String listId,
    Market market,
    List<String> names,
  )
  _assign;

  Future<MarketSortResult> sort(
    String listId,
    Market market,
    List<ShoppingItem> snapshot,
  ) async {
    final items = sortItemsDefault(snapshot);
    final open = items.where((item) => !item.isChecked).toList();
    final orderedIds = items.map((item) => item.id).toList();
    final openIds = open.map((item) => item.id).toList();
    if (open.isEmpty || market.categories.isEmpty) {
      return (
        orderedIds: orderedIds,
        unassignedIds: openIds,
        unavailable: false,
      );
    }

    final names = open.map((item) => item.name).toSet().toList();
    final List<Object?> assignments;
    try {
      assignments = await _assign(
        listId,
        market,
        names,
      ).timeout(const Duration(seconds: 20));
      if (assignments.length != names.length) {
        throw const FormatException('Wrong number of market assignments');
      }
    } on FunctionException catch (error) {
      if (error.status == 409) throw const MarketChanged();
      return (
        orderedIds: orderedIds,
        unassignedIds: openIds,
        unavailable: true,
      );
    } on Exception {
      return (
        orderedIds: orderedIds,
        unassignedIds: openIds,
        unavailable: true,
      );
    }

    final byName = Map<String, Object?>.fromIterables(names, assignments);
    final byCategory = {
      for (final category in market.categories) category.id: <String>[],
    };
    final unassigned = <String>[];
    for (final item in open) {
      (byCategory[byName[item.name]] ?? unassigned).add(item.id);
    }
    return (
      orderedIds: [
        for (final ids in byCategory.values) ...ids,
        ...unassigned,
        for (final item in items)
          if (item.isChecked) item.id,
      ],
      unassignedIds: unassigned,
      unavailable: false,
    );
  }
}
