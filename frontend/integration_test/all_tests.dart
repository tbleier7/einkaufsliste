// Single entrypoint that runs every integration suite in ONE app session.
//
// `flutter test integration_test/` compiles and reinstalls the app once PER
// test file (~13 rebuilds per run). On the CI emulator those repeated Gradle
// spikes starve QEMU's threads until its watchdog trips ("detected a hanging
// thread ... No response for N ms") and the device drops — failing the job.
// Bundling every suite behind one entrypoint builds and installs the app
// exactly once, so CI is far faster and the emulator stays stable.
//
// Each file's main() is wrapped in its own group() so that file's setUpAll /
// tearDownAll / setUp / tearDown stay scoped to it. Called bare, every file's
// top-level lifecycle hooks would merge into one global scope and run for
// every test (e.g. one suite's tearDown firing against another's fixtures).
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'auth/sign_in_test.dart' as sign_in;
import 'items/add_item_test.dart' as add_item;
import 'items/change_quantity_test.dart' as change_quantity;
import 'items/check_uncheck_item_test.dart' as check_uncheck_item;
import 'items/import_recipe_into_list_test.dart' as import_recipe_into_list;
import 'items/rename_item_test.dart' as rename_item;
import 'items/reorder_items_test.dart' as reorder_items;
import 'items/reorder_swipe_coexist_test.dart' as reorder_swipe_coexist;
import 'items/search_items_test.dart' as search_items;
import 'items/swipe_delete_any_item_test.dart' as swipe_delete_any_item;
import 'items/undo_delete_item_test.dart' as undo_delete_item;
import 'lists/create_list_test.dart' as create_list;
import 'lists/delete_list_test.dart' as delete_list;
import 'lists/pdf_import_test.dart' as pdf_import;
import 'lists/recipes_navigation_test.dart' as recipes_navigation;
import 'lists/reorder_lists_test.dart' as reorder_lists;
import 'markets/market_catalog_test.dart' as market_catalog;
import 'markets/market_sort_test.dart' as market_sort;
import 'sentry/crashlytics_integration_test.dart' as crashlytics_integration;
import 'settings/settings_crashlytics_test.dart' as settings_crashlytics;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('auth/sign_in', sign_in.main);
  group('lists/create_list', create_list.main);
  group('lists/delete_list', delete_list.main);
  group('lists/recipes_navigation', recipes_navigation.main);
  group('lists/reorder_lists', reorder_lists.main);
  group('lists/pdf_import', pdf_import.main);
  group('items/add_item', add_item.main);
  group('items/change_quantity', change_quantity.main);
  group('items/check_uncheck_item', check_uncheck_item.main);
  group('items/rename_item', rename_item.main);
  group('items/reorder_items', reorder_items.main);
  group('items/swipe_delete_any_item', swipe_delete_any_item.main);
  group('items/undo_delete_item', undo_delete_item.main);
  group('items/reorder_swipe_coexist', reorder_swipe_coexist.main);
  group('items/search_items', search_items.main);
  group('items/import_recipe_into_list', import_recipe_into_list.main);
  group('monitoring/crashlytics', crashlytics_integration.main);
  group('settings/crashlytics', settings_crashlytics.main);
  group('markets/catalog', market_catalog.main);
  group('markets/sort', market_sort.main);
}
