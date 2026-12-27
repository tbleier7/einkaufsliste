// <module>
// Model to HTML: fills the slots template.html left behind and does nothing
// else. Prose is emitted raw rather than escaped, so a responsibility line can
// carry markup — the model file is an authoring artefact, not untrusted input.
// </module>
//
// Prose fields are emitted raw, not escaped: a responsibility line is meant to
// be able to say `<code>context.mounted</code>`. The model file is a local
// authoring artefact, not untrusted input.
library;

import 'dart:io';

import 'model.dart';
import 'source.dart';

// <description>
// Carries one rendered map out of the renderer: the finished HTML page plus
// the footers it could not resolve. Knows that a missing source or a dead
// anchor still renders — it only records the complaint, and leaves turning it
// into a failure to `verify`.
// </description>
class RenderResult {
  RenderResult({required this.html, required this.footerNotes});

  final String html;

  /// Footers the renderer could not compute — a card whose source is missing,
  /// or an anchor symbol that no longer exists. Rendering still succeeds (you
  /// get the path without a line number); `verify` is what turns these into a
  /// failure.
  final List<String> footerNotes;
}

// <description>
// Turns one curated map model into its page: cards, bands, wires and rail
// filled into the template, with each card's footer resolved to a real line in
// the source rather than a number someone wrote down. Records what it could
// not resolve instead of failing on it.
// </description>
RenderResult renderMap(
  CrcMap map, {
  required Directory packageRoot,
  required File template,
}) {
  final notes = <String>[];
  final factsCache = <String, FileFacts?>{};

  FileFacts? factsOf(String relativePath) => factsCache.putIfAbsent(
    relativePath,
    () => factsFor(File('${packageRoot.path}/$relativePath')),
  );

  String footerFor(Card card) {
    if (card.display != null) return card.display!;
    if (card.origin != null) return card.origin!;
    final source = card.source;
    if (source == null) {
      notes.add('card "${card.id}": no source:, origin: or display: to show.');
      return '';
    }

    final shown = _relativeTo(source, map.sourceRoot);
    if (card.anchors.isEmpty) return shown;

    final facts = factsOf(source);
    if (facts == null) {
      notes.add('card "${card.id}": source not found — $source');
      return shown;
    }

    final lines = <int>[];
    for (final anchor in card.anchors) {
      final line = facts.lineFor(anchor);
      if (line == null) {
        notes.add('card "${card.id}": anchor "$anchor" is not declared in $source');
      } else {
        lines.add(line);
      }
    }
    if (lines.isEmpty) return shown;
    return '$shown:${lines.join(", ")}';
  }

  final html = template
      .readAsStringSync()
      .replaceAll('{{TITLE}}', map.title)
      .replaceAll('{{EYEBROW}}', map.eyebrow)
      .replaceAll('{{HEADING}}', map.heading)
      .replaceAll('{{INTRO}}', map.intro)
      .replaceAll('{{RAIL_SECTIONS}}', _railSections(map))
      .replaceAll('{{CARDS}}', _cards(map, footerFor))
      .replaceAll('{{BASE_W}}', '${map.canvas.w}')
      .replaceAll('{{BASE_H}}', '${map.canvas.h}')
      .replaceAll('{{ORIGIN_X}}', '${map.canvas.originX}')
      .replaceAll('{{ORIGIN_Y}}', '${map.canvas.originY}')
      .replaceAll('{{KEY}}', map.key)
      .replaceAll('{{BANDS}}', _bands(map))
      .replaceAll('{{EDGES}}', _edges(map));

  return RenderResult(html: html, footerNotes: notes);
}

// ------------------------------------------------------------------ the cards

