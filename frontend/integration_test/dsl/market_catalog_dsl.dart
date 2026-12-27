import 'package:flutter_test/flutter_test.dart';

import '../drivers/market_catalog_driver.dart';

final _driver = MarketCatalogDriver();

Future<void> verifyTestCatalogAccess() => _driver.verifyAccess();

Future<void> openMarketCatalog(WidgetTester tester, {bool restart = false}) =>
    _driver.open(tester, restart: restart);

Future<void> addMarket(WidgetTester tester, String name) =>
    _driver.addMarket(tester, name);

Future<void> renameMarket(WidgetTester tester, String name, String newName) =>
    _driver.renameMarket(tester, name, newName);

Future<void> openMarket(WidgetTester tester, String name) =>
    _driver.openMarket(tester, name);

Future<void> saveCategory(
  WidgetTester tester, {
  String? existingName,
  required String name,
  String description = '',
  String examples = '',
}) => _driver.saveCategory(
  tester,
  existingName: existingName,
  name: name,
  description: description,
  examples: examples,
);

Future<void> expectCategory(
  WidgetTester tester,
  String name,
  String description,
  String examples,
) => _driver.expectCategory(tester, name, description, examples);

Future<void> moveCategoryAbove(
  WidgetTester tester,
  String lower,
  String upper,
) => _driver.moveAbove(tester, lower, upper);

Future<void> expectCategoryOrder(
  WidgetTester tester,
  String upper,
  String lower,
) => _driver.expectOrder(tester, upper, lower);

Future<void> deleteCategory(WidgetTester tester, String name) =>
    _driver.deleteCategory(tester, name);

Future<void> deleteMarket(WidgetTester tester, String name) =>
    _driver.deleteMarket(tester, name);

Future<void> cleanUpTestMarkets(Set<String> names) => _driver.cleanup(names);
