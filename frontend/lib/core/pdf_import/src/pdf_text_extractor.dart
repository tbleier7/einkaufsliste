// <module>
// Gets the text out of a PDF, one line per visual row, from a path or from
// bytes already in hand. Syncfusion and the layout geometry it takes to
// rebuild a row live in here, and a document the library will not open or
// that carries no text layer comes out as one named failure. Internal to the
// module — not exported by the barrel, called only by the service.
// </module>

import 'dart:io';

import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'pdf_import_exceptions.dart';

// <description>
// Gets the text out of a PDF, one line per visual row, from a path or from
// bytes already in hand. Syncfusion and the layout geometry it takes to
// rebuild a row live in here; a caller sees lines of text or a failure, and
// never a PDF type.
// </description>
/// Reads [filePath] from disk and delegates to [extractPdfLinesFromBytes].
Future<List<String>> extractPdfLines(String filePath) async {
  final bytes = await File(filePath).readAsBytes();
  return extractPdfLinesFromBytes(bytes);
}

/// Extracts one logical line per visual row from a PDF given its raw [bytes].
///
/// Uses Syncfusion's `extractTextLines()` layout geometry rather than splitting
/// the flat `extractText()` output on `\n` (which shatters a single ingredient
/// row into per-token fragments). Each [sf.TextLine] reported by the extractor
/// corresponds to one visual row; its `text` is the row reconstructed in
/// reading order. As a defensive fallback, any `TextLine` whose `text` is blank
/// is rebuilt from its `wordCollection`, ordered left-to-right by word bounds.
///
/// Throws [PdfUnreadableException] when the PDF has no extractable text layer
/// (e.g. a scanned-image PDF with no embedded text) or cannot be opened at
/// all (e.g. the bytes are not a PDF).
List<String> extractPdfLinesFromBytes(List<int> bytes) {
  final sf.PdfDocument document;
  try {
    document = sf.PdfDocument(inputBytes: bytes);
  } catch (_) {
    // Syncfusion's failure type for "these bytes are not a PDF it can open"
    // is undocumented (observed: an ArgumentError from its internal cross
    // -table reader) — caught broadly and translated to this module's own
    // failure, which is what a caller is entitled to rely on.
    throw const PdfUnreadableException();
  }
  try {
    final extractor = sf.PdfTextExtractor(document);
    final textLines = extractor.extractTextLines();
    final lines = textLines
        .map(_logicalLine)
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) throw const PdfUnreadableException();
    return lines;
  } finally {
    document.dispose();
  }
}

/// Reconstructs the logical text of a single visual row from [line].
///
/// Primary path: the extractor's own `text` for the line. Fallback (when that
/// is blank): join the line's words left-to-right by their horizontal bounds.
String _logicalLine(sf.TextLine line) {
  final text = line.text.trim();
  if (text.isNotEmpty) return text;

  final words = [...line.wordCollection]
    ..sort((a, b) => a.bounds.left.compareTo(b.bounds.left));
  return words.map((w) => w.text.trim()).where((w) => w.isNotEmpty).join(' ');
}
