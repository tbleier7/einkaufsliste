// <module>
// The drift check, and the reason the map tool exists: does the file a card
// points at still exist, are its symbols still declared, has it grown public
// API the map has never heard of, does a `calls` wire still correspond to
// something the caller mentions.
// </module>
//
// A hand-drawn architecture picture is wrong one commit after it is drawn, and
// nothing tells you. Every question below is one a machine can answer against
// the source, so the map can be wired into the same gate as the tests:
//
//   * does the file a card points at still exist
//   * are the symbols it names still declared there
//   * has the file grown a public declaration the map has never heard of
//   * does a `calls` wire still correspond to a symbol the caller mentions
//   * did the module gain a file that no card covers
//
// Every warning is silenceable *in the model* — `via: false`,
// `declares_complete: false` — so a false positive is recorded as a decision
// rather than nagging forever.
library;

import 'dart:io';

import 'model.dart';
import 'source.dart';

// <description>
// Names how badly a piece of drift breaks the map: an error means the map now
// describes code that is not there, a warning means the map may merely be
// behind and can be silenced by a decision in the model.
// </description>
enum Severity { error, warning }

// <description>
// One piece of drift the check noticed, reported to the author: how serious
// it is, which card, wire or module it belongs to, and what to do about it.
// </description>
class Finding {
  Finding(this.severity, this.scope, this.message);

  final Severity severity;
  final String scope;
  final String message;
}

const List<String> _generatedSuffixes = [
  '.g.dart',
  '.freezed.dart',
  '.mocks.dart',
  '.config.dart',
];

// <description>
// The drift check, and the reason the curated maps are worth keeping: asks of
// every card whether its file, its symbols and its wires are still there, and
// whether the module grew something the map has never heard of. Each complaint
// is silenceable in the model, so a false positive becomes a decision.
// </description>
List<Finding> verifyMap(CrcMap map, {required Directory packageRoot}) {
  final findings = <Finding>[];
  final factsCache = <String, FileFacts?>{};

  FileFacts? factsOf(String relativePath) => factsCache.putIfAbsent(
    relativePath,
    () => factsFor(File('${packageRoot.path}/$relativePath')),
  );

  // Several cards routinely share one file — an exception class next to the
  // function that throws it. Completeness is therefore a property of the file
  // across the whole map, not of a single card.
  final claimedBySource = <String, Set<String>>{};
  for (final card in map.cards) {
    final source = card.source;
    if (source == null) continue;
    final claimed = claimedBySource.putIfAbsent(source, () => <String>{})
      ..addAll(card.anchors);
    for (final declaration in card.declares) {
      claimed.addAll(declaration.symbols);
    }
  }

  // ---- cards ------------------------------------------------------------
  for (final card in map.cards) {
    final source = card.source;

    if (source == null) {
      if (card.origin == null && card.display == null) {
        findings.add(Finding(
          Severity.warning,
          'card ${card.id}',
          'has no source:, origin: or display: — nothing to check it against.',
        ));
      }
      continue;
    }

    final facts = factsOf(source);
    if (facts == null) {
      findings.add(Finding(
        Severity.error,
        'card ${card.id}',
        'source file is gone — $source',
      ));
      continue;
    }

    for (final anchor in card.anchors) {
      if (!facts.declares(anchor)) {
        findings.add(Finding(
          Severity.error,
          'card ${card.id}',
          'anchor "$anchor" is no longer declared in $source',
        ));
      }
    }

    for (final declaration in card.declares) {
      for (final symbol in declaration.symbols) {
        if (!facts.declares(symbol)) {
          findings.add(Finding(
            Severity.error,
            'card ${card.id}',
            'declares "${declaration.sig}" but $source has no "$symbol"',
          ));
        }
      }
    }

    if (card.declaresComplete) {
      final claimed = claimedBySource[source] ?? const <String>{};
      final missing = facts.publicTopLevel.difference(claimed).toList()..sort();
      for (final name in missing) {
        findings.add(Finding(
          Severity.warning,
          'card ${card.id}',
          '$source declares "$name", which the map does not mention '
          '(add it to declares:, or set declares_complete: false)',
        ));
      }
    }
  }

  // ---- edges ------------------------------------------------------------
  for (final edge in map.edges) {
    final from = map.cardById(edge.from);
    final to = map.cardById(edge.to);
    if (from == null || to == null) continue;

    final source = from.source;
    if (source == null) continue;
    final facts = factsOf(source);
    if (facts == null) continue;

    // `calls` carries a symbol the caller must mention. `throws`/`catches`
    // carry the exception type instead — the label there is the human reason,
    // not an identifier. `produces` is a modelling statement with no single
    // syntactic trace, so it is only checked when the model names a `via:`.
    String? wanted;
    if (edge.rel == 'calls' || edge.via != null) {
      wanted = edge.via;
    } else if (edge.rel == 'throws' || edge.rel == 'catches') {
      wanted = Edge.isIdentifier(to.name) ? to.name : null;
    }
    if (wanted == null) continue;

    if (!facts.identifiers.contains(wanted)) {
      findings.add(Finding(
        Severity.warning,
        'edge ${edge.from} -> ${edge.to}',
        '$source never mentions "$wanted" (fix the wire, or set via: false)',
      ));
    }
  }

  // ---- module coverage --------------------------------------------------
  if (map.module.isNotEmpty) {
    final mapped = map.cards
        .map((c) => c.source)
        .whereType<String>()
        .toSet();
    final patterns = map.module.map(_globToRegExp).toList();

    for (final path in _dartFilesUnder(packageRoot)) {
      if (_generatedSuffixes.any(path.endsWith)) continue;
      if (!patterns.any((p) => p.hasMatch(path))) continue;
      if (mapped.contains(path)) continue;
      findings.add(Finding(
        Severity.warning,
        'module',
        '$path is inside the module but no card covers it',
      ));
    }
  }

  return findings;
}

List<String> _dartFilesUnder(Directory root) {
  final rootPath = root.path.replaceAll(r'\', '/');
  final out = <String>[];
  for (final entity in root.listSync(recursive: true, followLinks: false)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final path = entity.path.replaceAll(r'\', '/');
    if (!path.startsWith(rootPath)) continue;
    final relative = path.substring(rootPath.length).replaceFirst(RegExp('^/'), '');
    if (relative.startsWith('.dart_tool/') || relative.startsWith('build/')) {
      continue;
    }
    out.add(relative);
  }
  out.sort();
  return out;
}

RegExp _globToRegExp(String glob) {
  final sb = StringBuffer('^');
  for (var i = 0; i < glob.length; i++) {
    final c = glob[i];
    if (c == '*') {
      if (i + 1 < glob.length && glob[i + 1] == '*') {
        sb.write('.*');
        i++;
        if (i + 1 < glob.length && glob[i + 1] == '/') i++;
      } else {
        sb.write('[^/]*');
      }
    } else if (c == '?') {
      sb.write('[^/]');
    } else {
      sb.write(RegExp.escape(c));
    }
  }
  sb.write(r'$');
  return RegExp(sb.toString());
}
