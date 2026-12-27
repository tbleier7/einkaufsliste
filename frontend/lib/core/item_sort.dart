// <module>
// The order items are read in: unchecked before checked, then the order they
// were added, with the server's timestamp breaking the ties a seconds-
// resolution position leaves behind. Pure domain — it sorts a list and touches
// nothing else.
// </module>

import 'package:einkaufsliste/core/shopping_item.dart';

// <description>
// The order items are read in: unchecked before checked, then the order they
// were added, with the server's timestamp breaking the ties a seconds-
// resolution position leaves behind. Pure — it sorts a list and touches
// nothing else.
// </description>
List<ShoppingItem> sortItemsDefault(List<ShoppingItem> items) {
  final sorted = [...items];
  sorted.sort((a, b) {
    if (a.isChecked != b.isChecked) return a.isChecked ? 1 : -1;
    final byOrder = a.defaultOrder.compareTo(b.defaultOrder);
    if (byOrder != 0) return byOrder;
    // defaultOrder is seconds-since-epoch (item_repository.dart), so two items
    // added within the same second collide. Break the tie by createdAt
    // (server-assigned, microsecond precision) so insertion order is stable
    // instead of dependent on the realtime stream's row order.
    return a.createdAt.compareTo(b.createdAt);
  });
  return sorted;
}
