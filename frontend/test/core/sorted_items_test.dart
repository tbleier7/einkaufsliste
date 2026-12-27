import 'package:einkaufsliste/core/item_sort.dart';
import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:flutter_test/flutter_test.dart';

ShoppingItem _item({
  required String id,
  required String name,
  bool isChecked = false,
  int defaultOrder = 0,
  DateTime? createdAt,
}) =>
    ShoppingItem(
      id: id,
      listId: 'list1',
      name: name,
      isChecked: isChecked,
      addedBy: 'user1',
      defaultOrder: defaultOrder,
      createdAt: createdAt ?? DateTime(2024),
    );

void main() {
  group('sortItemsDefault', () {
    test('unchecked items appear before checked items', () {
      final items = [
        _item(id: '1', name: 'Milch', isChecked: true, defaultOrder: 1),
        _item(id: '2', name: 'Brot', isChecked: false, defaultOrder: 2),
        _item(id: '3', name: 'Butter', isChecked: false, defaultOrder: 3),
      ];

      final result = sortItemsDefault(items);

      expect(result[0].name, 'Brot');
      expect(result[1].name, 'Butter');
      expect(result[2].name, 'Milch');
    });

    test('within unchecked, sorts by defaultOrder ascending', () {
      final items = [
        _item(id: '1', name: 'C', defaultOrder: 30),
        _item(id: '2', name: 'A', defaultOrder: 10),
        _item(id: '3', name: 'B', defaultOrder: 20),
      ];

      final result = sortItemsDefault(items);

      expect(result.map((i) => i.name).toList(), ['A', 'B', 'C']);
    });

    test('within checked, sorts by defaultOrder ascending', () {
      final items = [
        _item(id: '1', name: 'C', isChecked: true, defaultOrder: 30),
        _item(id: '2', name: 'A', isChecked: true, defaultOrder: 10),
        _item(id: '3', name: 'B', isChecked: false, defaultOrder: 20),
      ];

      final result = sortItemsDefault(items);

      expect(result[0].name, 'B'); // unchecked first
      expect(result[1].name, 'A'); // checked, order 10
      expect(result[2].name, 'C'); // checked, order 30
    });

    test('ties on defaultOrder break by createdAt ascending', () {
      // Two items added in the same epoch-second share a defaultOrder
      // (item_repository stores seconds-since-epoch). The earlier-created
      // item must render first, regardless of incoming list order.
      final items = [
        _item(
          id: '1',
          name: 'Second',
          defaultOrder: 1700000000,
          createdAt: DateTime(2024, 1, 1, 12, 0, 0, 500),
        ),
        _item(
          id: '2',
          name: 'First',
          defaultOrder: 1700000000,
          createdAt: DateTime(2024, 1, 1, 12, 0, 0, 100),
        ),
      ];

      final result = sortItemsDefault(items);

      expect(result.map((i) => i.name).toList(), ['First', 'Second']);
    });

    test('empty list returns empty list', () {
      expect(sortItemsDefault([]), isEmpty);
    });

    test('single item list works', () {
      final items = [_item(id: '1', name: 'Salz', defaultOrder: 1)];
      final result = sortItemsDefault(items);
      expect(result.length, 1);
      expect(result.first.name, 'Salz');
    });
  });
}
