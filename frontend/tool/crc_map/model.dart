// <module>
// The model behind a CRC module map — the judgement half. What a class is
// responsible for, which band it belongs in, which structural wart is worth
// arguing about, all read out of the map's `.crc.yaml`. Knows no HTML, and
// deliberately knows no line numbers.
// </module>
//
// A map splits in two. This file and the map's `.crc.yaml` hold what only a
// person can decide: what a class is responsible for, which band it belongs in,
// which structural wart is worth arguing about. `template.html` holds the half
// a machine can own: theme, layout, wire routing, drag, focus.
//
// Nothing in here knows any HTML. Nothing in `template.html` knows any Dart.
//
// Line numbers are deliberately *not* part of the model. A card names a source
// file and the symbols it is about; the renderer resolves those to lines at
// build time and `verify.dart` fails when a symbol is gone. A number written
// down by hand is wrong one commit later — a number derived from the code
// cannot be.
library;

import 'package:yaml/yaml.dart';

/// The vocabularies the template's CSS actually styles. Extending a map to a
/// fifth relation or a fourth band means editing `template.html` too, so these
/// are checked rather than passed through.
const Set<String> cardKinds = {'core', 'exception', 'ui', 'external'};
const Set<String> relations = {'calls', 'produces', 'throws', 'catches'};
const Set<String> bandLayers = {'presentation', 'domain', 'persistence'};

// <description>
// Carries one human-readable complaint about the `.crc.yaml` itself, naming
// the map, card or edge at fault so the author can find it. Knows nothing
// about the code the map describes.
// </description>
/// Anything wrong with the model file itself — as opposed to drift between the
/// model and the code, which is `verify.dart`'s business.
class ModelException implements Exception {
  ModelException(this.message);

  final String message;

  @override
  String toString() => message;
}

// <description>
// The extent of the drawing surface the cards are placed on, plus the origin
// the bands and cards are measured from. Holds the one fallback size a map
// gets when it declines to state its own.
// </description>
class Canvas {
  const Canvas({
    required this.w,
    required this.h,
    required this.originX,
    required this.originY,
  });

  final int w;
  final int h;
  final int originX;
  final int originY;

  static const Canvas fallback = Canvas(
    w: 4000,
    h: 2800,
    originX: 400,
    originY: 400,
  );

  factory Canvas.fromYaml(YamlMap m) => Canvas(
    w: _int(m, 'w', 'canvas'),
    h: _int(m, 'h', 'canvas'),
    originX: _int(m, 'origin_x', 'canvas'),
    originY: _int(m, 'origin_y', 'canvas'),
  );
}

// <description>
// One horizontal layer of the map — presentation, domain or persistence —
// knowing its labelled rectangle on the canvas. Refuses any layer the
// template has no styling for.
// </description>
class Band {
  const Band({
    required this.id,
    required this.label,
    required this.sub,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
  });

  final String id;
  final String label;
  final String sub;
  final int x;
  final int y;
  final int w;
  final int h;

  factory Band.fromYaml(YamlMap m) {
    final id = _str(m, 'id', 'band');
    if (!bandLayers.contains(id)) {
      throw ModelException(
        'band "$id": unknown layer. The template styles only '
        '${bandLayers.join(", ")}.',
      );
    }
    final at = _pair(m, 'at', 'band $id');
    final size = _pair(m, 'size', 'band $id');
    return Band(
      id: id,
      label: _str(m, 'label', 'band $id'),
      sub: _str(m, 'sub', 'band $id'),
      x: at.$1,
      y: at.$2,
      w: size.$1,
      h: size.$2,
    );
  }
}

// <description>
// One name in a card's Collaborators column, and whether it belongs to this
// module or is borrowed from outside — the distinction the template paints.
// </description>
class Collaborator {
  const Collaborator(this.name, {required this.own});

  /// `own: true` marks a type from this module rather than a borrowed one; the
  /// template renders those in the accent colour.
  final String name;
  final bool own;
}

// <description>
// One claim about a file's surface: the signature as shown, how deeply the
// module reaches it, and why. Owns the rule that turns a displayed signature
// into the bare identifiers the drift check hunts for.
// </description>
/// One entry in a card's **Declares** strip: what the file declares, and how
/// much of it this module actually reaches.
class Declaration {
  const Declaration({
    required this.sig,
    required this.use,
    required this.why,
    required this.symbols,
  });

