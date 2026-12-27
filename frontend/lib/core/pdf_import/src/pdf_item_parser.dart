// <module>
// Turns the lines of a recipe into parsed items. Every recipe convention this
// app knows — the German section headers, the unit vocabulary, what a
// quantity looks like — is in here and goes no further. Internal to the
// module — not exported by the barrel, called only by the service.
// </module>

import 'parsed_item.dart';
import 'pdf_import_exceptions.dart';

// <description>
// Turns the lines of a recipe into parsed items: cuts out the ingredient
// section, steps over the servings header, and reads a quantity and a name
// off each line. Every recipe convention this app knows — the German section
// headers, the unit vocabulary — is in here and goes no further.
// </description>
/// Extracts lines from the "Zutaten" section of a recipe PDF.
///
/// Returns lines between the first header starting with "Zutaten"
/// (case-insensitive, exclusive) and the first line starting with
/// "Zubereitung" (exclusive). Throws [NoZutatenSectionException] when no
/// Zutaten header is found.
///
/// When the recipe header `Zutaten für N Portionen|Personen` is split across
/// individual lines (e.g. `Zutaten`, `für`, `3.0`, `Portionen`), the look-ahead
/// also discards everything up to and including the `Portionen`/`Personen`
/// marker — bounded to the next [_headerLookahead] lines so a stray
/// `Portionen` deeper in the recipe cannot eat ingredients.
List<String> filterZutatenSection(List<String> lines) {
  final zutatenIndex = lines.indexWhere(
    (l) => l.trim().toLowerCase().startsWith('zutaten'),
  );
  if (zutatenIndex == -1) throw const NoZutatenSectionException();

  var startIndex = zutatenIndex + 1;

  final portionMarker = lines.indexWhere((l) {
    final lower = l.trim().toLowerCase();
    return lower == 'portionen' ||
        lower == 'personen' ||
        lower.endsWith(' portionen') ||
        lower.endsWith(' personen');
  }, startIndex);
  if (portionMarker != -1 && portionMarker < startIndex + _headerLookahead) {
    startIndex = portionMarker + 1;
  }

  final zubereitungIndex = lines.indexWhere(
    (l) => l.trim().toLowerCase().startsWith('zubereitung'),
    startIndex,
  );

  final endIndex =
      zubereitungIndex == -1 ? lines.length : zubereitungIndex;
  return lines.sublist(startIndex, endIndex);
}

const _headerLookahead = 6;

/// Recipe units recognised by the parser.
const _units = <String>{
  'EL', 'TL', 'g', 'kg', 'ml', 'l',
  'Becher', 'Pck.', 'Pkg.', 'Bund', 'Dose',
  'Scheibe', 'Scheiben', 'Msp.', 'Pr.',
};

bool _isKnownUnit(String s) => _units.contains(s.trim());

/// Parses [lines] (already trimmed, non-empty) into [ParsedItem]s.
///
/// AC3: a leading integer used as quantity; AC4/AC5: known recipe units (EL,
/// TL, g, kg, …) are stripped and quantity forced to 1; lines that contain
/// only a unit are dropped so they cannot leak into the preview.
List<ParsedItem> parsePdfLines(List<String> lines) => [
      for (final line in lines) ?_parseLine(line),
    ];

// Matches: <number> <unit> <name>  — quantity is discarded (forced to 1).
final _unitPrefix = RegExp(
  r'^(\d+)\s+(EL|TL|g|kg|ml|l|Becher|Pck\.|Pkg\.|Bund|Dose|Scheiben?|Msp\.|Pr\.)\s+(.+)$',
);

// Matches: <unit> <name>  — no leading number; unit stripped, qty forced to 1.
final _unitOnlyPrefix = RegExp(
  r'^(EL|TL|g|kg|ml|l|Becher|Pck\.|Pkg\.|Bund|Dose|Scheiben?|Msp\.|Pr\.)\s+(.+)$',
);

final _countPrefix = RegExp(r'^(\d+)\s+(.+)$');

ParsedItem? _parseLine(String line) {
  if (_isKnownUnit(line)) return null;
  final unitMatch = _unitPrefix.firstMatch(line);
  if (unitMatch != null) {
    return ParsedItem(quantity: 1, name: unitMatch.group(3)!);
  }
  final unitOnlyMatch = _unitOnlyPrefix.firstMatch(line);
  if (unitOnlyMatch != null) {
    return ParsedItem(quantity: 1, name: unitOnlyMatch.group(2)!);
  }
  final countMatch = _countPrefix.firstMatch(line);
  if (countMatch != null) {
    return ParsedItem(
      quantity: int.parse(countMatch.group(1)!),
      name: countMatch.group(2)!,
    );
  }
  return ParsedItem(quantity: 1, name: line);
}
