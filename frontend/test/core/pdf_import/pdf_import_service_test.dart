import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:einkaufsliste/core/item_repository.dart';
import 'package:einkaufsliste/core/list_repository.dart';
import 'package:einkaufsliste/core/pdf_import/pdf_import.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

class _MockListRepository extends Mock implements ListRepository {}

class _MockItemRepository extends Mock implements ItemRepository {}

ShoppingList _fakeList(String id, String name) => ShoppingList(
      id: id,
      name: name,
      ownerId: 'user-1',
      createdAt: DateTime(2024),
    );

void main() {
  group('PdfImportService.readRecipe', () {
    test('reads counts and strips recipe units from the synthetic fixture',
        () async {
      final service =
          PdfImportService(_MockListRepository(), _MockItemRepository());

      final draft = await service.readRecipe(
        'integration_test/fixtures/synthetic_quantities.pdf',
      );

      expect(draft.name, 'synthetic_quantities');
      final formatted =
          draft.items.map((i) => '${i.quantity}x${i.name}').toList();
      expect(formatted, [
        '2xKarotten',
        '1xReis',
        '1xBohnen',
        '1xOlivenöl',
        '1xZwiebel',
        '1xWasser',
        '1xSchnittlauch',
      ]);
    });

    test('keeps multi-word names together in the synthetic fragmented PDF',
        () async {
      final service =
          PdfImportService(_MockListRepository(), _MockItemRepository());
      final draft = await service.readRecipe(
        'integration_test/fixtures/synthetic_multiword.pdf',
      );

      expect(draft.items.map((item) => item.name), [
        'rote Paprika',
        'weiße Bohnen',
        'Reis aus dem Vorrat',
        'Zwiebel',
        'Wasser',
        'glatte Petersilie',
        'Öl zum Wenden',
        'mildes Currypulver',
        'Salz und Pfeffer',
        'knusprige Brotchips',
      ]);
    });

    test('throws NoZutatenSectionException for a PDF with no Zutaten section',
        () async {
      final doc = sf.PdfDocument();
      final page = doc.pages.add();
      page.graphics.drawString(
        'Kein Rezept hier.',
        sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 12),
      );
      final bytes = Uint8List.fromList(await doc.save());
      doc.dispose();

      final tempFile = File(
        '${Directory.systemTemp.path}/no_zutaten_${DateTime.now().microsecondsSinceEpoch}.pdf',
      );
      await tempFile.writeAsBytes(bytes);
      addTearDown(() => tempFile.delete());

      final service =
          PdfImportService(_MockListRepository(), _MockItemRepository());

      expect(
        () => service.readRecipe(tempFile.path),
        throwsA(isA<NoZutatenSectionException>()),
      );
    });

    test('throws PdfUnreadableException for bytes that are not a PDF',
        () async {
      final tempFile = File(
        '${Directory.systemTemp.path}/kaputt_${DateTime.now().microsecondsSinceEpoch}.pdf',
      );
      await tempFile.writeAsBytes(utf8.encode('kein PDF'));
      addTearDown(() => tempFile.delete());

      final service =
          PdfImportService(_MockListRepository(), _MockItemRepository());

      expect(
        () => service.readRecipe(tempFile.path),
        throwsA(isA<PdfUnreadableException>()),
      );
    });
  });

  group('PdfImportService.createRecipe', () {
    late _MockListRepository listRepo;
    late _MockItemRepository itemRepo;

    setUp(() {
      listRepo = _MockListRepository();
      itemRepo = _MockItemRepository();
      registerFallbackValue('');
    });

    test('creates the list as a recipe then adds every item in order',
        () async {
      final newList = _fakeList('list-99', 'Gnocchi');
      when(() => listRepo.createList(any(), isRecipe: any(named: 'isRecipe')))
          .thenAnswer((_) async => newList);
      when(() => itemRepo.addItem(any(), any(),
              quantity: any(named: 'quantity')))
          .thenAnswer((_) async {});

      final service = PdfImportService(listRepo, itemRepo);
      const draft = RecipeDraft(
        name: 'Gnocchi',
        items: [
          ParsedItem(quantity: 2, name: 'Zwiebeln'),
          ParsedItem(quantity: 1, name: 'Petersilie'),
        ],
      );

      final result = await service.createRecipe(draft);

      expect(result, newList);
      verify(() => listRepo.createList('Gnocchi', isRecipe: true)).called(1);
      verify(() => itemRepo.addItem('list-99', 'Zwiebeln', quantity: 2))
          .called(1);
      verify(() => itemRepo.addItem('list-99', 'Petersilie', quantity: 1))
          .called(1);
    });
  });
}