  /// As shown — may carry an argument list, or several names joined by ` · `.
  final String sig;

  /// `entry` (called by the module), `uses` (reached indirectly), `none`
  /// (same file, other business).
  final String use;
  final String why;

  /// The bare identifiers picked out of [sig], for the drift check.
  final List<String> symbols;

  static const Set<String> uses = {'entry', 'uses', 'none'};

  factory Declaration.fromYaml(YamlMap m, String cardId) {
    final sig = _str(m, 'sig', 'card $cardId declares');
    final use = _str(m, 'use', 'card $cardId declares');
    if (!uses.contains(use)) {
      throw ModelException(
        'card "$cardId": declares.use "$use" must be one of ${uses.join(", ")}.',
      );
    }
    final explicit = m['symbols'];
    return Declaration(
      sig: sig,
      use: use,
      why: _str(m, 'why', 'card $cardId declares'),
      symbols: explicit is YamlList
          ? explicit.map((e) => '$e').toList()
          : symbolsOf(sig),
    );
  }

  /// `importPdfForPreview(context, path)` -> `[importPdfForPreview]`,
  /// `ListsScreen · ListTilesList` -> `[ListsScreen, ListTilesList]`.
  static List<String> symbolsOf(String sig) {
    final out = <String>[];
    for (final part in sig.split('·')) {
      final m = RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*').firstMatch(part.trim());
      if (m != null) out.add(m.group(0)!);
    }
    return out;
  }
}

// <description>
// One CRC card on the map: the class or library it is about, the
// responsibilities and collaborators claimed for it, its band and place on
// the canvas, and the source symbols the drift check must still find.
// </description>
class Card {
  Card({
    required this.id,
    required this.name,
    required this.badge,
    required this.kind,
    required this.band,
    required this.x,
    required this.y,
    required this.compact,
    required this.entry,
    required this.section,
    required this.role,
    required this.responsibilities,
    required this.collaborators,
    required this.declares,
    required this.declaresComplete,
    required this.note,
    required this.source,
    required this.origin,
    required this.anchors,
    required this.display,
  });

  final String id;

  /// Class name, or the file name for a Dart library card.
  final String name;

  /// The small grey word beside the name — `widget`, `package`, `library · 6
  /// declarations`.
  final String badge;
  final String kind;
  final String band;
  final int x;
  final int y;

  /// Compact cards carry a one-line [role] instead of the CRC columns.
  final bool compact;

  /// Draws the red ENTRY POINT arrow curving in from outside.
  final bool entry;

  /// Emits a divider comment above the card in the generated HTML — the
  /// reading order of the map, preserved for whoever opens the file.
  final String? section;

  final String? role;
  final List<String> responsibilities;
  final List<Collaborator> collaborators;
  final List<Declaration> declares;

  /// When true (the default wherever [declares] is given), the drift check
  /// fails if the file has grown a public top-level declaration the map has
  /// never heard of. This is the check that catches a module quietly growing.
  final bool declaresComplete;

  final String? note;

  /// Repo-relative path, e.g. `lib/features/lists/domain/pdf_item_parser.dart`.
  /// Absent for borrowed cards, which carry [origin] instead.
  final String? source;

  /// For borrowed types: `package:file_picker`, `dart:io`, …
  final String? origin;

  /// Symbols whose line numbers appear in the card's footer. Defaults to
  /// [name] when that is a Dart identifier (a class card); a library card with
  /// no anchors simply shows no line number.
  final List<String> anchors;

  /// Overrides the computed footer. Only needed where a map's footer text does
  /// not follow from `source_root` — an inconsistency worth seeing in the YAML.
  final String? display;

  bool get isLibraryCard => name.endsWith('.dart');

