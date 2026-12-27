import 'package:einkaufsliste/core/pdf_import/pdf_import.dart';
import 'package:einkaufsliste/core/pdf_import/src/pdf_item_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('filterZutatenSection – extracts ingredient section', () {
    test('returns lines between Zutaten header and Zubereitung marker', () {
      final lines = [
        'Gnocchi mit Lachs',
        'Zutaten für 3.0 Portionen',
        '2 Zwiebeln',
        '100 g Lachs',
        '200 g Gnocchi',
        '1 TL Salz',
        '2 EL Öl',
        '1 Becher Sahne',
        '1 Prise Pfeffer',
        'Zubereitung',
        'Die Zwiebeln in Öl anbraten.',
      ];

      final result = filterZutatenSection(lines);

      expect(result.length, 7);
      expect(result, [
        '2 Zwiebeln',
        '100 g Lachs',
        '200 g Gnocchi',
        '1 TL Salz',
        '2 EL Öl',
        '1 Becher Sahne',
        '1 Prise Pfeffer',
      ]);
    });

    test('excludes the Zutaten header line itself', () {
      final lines = ['Zutaten', 'Salz', 'Pfeffer'];
      final result = filterZutatenSection(lines);
      expect(result, ['Salz', 'Pfeffer']);
      expect(result, isNot(contains('Zutaten')));
    });

    test('stops before Zubereitung and excludes preparation text', () {
      final lines = ['Zutaten', 'Salz', 'Zubereitung', 'Alles mischen.'];
      final result = filterZutatenSection(lines);
      expect(result, ['Salz']);
      expect(result, isNot(contains('Alles mischen.')));
    });

    test('case-insensitive match for Zutaten header', () {
      final lines = ['ZUTATEN FÜR 2 PERSONEN', 'Zucker', 'Mehl'];
      final result = filterZutatenSection(lines);
      expect(result, ['Zucker', 'Mehl']);
    });

    test('throws NoZutatenSectionException when no Zutaten header is found', () {
      expect(
        () => filterZutatenSection(['Salz', 'Pfeffer', 'Öl']),
        throwsA(isA<NoZutatenSectionException>()),
      );
    });

    test('returns lines until end when no Zubereitung marker is found', () {
      final lines = ['Zutaten', 'Salz', 'Pfeffer'];
      final result = filterZutatenSection(lines);
      expect(result, ['Salz', 'Pfeffer']);
    });

    test('returns empty list when Zutaten header is the last line', () {
      final lines = ['Zutaten'];
      final result = filterZutatenSection(lines);
      expect(result, isEmpty);
    });

    test('skips header fragments split across lines (für, 3.0, Portionen)', () {
      final lines = [
        'Zutaten',
        'für',
        '3.0',
        'Portionen',
        '2 Zwiebeln',
        '100 g Lachs',
      ];
      final result = filterZutatenSection(lines);
      expect(result, ['2 Zwiebeln', '100 g Lachs']);
    });

    test('skips header fragments ending with Personen', () {
      final lines = [
        'Zutaten',
        'für',
        '2',
        'Personen',
        '1 Apfel',
      ];
      final result = filterZutatenSection(lines);
      expect(result, ['1 Apfel']);
    });

    test('skips header fragments when Portionen is preceded by other words on a single line', () {
      final lines = [
        'Zutaten',
        'für 3.0 Portionen',
        '1 Apfel',
      ];
      final result = filterZutatenSection(lines);
      expect(result, ['1 Apfel']);
    });

    test('does not strip a stray Portionen line that appears far below the header', () {
      // Six ingredient lines after Zutaten — a "Portionen" appearing later
      // (beyond the look-ahead window) must NOT be treated as a header.
      final lines = [
        'Zutaten',
        '1 Apfel',
        '1 Birne',
        '1 Pfirsich',
        '1 Banane',
        '1 Kirsche',
        '1 Pflaume',
        'Portionen',
        '1 Erdbeere',
      ];
      final result = filterZutatenSection(lines);
      expect(result, contains('1 Apfel'));
      expect(result, contains('1 Erdbeere'));
    });
  });

  group('parsePdfLines – AC3: plain count prefix', () {
    test('line with integer prefix sets quantity and strips number', () {
      final items = parsePdfLines(['2 Zwiebeln']);
      expect(items.single.quantity, 2);
      expect(items.single.name, 'Zwiebeln');
    });

    test('line without number prefix gets quantity 1 and full name', () {
      final items = parsePdfLines(['Knoblauch']);
      expect(items.single.quantity, 1);
      expect(items.single.name, 'Knoblauch');
    });

    test('multi-digit quantity is parsed correctly', () {
      final items = parsePdfLines(['10 Tomaten']);
      expect(items.single.quantity, 10);
      expect(items.single.name, 'Tomaten');
    });

    test('quantity 1 prefix is treated as explicit count', () {
      final items = parsePdfLines(['1 Apfel']);
      expect(items.single.quantity, 1);
      expect(items.single.name, 'Apfel');
    });

    test('mixed list parses each line independently', () {
      final items = parsePdfLines(['3 Eier', 'Salz', '200 Mehl']);
      expect(items[0].quantity, 3);
      expect(items[0].name, 'Eier');
      expect(items[1].quantity, 1);
      expect(items[1].name, 'Salz');
      expect(items[2].quantity, 200);
      expect(items[2].name, 'Mehl');
    });

    test('line starting with number but no following text keeps full line as name', () {
      final items = parsePdfLines(['42']);
      expect(items.single.quantity, 1);
      expect(items.single.name, '42');
    });

    test('empty list returns empty list', () {
      expect(parsePdfLines([]), isEmpty);
    });
  });

  group('#23 AC6: Gnocchi mit Lachs PDF end-to-end produces exactly 7 items', () {
    test('full pipeline (filter + parse) on geometry-joined Gnocchi lines', () {
      // Geometry extraction now reconstructs one logical line per visual row,
      // so the pipeline receives already-joined lines: a title, the recipe
      // header on a single line, one ingredient per line, and a Zubereitung
      // trailer.
      final rawLines = [
        'Gnocchi mit Lachs',
        'Zutaten für 3.0 Portionen',
        '1 Pck. Gnocchi',
        '1 Zwiebel',
        '1 Pck. Lachsfilet',
        '1 Becher Sahne',
        '1 EL Schmand',
        '1 Pck. Frischkäse',
        '1 Bund Petersilie',
        'Zubereitung',
        'Die Zwiebeln in Öl anbraten.',
      ];

      final items = parsePdfLines(filterZutatenSection(rawLines));
      final formatted = items.map((i) => '${i.quantity}x${i.name}').toList();

      expect(formatted, [
        '1xGnocchi',
        '1xZwiebel',
        '1xLachsfilet',
        '1xSahne',
        '1xSchmand',
        '1xFrischkäse',
        '1xPetersilie',
      ]);
    });

    test('full pipeline produces no header fragments, bare numbers, or bare units', () {
      // Regression guard for the original bug — 1xPortionen, 1x1, 1xPck.
      final rawLines = [
        'Zutaten für 3.0 Portionen',
        '1 Pck. Gnocchi',
        '1 Zwiebel',
        'Zubereitung',
      ];

      final items = parsePdfLines(filterZutatenSection(rawLines));
      final names = items.map((i) => i.name).toList();

      expect(names, isNot(contains('Portionen')));
      expect(names, isNot(contains('Pck.')));
      expect(names, isNot(contains('1')));
      expect(names, isNot(contains('für')));
      expect(names, isNot(contains('3.0')));
    });
  });

  group('parsePdfLines – AC4: recipe units stripped, quantity forced to 1', () {
    test('TL unit line: qty 1, name is ingredient only', () {
      final items = parsePdfLines(['3 TL Petersilie']);
      expect(items.single.quantity, 1);
      expect(items.single.name, 'Petersilie');
    });

    test('EL unit line: qty 1, name is ingredient only', () {
      final items = parsePdfLines(['1 EL Schmand']);
      expect(items.single.quantity, 1);
      expect(items.single.name, 'Schmand');
    });

    test('#23 AC3: "2 EL Schmand" forces quantity to 1, not 2', () {
      // Literal example from issue #23 AC3 — when a known unit is present,
      // the leading number is discarded and quantity is forced to 1.
      final items = parsePdfLines(['2 EL Schmand']);
      expect(items.single.quantity, 1);
      expect(items.single.name, 'Schmand');
    });

    test('g unit line with large number: qty 1, name is ingredient only', () {
      final items = parsePdfLines(['200 g Mehl']);
      expect(items.single.quantity, 1);
      expect(items.single.name, 'Mehl');
    });

    test('Becher unit line: qty 1, name is ingredient only', () {
      final items = parsePdfLines(['2 Becher Sahne']);
      expect(items.single.quantity, 1);
      expect(items.single.name, 'Sahne');
    });

    test('Pck. unit line: qty 1, name is ingredient only', () {
      final items = parsePdfLines(['1 Pck. Vanillezucker']);
      expect(items.single.quantity, 1);
      expect(items.single.name, 'Vanillezucker');
    });

    test('ml unit line: qty 1, name is ingredient only', () {
      final items = parsePdfLines(['500 ml Milch']);
      expect(items.single.quantity, 1);
      expect(items.single.name, 'Milch');
    });

    test('plain count line without unit still uses count as quantity', () {
      final items = parsePdfLines(['2 Zwiebeln']);
      expect(items.single.quantity, 2);
      expect(items.single.name, 'Zwiebeln');
    });
  });

  group('#23 AC4: no unit → leading number is quantity, rest is name', () {
    test('literal example: "2 Zwiebeln" → 2xZwiebeln', () {
      final items = parsePdfLines(['2 Zwiebeln']);
      expect(items.single.quantity, 2);
      expect(items.single.name, 'Zwiebeln');
    });

    test('multi-digit quantity without unit is preserved', () {
      // Distinguishes AC4 (no unit → keep count) from AC3 (unit → force 1):
      // 200 here is a count of items, not a g/ml weight.
      final items = parsePdfLines(['200 Tomaten']);
      expect(items.single.quantity, 200);
      expect(items.single.name, 'Tomaten');
    });

    test('multi-word name after leading number is fully preserved', () {
      final items = parsePdfLines(['3 rote Paprika']);
      expect(items.single.quantity, 3);
      expect(items.single.name, 'rote Paprika');
    });

    test('qty + name without unit yields qty + name', () {
      // AC4 — geometry extraction reconstructs the row as one logical line;
      // the count must survive parsing.
      final items = parsePdfLines(['2 Zwiebeln']);
      expect(items.single.quantity, 2);
      expect(items.single.name, 'Zwiebeln');
    });
  });

  group('#23 AC5: units never appear in preview, regardless of input format', () {
    test('literal example: "1 Pck. Vanillezucker" → 1xVanillezucker', () {
      final items = parsePdfLines(['1 Pck. Vanillezucker']);
      expect(items.single.quantity, 1);
      expect(items.single.name, 'Vanillezucker');
      expect(items.single.name, isNot(contains('Pck.')));
    });

    test('qty + unit + name line strips the unit', () {
      // Geometry extraction reconstructs the row as one logical line; the
      // known unit must still be stripped and quantity forced to 1.
      final items = parsePdfLines(['1 Pck. Vanillezucker']);
      expect(items.single.quantity, 1);
      expect(items.single.name, 'Vanillezucker');
    });

    test('every known unit is stripped when prefixed with a quantity', () {
      // Each known unit + a name should produce only the name.
      const cases = <String, String>{
        '1 EL Foo': 'Foo',
        '1 TL Foo': 'Foo',
        '100 g Foo': 'Foo',
        '2 kg Foo': 'Foo',
        '500 ml Foo': 'Foo',
        '1 l Foo': 'Foo',
        '1 Becher Foo': 'Foo',
        '1 Pck. Foo': 'Foo',
        '1 Pkg. Foo': 'Foo',
        '1 Bund Foo': 'Foo',
        '1 Dose Foo': 'Foo',
        '1 Scheibe Foo': 'Foo',
        '2 Scheiben Foo': 'Foo',
        '1 Msp. Foo': 'Foo',
        '1 Pr. Foo': 'Foo',
      };
      for (final entry in cases.entries) {
        final items = parsePdfLines([entry.key]);
        expect(
          items.single.name,
          entry.value,
          reason: 'input "${entry.key}" should yield name "${entry.value}"',
        );
        expect(items.single.quantity, 1, reason: 'input "${entry.key}"');
      }
    });

    test('leading unit without a quantity is also stripped', () {
      // Defensive case: if the quantity token was lost during PDF extraction
      // and a line starts with just a unit, the unit must still not leak.
      final items = parsePdfLines(['Pck. Vanillezucker']);
      expect(items.single.name, 'Vanillezucker');
      expect(items.single.name, isNot(contains('Pck.')));
    });

    test('bare unit lines (no name) are filtered out, not turned into items', () {
      // Defensive case: if a unit token survives without a trailing name,
      // it must not appear as a list item like "1xPck.".
      final items = parsePdfLines(['Pck.']);
      expect(items, isEmpty);
    });

    test('mixed input with bare unit and real items: only real items survive', () {
      final items = parsePdfLines([
        '1 Pck. Gnocchi',
        'Pck.',
        '2 Zwiebeln',
      ]);
      expect(items.length, 2);
      expect(items[0].name, 'Gnocchi');
      expect(items[1].name, 'Zwiebeln');
    });
  });
}
