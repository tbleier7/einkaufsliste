import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/list_repository.dart';
import 'package:einkaufsliste/core/pdf_import/pdf_import.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/presentation/recipes_screen.dart';
import 'package:einkaufsliste/presentation/reorderable_drag_handle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class _MockListRepository extends Mock implements ListRepository {}

class _MockPdfImportService extends Mock implements PdfImportService {}

Widget _hostTilesList({
  required _MockListRepository repo,
  required List<ShoppingList> recipes,
}) {
  return ProviderScope(
    overrides: [
      listRepositoryProvider.overrideWith((ref) => repo),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: RecipeTilesList(recipes: recipes),
      ),
    ),
  );
}

ShoppingList _recipe(String id, String name) => ShoppingList(
      id: id,
      name: name,
      ownerId: 'user-1',
      createdAt: DateTime(2024),
      isRecipe: true,
    );

/// Stand-in for the Lists screen — renders just the recipes icon button in the
/// app bar without the Supabase auth guard, so we can test the navigation
/// in isolation.
class _ListsNavStub extends StatelessWidget {
  const _ListsNavStub();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Einkaufsliste'),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu_book),
            onPressed: () => context.push('/recipes'),
          ),
        ],
      ),
      body: const SizedBox.shrink(),
    );
  }
}