  factory Card.fromYaml(YamlMap m, Set<String> knownBands) {
    final id = _str(m, 'id', 'card');
    final kind = _str(m, 'kind', 'card $id');
    if (!cardKinds.contains(kind)) {
      throw ModelException(
        'card "$id": kind "$kind" must be one of ${cardKinds.join(", ")}.',
      );
    }
    final band = _str(m, 'band', 'card $id');
    if (!knownBands.contains(band)) {
      throw ModelException(
        'card "$id": band "$band" is not declared in bands:.',
      );
    }
    final at = _pair(m, 'at', 'card $id');
    final name = _str(m, 'name', 'card $id');

    final declares = (m['declares'] as YamlList? ?? YamlList())
        .map((e) => Declaration.fromYaml(e as YamlMap, id))
        .toList();

    final anchorsRaw = m['anchors'];
    final anchors = anchorsRaw is YamlList
        ? anchorsRaw.map((e) => '$e').toList()
        : (name.endsWith('.dart') ? const <String>[] : Declaration.symbolsOf(name));

    return Card(
      id: id,
      name: name,
      badge: _str(m, 'badge', 'card $id'),
      kind: kind,
      band: band,
      x: at.$1,
      y: at.$2,
      compact: m['compact'] == true,
      entry: m['entry'] == true,
      section: _optStr(m, 'section'),
      role: _optStr(m, 'role'),
      responsibilities: (m['responsibilities'] as YamlList? ?? YamlList())
          .map((e) => '$e')
          .toList(),
      collaborators: (m['collaborators'] as YamlList? ?? YamlList()).map((e) {
        if (e is YamlMap) {
          return Collaborator(_str(e, 'name', 'card $id'), own: e['own'] == true);
        }
        return Collaborator('$e', own: false);
      }).toList(),
      declares: declares,
      declaresComplete: m['declares_complete'] as bool? ?? declares.isNotEmpty,
      note: _optStr(m, 'note'),
      source: _optStr(m, 'source'),
      origin: _optStr(m, 'origin'),
      anchors: anchors,
      display: _optStr(m, 'display'),
    );
  }
}

// <description>
// One wire between two cards: which card reaches which, in what relation, and
// the prose shown along it. Decides which symbol — if any — the drift check
// should expect to find in the calling source.
// </description>
class Edge {
  const Edge({
    required this.from,
    required this.to,
    required this.rel,
    required this.label,
    required this.via,
  });

  final String from;
  final String to;
  final String rel;

  /// Free prose — `pickFiles`, `one per row`, `PDF nicht lesbar`.
  final String label;

  /// The symbol the drift check looks for in [from]'s source. Defaults to
  /// [label] when the label is a bare identifier and the relation is `calls`;
  /// `via: false` in the YAML opts an edge out entirely.
  final String? via;

  factory Edge.fromYaml(YamlMap m) {
    final rel = _str(m, 'rel', 'edge');
    if (!relations.contains(rel)) {
      throw ModelException(
        'edge: rel "$rel" must be one of ${relations.join(", ")}.',
      );
    }
    final label = _str(m, 'label', 'edge');
    final rawVia = m['via'];
    final String? via;
    if (rawVia == false) {
      via = null;
    } else if (rawVia is String) {
      via = rawVia;
    } else if (rel == 'calls' && isIdentifierPath(label)) {
      via = label.split('.').last;
    } else {
      via = null;
    }
    return Edge(
      from: _str(m, 'from', 'edge'),
      to: _str(m, 'to', 'edge'),
      rel: rel,
      label: label,
      via: via,
    );
  }

  /// A bare Dart name — `extractPdfLines`, `PdfNoTextException`.
  static bool isIdentifier(String s) =>
      RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$').hasMatch(s);

  /// That, or a dotted path of them — `context.push`.
  static bool isIdentifierPath(String s) =>
      RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*(\.[A-Za-z_$][A-Za-z0-9_$]*)*$')
          .hasMatch(s);
}

// <description>
// One headed block of the map's own commentary in the left rail. Holds prose
// verbatim and never inspects it — the argument a map makes about itself.
// </description>
/// A free-prose block in the left rail. Kept as raw HTML because these are
/// where a map explains itself, and that prose wants links and emphasis.
class RailSection {
  const RailSection({required this.heading, required this.html});

  final String heading;
  final List<String> html;
}

// <description>
// A whole module map, parsed: its bands, cards, edges and rail, plus where to
// write it and which files it claims to cover. Sole gatekeeper of the model
// file — every cross-reference is resolved and every violation raised here.
// </description>
class CrcMap {
  CrcMap({
    required this.key,
    required this.out,
    required this.sourceRoot,
    required this.title,
    required this.eyebrow,
    required this.heading,
    required this.intro,
    required this.canvas,
    required this.bands,
    required this.cards,
    required this.edges,
    required this.rail,
    required this.module,
  });