String _cards(CrcMap map, String Function(Card) footerFor) {
  final out = <String>[];
  for (final card in map.cards) {
    out.add('');
    if (card.section != null) {
      out.add('      <!-- ══════════ ${card.section} ══════════ -->');
      out.add('');
    }

    final attrs = StringBuffer()
      ..write('class="card${card.compact ? " compact" : ""}"')
      ..write(' data-id="${card.id}"')
      ..write(' data-kind="${card.kind}"')
      ..write(' data-layer="${card.band}"');
    if (card.entry) attrs.write(' data-entry');
    attrs.write(' data-x="${card.x}" data-y="${card.y}" tabindex="0"');

    out.add('      <article $attrs>');
    out.add(
      '        <header class="card-hd"><h3 class="cls">${card.name}</h3>'
      '<span class="kind">${card.badge}</span></header>',
    );

    if (card.role != null) {
      out.add('        <p class="role">${card.role}</p>');
    }

    if (card.responsibilities.isNotEmpty || card.collaborators.isNotEmpty) {
      out.add('        <div class="crc">');
      out.add('          <section class="col">');
      out.add('            <h4>Responsibilities</h4>');
      out.add('            <ul>');
      for (final r in card.responsibilities) {
        out.add('              <li>$r</li>');
      }
      out.add('            </ul>');
      out.add('          </section>');
      out.add('          <section class="col">');
      out.add('            <h4>Collaborators</h4>');
      out.add('            <ul>');
      for (final c in card.collaborators) {
        out.add('              <li${c.own ? ' class="own"' : ''}>${c.name}</li>');
      }
      out.add('            </ul>');
      out.add('          </section>');
      out.add('        </div>');
    }

    if (card.declares.isNotEmpty) {
      out.add('        <div class="members">');
      out.add('          <h4>Declares</h4>');
      out.add('          <ul>');
      for (final d in card.declares) {
        out.add(
          '            <li data-use="${d.use}"><span class="mk"></span>'
          '<span class="sig">${d.sig}<span class="why">${d.why}</span></span></li>',
        );
      }
      out.add('          </ul>');
      out.add('        </div>');
    }

    if (card.note != null) {
      out.add('        <p class="note">${card.note}</p>');
    }

    out.add('        <footer class="src">${footerFor(card)}</footer>');
    out.add('      </article>');
  }
  return out.join('\n');
}

// ------------------------------------------------------------------- the rail

String _railSections(CrcMap map) {
  final blocks = <String>[];
  for (final section in map.rail) {
    final body = [...section.html];
    while (body.isNotEmpty && body.first.trim().isEmpty) {
      body.removeAt(0);
    }
    while (body.isNotEmpty && body.last.trim().isEmpty) {
      body.removeLast();
    }

    final out = <String>[
      '      <section class="rail-sec">',
      '        <h2>${section.heading}</h2>',
      for (final line in body) line.trim().isEmpty ? '' : '        $line',
      '      </section>',
    ];
    blocks.add(out.join('\n'));
  }
  return blocks.join('\n\n');
}

// --------------------------------------------------------------------- the JS

String _bands(CrcMap map) {
  final rows = map.bands.map(
    (b) =>
        '    { layer: ${_js(b.id)}, label: ${_js(b.label)}, sub: ${_js(b.sub)}, '
        'x: ${b.x}, y: ${b.y}, w: ${b.w}, h: ${b.h} }',
  );
  return '[\n${rows.join(",\n")}\n  ]';
}

String _edges(CrcMap map) {
  // Column-aligned, because a wire list is read down a column far more often
  // than it is read across a row.
  // Width of the widest `"value",` token in a column. The gaps below are on
  // top of the single literal space in the row template.
  int widest(String Function(Edge) pick) => map.edges
      .map((e) => _js(pick(e)).length + 1)
      .fold(0, (a, b) => a > b ? a : b);

  final fromW = widest((e) => e.from) + 1;
  final toW = widest((e) => e.to) + 1;
  final relW = widest((e) => e.rel);

  final rows = map.edges.map((e) {
    final from = '${_js(e.from)},'.padRight(fromW);
    final to = '${_js(e.to)},'.padRight(toW);
    final rel = '${_js(e.rel)},'.padRight(relW);
    return '    { from: $from to: $to rel: $rel label: ${_js(e.label)} }';
  });
  return '[\n${rows.join(",\n")}\n  ]';
}

String _js(String s) =>
    '"${s.replaceAll(r"\", r"\\").replaceAll('"', r'\"')}"';

// ------------------------------------------------------------------- plumbing

String _relativeTo(String path, String root) {
  final normalisedRoot = root.endsWith('/') ? root : '$root/';
  return path.startsWith(normalisedRoot)
      ? path.substring(normalisedRoot.length)
      : path;
}
