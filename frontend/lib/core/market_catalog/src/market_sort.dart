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
  String? failure,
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
      return (orderedIds: orderedIds, unassignedIds: openIds, failure: null);
    }

    final names = open.map((item) => item.name).toSet().toList();
    MarketSortResult failed(String reason) =>
        (orderedIds: orderedIds, unassignedIds: const [], failure: reason);
    final List<Object?> assignments;
    try {
      assignments = await _assign(
        listId,
        market,
        names,
      ).timeout(const Duration(seconds: 40));
      if (assignments.length != names.length) {
        throw const FormatException('Wrong number of market assignments');
      }
    } on FunctionException catch (error) {
      if (error.status == 409) throw const MarketChanged();
      final details = error.details;
      return failed(switch (details is Map ? details['error'] : null) {
        'budget' => 'Das Anfragekontingent des KI-Dienstes ist erschöpft.',
        'provider_auth' => 'Die Anmeldung beim KI-Dienst ist fehlgeschlagen.',
        'timeout' => 'Der KI-Dienst hat nicht rechtzeitig geantwortet.',
        'invalid' => 'Der KI-Dienst hat eine ungültige Antwort geliefert.',
        'configuration' => 'Der KI-Dienst ist noch nicht eingerichtet.',
        'provider_request' => 'Der KI-Dienst hat die Sortieranfrage abgelehnt.',
        'backend' => 'Die Liste oder der Markt konnten nicht geladen werden.',
        _ when error.status == 413 => 'Liste oder Katalog sind zu groß.',
        _ when error.status == 400 => 'Die Sortieranfrage ist ungültig.',
        _ when error.status == 404 =>
          'Der Sortierdienst ist nicht eingerichtet.',
        _ when error.status == 401 || error.status == 403 =>
          'Zugriff verweigert.',
        _ => 'Der KI-Dienst ist derzeit nicht erreichbar.',
      });
    } on TimeoutException {
      return failed('Der KI-Dienst hat nicht rechtzeitig geantwortet.');
    } on FormatException {
      return failed('Der KI-Dienst hat eine ungültige Antwort geliefert.');
    } on Exception {
      return failed('Der KI-Dienst ist derzeit nicht erreichbar.');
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
      failure: null,
    );
  }
}
