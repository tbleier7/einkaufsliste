import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:einkaufsliste/core/pdf_import/pdf_import.dart';
import 'package:einkaufsliste/core/pdf_import/src/pdf_text_extractor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Creates a PDF containing [text] using Syncfusion.
Future<Uint8List> _pdfWith(String text) async {
  final doc = sf.PdfDocument();
  final page = doc.pages.add();
  page.graphics.drawString(
    text,
    sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 12),
  );
  final bytes = Uint8List.fromList(await doc.save());
  doc.dispose();
  return bytes;
}

/// Creates a PDF with one blank page and no drawn text.
Future<Uint8List> _emptyPdf() async {
  final doc = sf.PdfDocument();
  doc.pages.add();
  final bytes = Uint8List.fromList(await doc.save());
  doc.dispose();
  return bytes;
}

void main() {
  group('extractPdfLinesFromBytes', () {
    test('returns non-empty lines from a PDF with text', () async {
      final bytes = await _pdfWith('Zwiebeln\nKnoblauch\nTomaten');
      final lines = extractPdfLinesFromBytes(bytes);
      expect(lines, containsAll(['Zwiebeln', 'Knoblauch', 'Tomaten']));
    });

    test('throws PdfUnreadableException for a PDF with no text layer', () async {
      final bytes = await _emptyPdf();
      expect(
        () => extractPdfLinesFromBytes(bytes),
        throwsA(isA<PdfUnreadableException>()),
      );
    });

    test('throws PdfUnreadableException for bytes that are not a PDF', () {
      final bytes = utf8.encode('kein PDF');
      expect(
        () => extractPdfLinesFromBytes(bytes),
        throwsA(isA<PdfUnreadableException>()),
      );
    });

    test('filters out blank and whitespace-only lines', () async {
      final bytes = await _pdfWith('Zwiebeln\n\n   \nKnoblauch');
      final lines = extractPdfLinesFromBytes(bytes);
      expect(lines.length, 2);
      expect(lines, containsAll(['Zwiebeln', 'Knoblauch']));
    });

    test('trims leading and trailing whitespace from each line', () async {
      final bytes = await _pdfWith('  Petersilie  \n Salz ');
      final lines = extractPdfLinesFromBytes(bytes);
      expect(lines, containsAll(['Petersilie', 'Salz']));
    });

    test('geometry grouping reconstructs rows from fragmented text objects',
        () async {
      final bytes = await File(
        'integration_test/fixtures/synthetic_geometry.pdf',
      ).readAsBytes();

      final lines = extractPdfLinesFromBytes(bytes);

      // No element is a bare quantity integer on its own line — quantities
      // stay attached to their ingredient row.
      expect(
        lines.where((l) => RegExp(r'^\d+$').hasMatch(l)),
        isEmpty,
        reason: 'no element should be a bare integer line',
      );

      // No element is a bare known unit on its own line.
      const units = {
        'EL', 'TL', 'g', 'kg', 'ml', 'l',
        'Becher', 'Pck.', 'Pkg.', 'Bund', 'Dose',
        'Scheibe', 'Scheiben', 'Msp.', 'Pr.',
      };
      expect(
        lines.where(units.contains),
        isEmpty,
        reason: 'no element should be a bare unit line',
      );

      // The ingredient itself survives as part of a row.
      expect(
        lines.any((l) => l.contains('Salz und Pfeffer')),
        isTrue,
        reason: 'the multi-word ingredient must survive as one visual row',
      );

      // This fixture must retain the old flat-extraction failure mode.
      final document = sf.PdfDocument(inputBytes: bytes);
      try {
        final flat = sf.PdfTextExtractor(document).extractText();
        expect(flat, isNot(contains('Salz und Pfeffer')));
      } finally {
        document.dispose();
      }
    });
  });
}
