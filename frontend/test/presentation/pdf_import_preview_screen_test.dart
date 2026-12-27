import 'package:einkaufsliste/core/auth_providers.dart';
import 'package:einkaufsliste/core/auth_repository.dart';
import 'package:einkaufsliste/core/item_providers.dart';
import 'package:einkaufsliste/core/item_repository.dart';
import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/list_repository.dart';
import 'package:einkaufsliste/core/pdf_import/pdf_import.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:einkaufsliste/presentation/pdf_import_preview_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class _MockListRepository extends Mock implements ListRepository {}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockItemRepository extends Mock implements ItemRepository {}

ShoppingList _fakeList(String id, String name) => ShoppingList(
      id: id,
      name: name,
      ownerId: 'user-1',
      createdAt: DateTime(2024),
    );

GoRouter _previewRouter(PdfImportPreviewScreen screen) => GoRouter(
      initialLocation: '/preview',
      routes: [
        GoRoute(path: '/preview', builder: (_, _) => screen),
        GoRoute(
          path: '/lists/:listId/items',
          builder: (_, _) => const Scaffold(body: Text('items screen')),
        ),
      ],
    );

/// Stand-in for the real ListsScreen — watches [myListsProvider] and renders
/// list names. The real ListsScreen has a Supabase auth guard that's awkward
/// to mock; this widget exercises the same provider so the regression test
/// covers the cross-screen refresh behavior.
class _ListsViewerForTest extends ConsumerWidget {
  const _ListsViewerForTest();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listsAsync = ref.watch(myListsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Listen')),
      body: listsAsync.when(
        data: (lists) => ListView(
          children: [for (final l in lists) ListTile(title: Text(l.name))],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Fehler: $e')),
      ),
    );
  }
}

Widget _hostWithRepos({
  required _MockListRepository listRepo,
  required _MockItemRepository itemRepo,
  required PdfImportPreviewScreen screen,
}) =>
    ProviderScope(
      overrides: [
        listRepositoryProvider.overrideWith((ref) => listRepo),
        itemRepositoryProvider.overrideWith((ref) async => itemRepo),
      ],
      child: MaterialApp.router(routerConfig: _previewRouter(screen)),
    );

/// Small local helper so 20+ call sites can keep passing `listName:`/`items:`
/// instead of constructing a `RecipeDraft` inline everywhere.
PdfImportPreviewScreen _screen({
  Key? key,
  required String listName,
  required List<ParsedItem> items,
}) =>
    PdfImportPreviewScreen(
      key: key,
      draft: RecipeDraft(name: listName, items: items),
    );

