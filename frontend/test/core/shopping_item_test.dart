import 'package:einkaufsliste/core/shopping_item.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _minimalJson({int? quantity}) {
  final json = <String, dynamic>{
    'id': 'x',
    'list_id': 'l',
    'name': 'Milch',
    'is_checked': false,
    'added_by': 'u',
    'default_order': 0,
    'created_at': '2024-01-01T00:00:00.000Z',
  };
  if (quantity != null) {
    json['quantity'] = quantity;
  }
  return json;
}

void main() {
  group('ShoppingItem.fromJson', () {
    test('defaults quantity to 1 when field is absent', () {
      final item = ShoppingItem.fromJson(_minimalJson());
      expect(item.quantity, 1);
    });

    test('reads quantity correctly when present', () {
      final item = ShoppingItem.fromJson(_minimalJson(quantity: 5));
      expect(item.quantity, 5);
    });
  });
}
