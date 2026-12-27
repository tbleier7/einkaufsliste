// <module>
// One thing to buy, as the app understands it, and the shape the `items` rows
// serialise to. Immutable, and the vocabulary every other layer of the item
// feature speaks in.
// </module>

import 'package:freezed_annotation/freezed_annotation.dart';

part 'shopping_item.freezed.dart';
part 'shopping_item.g.dart';

// <description>
// One thing to buy, as the app understands it: which list it belongs to, its
// name and quantity, whether it is checked off, who added it and where it
// sits in the manual order. Immutable, and the shape `items` rows serialise to.
// </description>
@freezed
abstract class ShoppingItem with _$ShoppingItem {
  const factory ShoppingItem({
    required String id,
    required String listId,
    required String name,
    required bool isChecked,
    required String addedBy,
    required int defaultOrder,
    required DateTime createdAt,
    @Default(1) int quantity,
  }) = _ShoppingItem;

  factory ShoppingItem.fromJson(Map<String, dynamic> json) =>
      _$ShoppingItemFromJson(json);
}
