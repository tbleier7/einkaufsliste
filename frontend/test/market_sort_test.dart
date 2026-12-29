import 'package:einkaufsliste/core/market_catalog/market_catalog.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

const fruit = MarketCategory(
  id: 'fruit',
  name: 'Obst',
  description: '',
  examples: '',
);
const chilled = MarketCategory(
  id: 'chilled',
  name: 'Kühlregal',
  description: 'Gekühlte Produkte',
  examples: 'Salami, Joghurt',
);

ShoppingItem item(String name, int order, {bool checked = false}) =>
    ShoppingItem(
      id: '$order',
      listId: 'list',
      name: name,
      isChecked: checked,
      addedBy: 'user',
      defaultOrder: order,
      createdAt: DateTime.utc(2026),
    );

void main() {
  final market = Market(
    id: 'market',
    name: 'Rewe',
    categories: [fruit, chilled],
  );
  final items = [
    item('Apfel', 2),
    item('Salami', 0),
    item('Batterien', 1),
    item('Joghurt', 3),
    item('Briefumschläge', 4),
    item('Milch', 5, checked: true),
    item('Apfel', 6),
  ];

  test('applies the selected category order with stable groups', () async {
    final sorter = MarketSorter((listId, selected, names) async {
      expect(listId, 'list');
      expect(selected, same(market));
      expect(names, [
        'Salami',
        'Batterien',
        'Apfel',
        'Joghurt',
        'Briefumschläge',
      ]);
      return ['chilled', null, 'fruit', 'chilled', 'unknown'];
    });

    final result = await sorter.sort('list', market, items);
    expect(result.orderedIds, ['2', '6', '0', '3', '1', '4', '5']);
    expect(result.unassignedIds, ['1', '4']);
    expect(result.failure, isNull);
  });

  test('keeps the existing order when assignments fail', () async {
    final sorter = MarketSorter(
      (_, _, _) async => throw const FormatException(),
    );
    final result = await sorter.sort('list', market, items);
    expect(result.orderedIds, ['0', '1', '2', '3', '4', '6', '5']);
    expect(result.unassignedIds, isEmpty);
    expect(result.failure, contains('ungültige Antwort'));
  });

  test(
    'omits the request for empty lists and markets without categories',
    () async {
      final sorter = MarketSorter(
        (_, _, _) async => fail('Unexpected assignment'),
      );
      final empty = await sorter.sort('list', market, []);
      expect(empty.orderedIds, isEmpty);
      final result = await sorter.sort(
        'list',
        Market(id: 'empty', name: 'Aldi', categories: []),
        items,
      );
      expect(result.orderedIds, ['0', '1', '2', '3', '4', '6', '5']);
      expect(result.unassignedIds, ['0', '1', '2', '3', '4', '6']);
      expect(result.failure, isNull);
    },
  );

  for (final (status, code, message) in [
    (429, 'budget', 'kontingent'),
    (502, 'provider_auth', 'Anmeldung'),
    (504, 'timeout', 'rechtzeitig'),
    (502, 'invalid', 'ungültige Antwort'),
    (503, 'configuration', 'eingerichtet'),
    (502, 'provider_request', 'abgelehnt'),
    (503, 'backend', 'geladen'),
  ]) {
    test('$code reports the cause and preserves all open items', () async {
      final sorter = MarketSorter(
        (_, _, _) async =>
            throw FunctionException(status: status, details: {'error': code}),
      );
      final result = await sorter.sort('list', market, items);
      expect(result.failure, contains(message));
      expect(result.orderedIds, ['0', '1', '2', '3', '4', '6', '5']);
      expect(result.unassignedIds, isEmpty);
    });
  }

  test(
    'no valid matches preserve the snapshot without a service error',
    () async {
      final sorter = MarketSorter(
        (_, _, names) async => List.filled(names.length, null),
      );
      final result = await sorter.sort('list', market, items);
      expect(result.failure, isNull);
      expect(result.unassignedIds, ['0', '1', '2', '3', '4', '6']);
      expect(result.orderedIds, ['0', '1', '2', '3', '4', '6', '5']);
    },
  );
}
