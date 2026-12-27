import 'package:einkaufsliste/core/pdf_import/pdf_import.dart';
import 'package:einkaufsliste/presentation/recipes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class _MockPdfImportService extends Mock implements PdfImportService {}

GoRouter _routerWithHost(Widget host) => GoRouter(
      initialLocation: '/host',
      routes: [
        GoRoute(path: '/host', builder: (_, _) => host),
        GoRoute(
          path: '/lists/pdf-preview',
          builder: (_, _) => const Scaffold(body: Text('preview')),
        ),
      ],
    );

Widget _hostWith(_MockPdfImportService service, Widget host) => ProviderScope(
      overrides: [
        pdfImportServiceProvider.overrideWith((ref) async => service),
      ],
      child: MaterialApp.router(
        routerConfig: _routerWithHost(host),
      ),
    );

void main() {
  group('importPdf – no Zutaten header', () {
    testWidgets(
        'shows "Keine Zutaten gefunden" dialog when PDF has no Zutaten section',
        (tester) async {
      final service = _MockPdfImportService();
      when(() => service.readRecipe(any()))
          .thenThrow(const NoZutatenSectionException());
      final host = Builder(
        builder: (ctx) => TextButton(
          onPressed: () => importPdf(ctx, 'some/path/recipe.pdf'),
          child: const Text('import'),
        ),
      );

      await tester.pumpWidget(_hostWith(service, host));
      await tester.pumpAndSettle();

      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();

      expect(find.text('Keine Zutaten gefunden'), findsOneWidget);
    });

    testWidgets('does not navigate to preview when PDF has no Zutaten section',
        (tester) async {
      final service = _MockPdfImportService();
      when(() => service.readRecipe(any()))
          .thenThrow(const NoZutatenSectionException());
      final host = Builder(
        builder: (ctx) => TextButton(
          onPressed: () => importPdf(ctx, 'recipe.pdf'),
          child: const Text('import'),
        ),
      );

      await tester.pumpWidget(_hostWith(service, host));
      await tester.pumpAndSettle();

      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();

      expect(find.text('preview'), findsNothing);
    });
  });

  group('importPdf – no extractable text', () {
    testWidgets(
        'shows "PDF nicht lesbar" dialog when PDF throws PdfUnreadableException',
        (tester) async {
      final service = _MockPdfImportService();
      when(() => service.readRecipe(any()))
          .thenThrow(const PdfUnreadableException());
      final host = Builder(
        builder: (ctx) => TextButton(
          onPressed: () => importPdf(ctx, 'scanned.pdf'),
          child: const Text('import'),
        ),
      );

      await tester.pumpWidget(_hostWith(service, host));
      await tester.pumpAndSettle();

      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();

      expect(find.text('PDF nicht lesbar'), findsOneWidget);
    });

    testWidgets(
        'does not navigate to preview when PDF throws PdfUnreadableException',
        (tester) async {
      final service = _MockPdfImportService();
      when(() => service.readRecipe(any()))
          .thenThrow(const PdfUnreadableException());
      final host = Builder(
        builder: (ctx) => TextButton(
          onPressed: () => importPdf(ctx, 'scanned.pdf'),
          child: const Text('import'),
        ),
      );

      await tester.pumpWidget(_hostWith(service, host));
      await tester.pumpAndSettle();

      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();

      expect(find.text('preview'), findsNothing);
    });
  });

  group('importPdf – success', () {
    testWidgets('pushes the pdf-preview route with the resulting draft',
        (tester) async {
      final service = _MockPdfImportService();
      const draft = RecipeDraft(
        name: 'Bolognese',
        items: [ParsedItem(quantity: 1, name: 'Zwiebel')],
      );
      when(() => service.readRecipe(any())).thenAnswer((_) async => draft);
      final host = Builder(
        builder: (ctx) => TextButton(
          onPressed: () => importPdf(ctx, 'Bolognese.pdf'),
          child: const Text('import'),
        ),
      );

      await tester.pumpWidget(_hostWith(service, host));
      await tester.pumpAndSettle();

      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();

      expect(find.text('preview'), findsOneWidget);
    });
  });
}
