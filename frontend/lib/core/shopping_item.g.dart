// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'shopping_item.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ShoppingItem _$ShoppingItemFromJson(Map<String, dynamic> json) =>
    _ShoppingItem(
      id: json['id'] as String,
      listId: json['list_id'] as String,
      name: json['name'] as String,
      isChecked: json['is_checked'] as bool,
      addedBy: json['added_by'] as String,
      defaultOrder: (json['default_order'] as num).toInt(),
      createdAt: DateTime.parse(json['created_at'] as String),
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
    );

Map<String, dynamic> _$ShoppingItemToJson(_ShoppingItem instance) =>
    <String, dynamic>{
      'id': instance.id,
      'list_id': instance.listId,
      'name': instance.name,
      'is_checked': instance.isChecked,
      'added_by': instance.addedBy,
      'default_order': instance.defaultOrder,
      'created_at': instance.createdAt.toIso8601String(),
      'quantity': instance.quantity,
    };
