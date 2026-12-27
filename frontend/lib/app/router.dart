// <module>
// The app's whole navigation surface: every named route, the screen behind it,
// and how a path parameter or an extra becomes that screen's argument. One
// file knows every screen, so that no screen has to know another.
// </module>

import 'package:einkaufsliste/core/crashlytics_navigator_observer.dart';
import 'package:einkaufsliste/core/pdf_import/pdf_import.dart';
import 'package:einkaufsliste/presentation/items_screen.dart';
import 'package:einkaufsliste/presentation/lists_screen.dart';
import 'package:einkaufsliste/presentation/market_catalog_screen.dart';
import 'package:einkaufsliste/presentation/pdf_import_preview_screen.dart';
import 'package:einkaufsliste/presentation/recipes_screen.dart';
import 'package:einkaufsliste/presentation/settings_screen.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'router.g.dart';

// <description>
// The app's whole navigation surface in one place: every named route, the
// screen it builds, and how a path parameter or an extra becomes that screen's
// argument. Knows every screen; no screen knows it back.
// </description>
@Riverpod(keepAlive: true)
GoRouter router(Ref ref) {
  return GoRouter(
    initialLocation: '/lists',
    observers: [CrashlyticsNavigatorObserver()],
    routes: [
      GoRoute(
        path: '/settings',
        name: 'settings',
        builder: (_, _) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/markets',
        name: 'markets',
        builder: (_, _) => const MarketCatalogScreen(),
        routes: [
          GoRoute(
            path: ':marketId',
            name: 'marketCategories',
            builder: (_, state) => MarketCatalogScreen(
              marketId: state.pathParameters['marketId']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/recipes',
        name: 'recipes',
        builder: (_, _) => const RecipesScreen(),
      ),
      GoRoute(
        path: '/lists',
        name: 'lists',
        builder: (_, _) => const ListsScreen(),
        routes: [
          GoRoute(
            path: ':listId/items',
            name: 'items',
            builder: (_, state) => ItemsScreen(
              listId: state.pathParameters['listId']!,
              listName: state.extra as String?,
            ),
          ),
          GoRoute(
            path: 'pdf-preview',
            name: 'pdfPreview',
            builder: (_, state) {
              final draft = state.extra! as RecipeDraft;
              return PdfImportPreviewScreen(draft: draft);
            },
          ),
        ],
      ),
    ],
  );
}
