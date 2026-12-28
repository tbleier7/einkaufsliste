import 'package:flutter_test/flutter_test.dart';

import '../drivers/item_driver.dart';
import '../drivers/market_sort_driver.dart';

const _driver = MarketSortDriver();

Future<void> addCheckedMilk(String listId) =>
    ItemDriver.instance.addItemViaRepo(listId, 'Milch', quantity: 3, checked: true);

Future<void> addBakeryCategory(String market) => _driver.addCategory(market);

Future<void> seedSortableMarket(String name, {bool live = false}) =>
    _driver.seedMarket(name, live: live);

Future<void> openListForMarketSort(
  WidgetTester tester,
  String listId, {
  Future<void> Function()? duringAssignment,
  bool failAssignment = false,
  bool live = false,
}) => _driver.openList(
  tester,
  listId,
  beforeAssignment: duringAssignment ?? () async {},
  failAssignment: failAssignment,
  live: live,
);

Future<void> sortByMarket(WidgetTester tester, String market) =>
    _driver.chooseMarket(tester, market);

Future<void> cancelMarketSelection(WidgetTester tester) =>
    _driver.chooseMarket(tester, null);

Future<void> expectMarketSortNotice(WidgetTester tester, String message) =>
    _driver.expectNotice(tester, message);

Future<void> dismissMarketSortNotice(WidgetTester tester) =>
    _driver.dismissNotice(tester);

Future<void> renameMarketSortItem(String id, String name) =>
    ItemDriver.instance.renameItemViaRepo(id, name);