  /// Namespaces this map's localStorage keys, so two maps open in the same
  /// browser do not fight over card positions.
  final String key;

  /// Where to write the HTML, relative to the model file.
  final String out;

  /// Footer paths are shown relative to this, e.g. `lib/features/lists`.
  final String sourceRoot;

  final String title;
  final String eyebrow;
  final String heading;
  final String intro;
  final Canvas canvas;
  final List<Band> bands;
  final List<Card> cards;
  final List<Edge> edges;
  final List<RailSection> rail;

  /// Globs of the files this map claims to cover. Any matching file that is not
  /// some card's `source` is reported by `verify` as missing from the map.
  final List<String> module;

  Card? cardById(String id) {
    for (final c in cards) {
      if (c.id == id) return c;
    }
    return null;
  }

  factory CrcMap.parse(String yamlText) {
    final doc = loadYaml(yamlText);
    if (doc is! YamlMap) {
      throw ModelException('the model file must be a YAML mapping.');
    }

    final bands = (doc['bands'] as YamlList? ?? YamlList())
        .map((e) => Band.fromYaml(e as YamlMap))
        .toList();
    if (bands.isEmpty) throw ModelException('bands: must list at least one band.');
    final bandIds = bands.map((b) => b.id).toSet();

    final cards = (doc['cards'] as YamlList? ?? YamlList())
        .map((e) => Card.fromYaml(e as YamlMap, bandIds))
        .toList();
    if (cards.isEmpty) throw ModelException('cards: must list at least one card.');

    final seen = <String>{};
    for (final c in cards) {
      if (!seen.add(c.id)) {
        throw ModelException('card id "${c.id}" is used twice.');
      }
    }

    final edges = (doc['edges'] as YamlList? ?? YamlList())
        .map((e) => Edge.fromYaml(e as YamlMap))
        .toList();
    for (final e in edges) {
      for (final end in [e.from, e.to]) {
        if (!seen.contains(end)) {
          throw ModelException(
            'edge ${e.from} -> ${e.to}: "$end" is not a card id.',
          );
        }
      }
    }

    final rail = (doc['rail'] as YamlList? ?? YamlList()).map((e) {
      final m = e as YamlMap;
      return RailSection(
        heading: _str(m, 'heading', 'rail'),
        html: '${m['html'] ?? ''}'.split('\n'),
      );
    }).toList();

    final canvasRaw = doc['canvas'];

    return CrcMap(
      key: _str(doc, 'key', 'map'),
      out: _str(doc, 'out', 'map'),
      sourceRoot: _optStr(doc, 'source_root') ?? 'lib',
      title: _str(doc, 'title', 'map'),
      eyebrow: _str(doc, 'eyebrow', 'map'),
      heading: _str(doc, 'heading', 'map'),
      intro: _str(doc, 'intro', 'map'),
      canvas: canvasRaw is YamlMap ? Canvas.fromYaml(canvasRaw) : Canvas.fallback,
      bands: bands,
      cards: cards,
      edges: edges,
      rail: rail,
      module: (doc['module'] as YamlList? ?? YamlList())
          .map((e) => '$e')
          .toList(),
    );
  }
}

// ---------------------------------------------------------------- yaml helpers

String _str(YamlMap m, String key, String where) {
  final v = m[key];
  if (v == null) throw ModelException('$where: missing required key "$key".');
  return '$v';
}

String? _optStr(YamlMap m, String key) {
  final v = m[key];
  return v == null ? null : '$v';
}

int _int(YamlMap m, String key, String where) {
  final v = m[key];
  if (v is! int) throw ModelException('$where: "$key" must be an integer.');
  return v;
}

(int, int) _pair(YamlMap m, String key, String where) {
  final v = m[key];
  if (v is! YamlList || v.length != 2 || v[0] is! int || v[1] is! int) {
    throw ModelException('$where: "$key" must be a pair of integers, e.g. [40, 90].');
  }
  return (v[0] as int, v[1] as int);
}