void main() {
  group('PdfImportPreviewScreen — #25 AC2: PDF import creates recipe row', () {
    late _MockListRepository listRepo;
    late _MockItemRepository itemRepo;

    setUp(() {
      listRepo = _MockListRepository();
      itemRepo = _MockItemRepository();
      registerFallbackValue('');
    });

    testWidgets(
        'tapping Erstellen calls createList with isRecipe: true so the new '
        'row lands on the Recipes screen, not the Lists screen',
        (tester) async {
      when(() =>
              listRepo.createList(any(), isRecipe: any(named: 'isRecipe')))
          .thenAnswer((_) async => _fakeList('list-99', 'Rezept'));
      when(() => itemRepo.addItem(any(), any(),
              quantity: any(named: 'quantity')))
          .thenAnswer((_) async {});

      final screen =
          _screen(listName: 'Rezept', items: []);
      await tester.pumpWidget(
          _hostWithRepos(listRepo: listRepo, itemRepo: itemRepo, screen: screen));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Erstellen'));
      await tester.pumpAndSettle();

      verify(() => listRepo.createList('Rezept', isRecipe: true)).called(1);
    });
  });

  group('PdfImportPreviewScreen – AC5: preview with filename and items', () {
    final items = [
      const ParsedItem(quantity: 2, name: 'Zwiebeln'),
      const ParsedItem(quantity: 1, name: 'Petersilie'),
      const ParsedItem(quantity: 1, name: 'Schmand'),
    ];

    testWidgets('shows the list name derived from PDF filename', (tester) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: _screen(
            listName: 'Lachs-Gnocchi',
            items: items,
          ),
        ),
      ));

      expect(find.text('Lachs-Gnocchi'), findsOneWidget);
    });

    testWidgets('shows all item names', (tester) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: _screen(
            listName: 'Lachs-Gnocchi',
            items: items,
          ),
        ),
      ));

      expect(find.text('Zwiebeln'), findsOneWidget);
      expect(find.text('Petersilie'), findsOneWidget);
      expect(find.text('Schmand'), findsOneWidget);
    });

    testWidgets('shows quantity for items with quantity > 1', (tester) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: _screen(
            listName: 'Rezept',
            items: [const ParsedItem(quantity: 3, name: 'Eier')],
          ),
        ),
      ));

      expect(find.textContaining('3'), findsWidgets);
    });

    testWidgets('empty item list renders without error', (tester) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: _screen(
            listName: 'Leer',
            items: const [],
          ),
        ),
      ));

      expect(find.text('Leer'), findsOneWidget);
    });
  });

  group('PdfImportPreviewScreen – AC8: confirm creates list and items', () {
    late _MockListRepository listRepo;
    late _MockItemRepository itemRepo;

    final items = [
      const ParsedItem(quantity: 2, name: 'Zwiebeln'),
      const ParsedItem(quantity: 1, name: 'Petersilie'),
    ];

    setUp(() {
      listRepo = _MockListRepository();
      itemRepo = _MockItemRepository();
      registerFallbackValue('');
    });

    testWidgets('shows Erstellen FAB', (tester) async {
      when(() => listRepo.createList(any(), isRecipe: any(named: 'isRecipe')))
          .thenAnswer((_) async => _fakeList('list-99', 'Rezept'));
      when(() => itemRepo.addItem(any(), any(),
              quantity: any(named: 'quantity')))
          .thenAnswer((_) async {});

      final screen =
          _screen(listName: 'Rezept', items: items);
      await tester.pumpWidget(
          _hostWithRepos(listRepo: listRepo, itemRepo: itemRepo, screen: screen));
      await tester.pumpAndSettle();

      expect(find.text('Erstellen'), findsOneWidget);
    });

    testWidgets('tapping Erstellen calls createList with list name',
        (tester) async {
      when(() => listRepo.createList(any(), isRecipe: any(named: 'isRecipe')))
          .thenAnswer((_) async => _fakeList('list-99', 'Rezept'));
      when(() => itemRepo.addItem(any(), any(),
              quantity: any(named: 'quantity')))
          .thenAnswer((_) async {});

      final screen =
          _screen(listName: 'Rezept', items: items);
      await tester.pumpWidget(
          _hostWithRepos(listRepo: listRepo, itemRepo: itemRepo, screen: screen));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Erstellen'));
      await tester.pumpAndSettle();

      verify(() => listRepo.createList('Rezept', isRecipe: true)).called(1);
    });

    testWidgets('tapping Erstellen calls addItem for each parsed item',
        (tester) async {
      when(() => listRepo.createList(any(), isRecipe: any(named: 'isRecipe')))
          .thenAnswer((_) async => _fakeList('list-99', 'Rezept'));
      when(() => itemRepo.addItem(any(), any(),
              quantity: any(named: 'quantity')))
          .thenAnswer((_) async {});

      final screen =
          _screen(listName: 'Rezept', items: items);
      await tester.pumpWidget(
          _hostWithRepos(listRepo: listRepo, itemRepo: itemRepo, screen: screen));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Erstellen'));
      await tester.pumpAndSettle();

      verify(() => itemRepo.addItem('list-99', 'Zwiebeln', quantity: 2))
          .called(1);
      verify(() => itemRepo.addItem('list-99', 'Petersilie', quantity: 1))
          .called(1);
    });

    testWidgets('navigates to items screen after success', (tester) async {
      when(() => listRepo.createList(any(), isRecipe: any(named: 'isRecipe')))
          .thenAnswer((_) async => _fakeList('list-99', 'Rezept'));
      when(() => itemRepo.addItem(any(), any(),
              quantity: any(named: 'quantity')))
          .thenAnswer((_) async {});

      final screen =
          _screen(listName: 'Rezept', items: items);
      await tester.pumpWidget(
          _hostWithRepos(listRepo: listRepo, itemRepo: itemRepo, screen: screen));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Erstellen'));
      await tester.pumpAndSettle();

      expect(find.text('items screen'), findsOneWidget);
    });

    testWidgets('shows snackbar when createList throws', (tester) async {
      when(() => listRepo.createList(any(), isRecipe: any(named: 'isRecipe')))
          .thenThrow(Exception('network error'));

      final screen =
          _screen(listName: 'Rezept', items: items);
      await tester.pumpWidget(
          _hostWithRepos(listRepo: listRepo, itemRepo: itemRepo, screen: screen));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Erstellen'));
      await tester.pumpAndSettle();

      expect(find.textContaining('nicht erstellt werden'), findsOneWidget);
    });
  });

  group('PdfImportPreviewScreen – AC7: edit or remove items', () {
    late _MockListRepository listRepo;
    late _MockItemRepository itemRepo;

    final items = [
      const ParsedItem(quantity: 2, name: 'Zwiebeln'),
      const ParsedItem(quantity: 1, name: 'Petersilie'),
      const ParsedItem(quantity: 1, name: 'Schmand'),
    ];

    setUp(() {
      listRepo = _MockListRepository();
      itemRepo = _MockItemRepository();
      registerFallbackValue('');
    });

    testWidgets('each item has a delete button', (tester) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: _screen(listName: 'Rezept', items: items),
        ),
      ));

      expect(find.byKey(const ValueKey('delete_item_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('delete_item_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('delete_item_2')), findsOneWidget);
    });

    testWidgets('tapping delete removes item from list view', (tester) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: _screen(listName: 'Rezept', items: items),
        ),
      ));

      expect(find.text('Schmand'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('delete_item_2')));
      await tester.pump();
      expect(find.text('Schmand'), findsNothing);
    });

    testWidgets('deleted item is not added on confirm', (tester) async {
      when(() => listRepo.createList(any(), isRecipe: any(named: 'isRecipe')))
          .thenAnswer((_) async => _fakeList('list-99', 'Rezept'));
      when(() => itemRepo.addItem(any(), any(),
              quantity: any(named: 'quantity')))
          .thenAnswer((_) async {});

      final screen = _screen(listName: 'Rezept', items: items);
      await tester.pumpWidget(
          _hostWithRepos(listRepo: listRepo, itemRepo: itemRepo, screen: screen));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('delete_item_2')));
      await tester.pump();

      await tester.tap(find.text('Erstellen'));
      await tester.pumpAndSettle();

      verifyNever(() =>
          itemRepo.addItem(any(), 'Schmand', quantity: any(named: 'quantity')));
      verify(() => itemRepo.addItem('list-99', 'Zwiebeln', quantity: 2))
          .called(1);
      verify(() => itemRepo.addItem('list-99', 'Petersilie', quantity: 1))
          .called(1);
    });

    testWidgets('each item has an edit button', (tester) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: _screen(listName: 'Rezept', items: items),
        ),
      ));

      expect(find.byKey(const ValueKey('edit_item_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('edit_item_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('edit_item_2')), findsOneWidget);
    });

    testWidgets('tapping edit opens dialog pre-filled with item name',
        (tester) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: _screen(listName: 'Rezept', items: items),
        ),
      ));

      await tester.tap(find.byKey(const ValueKey('edit_item_0')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('edit_item_name_field')), findsOneWidget);
      final nameField = tester.widget<TextField>(
          find.byKey(const ValueKey('edit_item_name_field')));
      expect(nameField.controller?.text, 'Zwiebeln');
    });

    testWidgets('saving edit updates item name in list', (tester) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: _screen(listName: 'Rezept', items: items),
        ),
      ));

      await tester.tap(find.byKey(const ValueKey('edit_item_0')));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const ValueKey('edit_item_name_field')), 'Lauch');
      await tester.tap(find.byKey(const ValueKey('save_edit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Lauch'), findsOneWidget);
      expect(find.text('Zwiebeln'), findsNothing);
    });

    testWidgets('edited item name is used on confirm', (tester) async {
      when(() => listRepo.createList(any(), isRecipe: any(named: 'isRecipe')))
          .thenAnswer((_) async => _fakeList('list-99', 'Rezept'));
      when(() => itemRepo.addItem(any(), any(),
              quantity: any(named: 'quantity')))
          .thenAnswer((_) async {});

      final screen = _screen(listName: 'Rezept', items: items);
      await tester.pumpWidget(
          _hostWithRepos(listRepo: listRepo, itemRepo: itemRepo, screen: screen));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('edit_item_0')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('edit_item_name_field')), 'Lauch');
      await tester.tap(find.byKey(const ValueKey('save_edit_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Erstellen'));
      await tester.pumpAndSettle();

      verify(() => itemRepo.addItem('list-99', 'Lauch', quantity: 2)).called(1);
      verifyNever(() =>
          itemRepo.addItem(any(), 'Zwiebeln', quantity: any(named: 'quantity')));
    });
  });

  group(
      'PdfImportPreviewScreen – #24 AC4: end-to-end import refresh '
      'on lists screen', () {
    late _MockListRepository listRepo;
    late _MockItemRepository itemRepo;

    final items = [
      const ParsedItem(quantity: 2, name: 'Zwiebeln'),
      const ParsedItem(quantity: 1, name: 'Petersilie'),
    ];

    setUp(() {
      listRepo = _MockListRepository();
      itemRepo = _MockItemRepository();
      registerFallbackValue('');
    });

    testWidgets(
        'after PDF import, navigating back to the lists screen shows '
        'the newly created list', (tester) async {
      final newList = _fakeList('list-99', 'Rezept');
      when(() => listRepo.createList(any(), isRecipe: any(named: 'isRecipe')))
          .thenAnswer((_) async => newList);
      when(() => itemRepo.addItem(any(), any(),
              quantity: any(named: 'quantity')))
          .thenAnswer((_) async {});

      // Reproduce the realtime regression: the first subscription (taken
      // before the import) does not see the new list. Only a fresh
      // subscription — i.e. after invalidation — yields it.
      var subscriptions = 0;
      when(() => listRepo.watchMyLists()).thenAnswer((_) {
        subscriptions++;
        return subscriptions == 1
            ? Stream<List<ShoppingList>>.value(const [])
            : Stream<List<ShoppingList>>.value([newList]);
      });

      final router = GoRouter(
        initialLocation: '/lists',
        routes: [
          GoRoute(
            path: '/lists',
            builder: (_, _) => const _ListsViewerForTest(),
            routes: [
              GoRoute(
                path: 'pdf-preview',
                builder: (_, state) {
                  final draft = state.extra! as RecipeDraft;
                  return PdfImportPreviewScreen(draft: draft);
                },
              ),
              GoRoute(
                path: ':listId/items',
                builder: (_, _) =>
                    const Scaffold(body: Text('items screen')),
              ),
            ],
          ),
        ],
      );

      final auth = _MockAuthRepository();
      when(() => auth.ensureSession()).thenAnswer((_) async {});
      await tester.pumpWidget(ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          listRepositoryProvider.overrideWith((ref) => listRepo),
          itemRepositoryProvider.overrideWith((ref) async => itemRepo),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Rezept'), findsNothing,
          reason: 'lists screen has no lists before import');

      router.push('/lists/pdf-preview',
          extra: RecipeDraft(name: 'Rezept', items: items));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Erstellen'));
      await tester.pumpAndSettle();

      expect(find.text('items screen'), findsOneWidget,
          reason: 'after confirm, navigates to items screen');

      // Simulate user pressing back to the lists screen.
      router.go('/lists');
      await tester.pumpAndSettle();

      expect(find.text('Rezept'), findsOneWidget,
          reason: 'lists screen should show the newly imported list');
    });
  });

  group('PdfImportPreviewScreen – #24 AC1: lists screen refreshes after import',
      () {
    late _MockListRepository listRepo;
    late _MockItemRepository itemRepo;

    final items = [
      const ParsedItem(quantity: 2, name: 'Zwiebeln'),
      const ParsedItem(quantity: 1, name: 'Petersilie'),
    ];

    setUp(() {
      listRepo = _MockListRepository();
      itemRepo = _MockItemRepository();
      registerFallbackValue('');
    });

    testWidgets(
        're-subscribes to myListsProvider after confirm so a stale realtime '
        'stream does not hide the newly created list', (tester) async {
      when(() => listRepo.createList(any(), isRecipe: any(named: 'isRecipe')))
          .thenAnswer((_) async => _fakeList('list-99', 'Rezept'));
      when(() => itemRepo.addItem(any(), any(),
              quantity: any(named: 'quantity')))
          .thenAnswer((_) async {});

      var watchCallCount = 0;
      when(() => listRepo.watchMyLists()).thenAnswer((_) {
        watchCallCount++;
        return Stream<List<ShoppingList>>.value(const []);
      });

      final auth = _MockAuthRepository();
      when(() => auth.ensureSession()).thenAnswer((_) async {});
      final container = ProviderContainer(overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        listRepositoryProvider.overrideWith((ref) => listRepo),
        itemRepositoryProvider.overrideWith((ref) async => itemRepo),
      ]);
      addTearDown(container.dispose);

      // Simulate the lists screen actively watching the provider.
      container.listen(myListsProvider, (_, _) {});
      await tester.pump();
      expect(watchCallCount, 1, reason: 'initial subscription');

      final screen =
          _screen(listName: 'Rezept', items: items);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: _previewRouter(screen)),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Erstellen'));
      await tester.pumpAndSettle();

      expect(
        watchCallCount,
        greaterThan(1),
        reason: 'myListsProvider should be invalidated after import so the '
            'lists screen re-fetches and shows the new list',
      );
    });
  });

  group(
      'PdfImportPreviewScreen – #24 AC3: imported items have correct '
      'names and quantities', () {
    late _MockListRepository listRepo;
    late _MockItemRepository itemRepo;

    setUp(() {
      listRepo = _MockListRepository();
      itemRepo = _MockItemRepository();
      registerFallbackValue('');
    });

    testWidgets(
        'every parsed item is added to the new list with the exact name '
        'and quantity it was parsed with — no items dropped, none altered',
        (tester) async {
      // A deliberately varied input: quantity == 1, quantity > 1, a higher
      // count, an umlaut, and a name containing whitespace + digits.
      final items = [
        const ParsedItem(quantity: 2, name: 'Zwiebeln'),
        const ParsedItem(quantity: 1, name: 'Petersilie'),
        const ParsedItem(quantity: 5, name: 'Eier'),
        const ParsedItem(quantity: 1, name: 'Käse'),
        const ParsedItem(quantity: 3, name: 'Schmand 250g'),
      ];

      when(() => listRepo.createList(any(), isRecipe: any(named: 'isRecipe')))
          .thenAnswer((_) async => _fakeList('list-77', 'Rezept'));
      when(() => itemRepo.addItem(any(), any(),
              quantity: any(named: 'quantity')))
          .thenAnswer((_) async {});

      final screen = _screen(listName: 'Rezept', items: items);
      await tester.pumpWidget(
          _hostWithRepos(listRepo: listRepo, itemRepo: itemRepo, screen: screen));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Erstellen'));
      await tester.pumpAndSettle();

      for (final item in items) {
        verify(() => itemRepo.addItem('list-77', item.name,
            quantity: item.quantity)).called(1);
      }

      // Nothing else was inserted into the new list — guards against silent
      // duplicates, dropped items, or a wrong-quantity write.
      verifyNoMoreInteractions(itemRepo);
    });
  });

  group('PdfImportPreviewScreen – AC6: edit list name', () {
    late _MockListRepository listRepo;
    late _MockItemRepository itemRepo;

    setUp(() {
      listRepo = _MockListRepository();
      itemRepo = _MockItemRepository();
      registerFallbackValue('');
    });

    testWidgets('shows an editable list name field pre-filled with filename',
        (tester) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: _screen(
            listName: 'Lachs-Gnocchi',
            items: const [],
          ),
        ),
      ));

      expect(find.byKey(const ValueKey('list_name_field')), findsOneWidget);
      expect(find.text('Lachs-Gnocchi'), findsOneWidget);
    });

    testWidgets('editing the list name and confirming creates list with new name',
        (tester) async {
      when(() => listRepo.createList(any(), isRecipe: any(named: 'isRecipe')))
          .thenAnswer((_) async => _fakeList('list-42', 'Freitagsrezept'));
      when(() => itemRepo.addItem(any(), any(),
              quantity: any(named: 'quantity')))
          .thenAnswer((_) async {});

      final screen =
          _screen(listName: 'Rezept', items: const []);
      await tester.pumpWidget(
          _hostWithRepos(listRepo: listRepo, itemRepo: itemRepo, screen: screen));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const ValueKey('list_name_field')), 'Freitagsrezept');
      await tester.tap(find.text('Erstellen'));
      await tester.pumpAndSettle();

      verify(() => listRepo.createList('Freitagsrezept', isRecipe: true)).called(1);
    });
  });
}
