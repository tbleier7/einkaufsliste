// <module>
// One shared collection as the app knows it: who owns it, what it is called,
// where the user dragged it, and whether it acts as a recipe or a live
// shopping list. Immutable, and knows its own row shape.
// </module>

import 'package:freezed_annotation/freezed_annotation.dart';

part 'shopping_list.freezed.dart';
part 'shopping_list.g.dart';

// <description>
// One shared collection as the app knows it: who owns it, what it is called,
// where the user dragged it in the manual order, and whether it acts as a
// recipe or a live shopping list. Immutable, and knows its own row shape.
// </description>
@freezed
abstract class ShoppingList with _$ShoppingList {
  const factory ShoppingList({
    required String id,
    required String name,
    required String ownerId,
    required DateTime createdAt,
    @Default(0) int sortPosition,
    @Default(false) bool isRecipe,
  }) = _ShoppingList;

  factory ShoppingList.fromJson(Map<String, dynamic> json) =>
      _$ShoppingListFromJson(json);
}