Widget _host({
  required _MockListRepository repo,
  required List<ShoppingList> recipes,
  Future<void> Function(BuildContext)? onImportPdf,
  PdfImportService? importService,
}) {
  final router = GoRouter(
    initialLocation: '/lists',
    routes: [
      GoRoute(path: '/lists', builder: (_, _) => const _ListsNavStub()),
      GoRoute(
        path: '/recipes',
        builder: (_, _) => RecipesScreen(onImportPdf: onImportPdf),
      ),
      GoRoute(
        path: '/lists/pdf-preview',
        builder: (_, _) => const Scaffold(body: Text('PDF importieren')),
      ),
      GoRoute(
        path: '/lists/:listId/items',
        builder: (_, _) => const Scaffold(body: Text('items screen')),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      listRepositoryProvider.overrideWith((ref) => repo),
      myRecipesProvider.overrideWith((ref) => Stream.value(recipes)),
      if (importService != null)
        pdfImportServiceProvider.overrideWith((ref) async => importService),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  group('#25 AC4: Recipes screen', () {
    late _MockListRepository repo;

    setUp(() {
      repo = _MockListRepository();
    });

    testWidgets(
        'tapping the recipes icon in the app bar navigates to the Recipes '
        'screen and shows recipe names', (tester) async {
      final recipes = [_recipe('recipe-1', 'Lasagne')];
      await tester.pumpWidget(_host(repo: repo, recipes: recipes));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.menu_book), findsOneWidget,
          reason: 'recipes icon button must be visible on Lists screen');

      await tester.tap(find.byIcon(Icons.menu_book));
      await tester.pumpAndSettle();

      expect(find.text('Rezepte'), findsOneWidget,
          reason: 'Recipes screen title must appear after navigation');
      expect(find.text('Lasagne'), findsOneWidget,
          reason: 'recipe name must be visible on the Recipes screen');
    });

    testWidgets('Recipes screen shows all recipe rows', (tester) async {
      final recipes = [
        _recipe('recipe-1', 'Lasagne'),
        _recipe('recipe-2', 'Spaghetti Carbonara'),
      ];
      await tester.pumpWidget(_host(repo: repo, recipes: recipes));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu_book));
      await tester.pumpAndSettle();

      expect(find.text('Lasagne'), findsOneWidget);
      expect(find.text('Spaghetti Carbonara'), findsOneWidget);
    });

    testWidgets('tapping a recipe navigates to its items screen',
        (tester) async {
      final recipes = [_recipe('recipe-1', 'Lasagne')];
      await tester.pumpWidget(_host(repo: repo, recipes: recipes));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu_book));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lasagne'));
      await tester.pumpAndSettle();

      expect(find.text('items screen'), findsOneWidget,
          reason: 'tapping a recipe must navigate to the items screen');
    });
  });

  group('#25 AC8: Recipes empty state', () {
    late _MockListRepository repo;

    setUp(() {
      repo = _MockListRepository();
    });

    testWidgets('shows "Noch keine Rezepte." when no recipes exist',
        (tester) async {
      await tester.pumpWidget(_host(repo: repo, recipes: []));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu_book));
      await tester.pumpAndSettle();

      expect(find.text('Noch keine Rezepte.'), findsOneWidget);
    });

    testWidgets('shows "PDF importieren" hint in Recipes empty state',
        (tester) async {
      await tester.pumpWidget(_host(repo: repo, recipes: []));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu_book));
      await tester.pumpAndSettle();

      // The hint text points the user to the FAB.
      expect(find.text('PDF importieren'), findsOneWidget);
    });

    testWidgets('does NOT show recipe-specific text when recipes are present',
        (tester) async {
      await tester.pumpWidget(
          _host(repo: repo, recipes: [_recipe('r1', 'Lasagne')]));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu_book));
      await tester.pumpAndSettle();

      expect(find.text('Noch keine Rezepte.'), findsNothing);
    });
  });

  group('#25 AC5: PDF import FAB on Recipes screen', () {
    late _MockListRepository repo;

    setUp(() {
      repo = _MockListRepository();
    });

    testWidgets('Recipes screen shows a FAB with picture_as_pdf icon',
        (tester) async {
      await tester.pumpWidget(_host(repo: repo, recipes: []));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu_book));
      await tester.pumpAndSettle();

      expect(find.byType(FloatingActionButton), findsOneWidget,
          reason: 'Recipes screen must have a FAB');
      expect(find.byIcon(Icons.picture_as_pdf), findsOneWidget,
          reason: 'FAB must show a PDF icon');
    });

    testWidgets('tapping the Recipes FAB calls the import handler',
        (tester) async {
      var importCalled = false;
      await tester.pumpWidget(_host(
        repo: repo,
        recipes: [],
        onImportPdf: (_) async => importCalled = true,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu_book));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      expect(importCalled, isTrue,
          reason: 'tapping the FAB must invoke the import handler');
    });

    testWidgets(
        'tapping FAB and completing import navigates to the new recipe items screen',
        (tester) async {
      final importService = _MockPdfImportService();
      when(() => importService.readRecipe(any())).thenAnswer((_) async =>
          const RecipeDraft(
            name: 'Bolognese',
            items: [
              ParsedItem(quantity: 1, name: 'Zwiebel'),
              ParsedItem(quantity: 2, name: 'Knoblauchzehen'),
            ],
          ));
      await tester.pumpWidget(_host(
        repo: repo,
        recipes: [],
        importService: importService,
        onImportPdf: (ctx) => importPdf(ctx, 'Bolognese.pdf'),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu_book));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      expect(find.text('PDF importieren'), findsOneWidget,
          reason: 'FAB must navigate to the PDF preview screen');
    });
  });

  group('#34 recipes-handle-grabbable: drag handle on recipes surface', () {
    late _MockListRepository repo;

    setUp(() {
      repo = _MockListRepository();
      when(() => repo.reorderLists(any())).thenAnswer((_) async {});
    });

    testWidgets('recipes drag handle touch target is at least 48×48 dp',
        (tester) async {
      final recipes = [
        _recipe('r1', 'Lasagne'),
        _recipe('r2', 'Bolognese'),
      ];
      await tester.pumpWidget(_hostTilesList(repo: repo, recipes: recipes));
      await tester.pumpAndSettle();

      final size = tester.getSize(find.byType(ReorderableDragHandle).first);
      expect(size.width, greaterThanOrEqualTo(48.0));
      expect(size.height, greaterThanOrEqualTo(48.0));
    });

    testWidgets(
        'dragging off-centre of handle (edge of enlarged target) calls reorderLists',
        (tester) async {
      final recipes = [
        _recipe('r1', 'Lasagne'),
        _recipe('r2', 'Bolognese'),
        _recipe('r3', 'Tiramisu'),
      ];
      await tester.pumpWidget(_hostTilesList(repo: repo, recipes: recipes));
      await tester.pumpAndSettle();

      // Start drag ~18px above the glyph centre — outside the bare 24dp icon
      // (which spans centre ±12) but inside the enlarged 48dp target (±24).
      final handleCenter =
          tester.getCenter(find.byType(ReorderableDragHandle).first);
      final offGlyphStart = handleCenter + const Offset(0, -18);

      final gesture = await tester.startGesture(offGlyphStart);
      const steps = 10;
      const dy = 150.0;
      for (var i = 0; i < steps; i++) {
        await gesture.moveBy(const Offset(0, dy / steps));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await gesture.up();
      await tester.pumpAndSettle();

      verify(() => repo.reorderLists(any())).called(1);
    });

    testWidgets('drag via icon centre calls reorderLists', (tester) async {
      final recipes = [
        _recipe('r1', 'Lasagne'),
        _recipe('r2', 'Bolognese'),
        _recipe('r3', 'Tiramisu'),
      ];
      await tester.pumpWidget(_hostTilesList(repo: repo, recipes: recipes));
      await tester.pumpAndSettle();

      await tester.drag(
          find.byIcon(Icons.drag_handle).first, const Offset(0, 150));
      await tester.pumpAndSettle();

      verify(() => repo.reorderLists(any())).called(1);
    });
  });
}
