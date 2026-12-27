// <module>
// The CRC atlas command line: reads the flags, runs one scan, writes the page,
// and reports what it found — how many cards landed at each granularity and in
// each ring, which classes and files carry no description, and any dependency
// pointing away from the core, which `--gate` turns into a failed build.
// </module>
//
// The atlas is every described module and class in the package, on one canvas,
// wired by what the compiler says they actually do to each other.
//
// The sibling tool (`tool/crc_map.dart`) renders a *curated* map: a hand-written
// `.crc.yaml` holds the judgement about one module and the tool checks it has
// not drifted. This one holds no judgement at all. It reads the
// `// <description> … // </description>` comment above each class for the
// responsibility text, and derives every wire from the analyzer's resolved
// element model — so the atlas cannot disagree with the code, and a class only
// appears once someone has said what it is for.
//
// The two are complementary: the map argues, the atlas reports.
//
// The page is drawn at two granularities from the one scan. A module card is a
// whole file, described by the `// <module> … // </module>` comment at its
// head and carrying every wire the classes inside it draw to somewhere else;
// a class card is one class. The page opens on modules, because that is the
// altitude a stranger can read.
//
// A subfolder of `lib/core/` is a module in its own right and folds into one
// card at module grain: a black box named after the folder, described by the
// `<module>` comment of its barrel (`<folder>/<folder>.dart`), showing as its
// surface only what the files outside `src/` declare or export, and carrying
// every wire that crosses the folder's boundary — none of those inside it.
//
// Double-clicking that card opens the box. The folder is then its own small
// onion: the files under `src/` at the centre, the public face — the barrel
// and anything beside it — wrapping them, and on a slab underneath only the
// modules that reach across the boundary. A wire from outside lands on the
// face file the importer actually imports, the door it came through; one that
// imports something under `src/` directly lands there and is drawn red. Each
// opened folder is one more view in the page, reached by double-click rather
// than from the granularity switch.
//
// Cards are laid out as the onion the app is built on — two rings, one per
// folder: `lib/core/` at the centre, `lib/presentation/` (with the app shell
// in `lib/app/`) wrapping it. Because the wires are resolved rather than
// assumed, the atlas can check the one rule
// that makes an onion an onion: dependencies point inward. Any that do not are
// drawn in red, and `--gate` turns them into a build failure.
//
// The atlas can also draw a *proposal*: a `.proposal.yaml` naming the classes,
// files and wires a change would add, remove, move or reword. The page then
// shows the code and the change on one canvas — new in green, changed in
// blue, removed struck through — written to its own file, so the atlas of
// what is stays the atlas of what is. Nothing has to be implemented first.
//
// Usage:
//   dart run tool/crc_atlas.dart                    # write the atlas
//   dart run tool/crc_atlas.dart --out <file>       # write it elsewhere
//   dart run tool/crc_atlas.dart --gate             # CI: fail on a red wire
//   dart run tool/crc_atlas.dart --check            # CI: exit 1 if stale
//   dart run tool/crc_atlas.dart --gaps             # list what has no card
//   dart run tool/crc_atlas.dart --json             # emit the model, no HTML
//   dart run tool/crc_atlas.dart --include lib,tool # roots to scan
//   dart run tool/crc_atlas.dart --proposal <yaml>  # draw a proposed change
//
// Exit codes: 0 = wrote (or up to date), 1 = stale under --check or a red
// wire under --gate, 2 = broken invocation or a proposal that does not
// resolve against the code.
library;

import 'dart:io';

import 'crc_atlas/layout.dart';
import 'crc_atlas/model.dart';
import 'crc_atlas/proposal.dart';
import 'crc_atlas/render.dart';
import 'crc_atlas/scan.dart';

const String _defaultOut = '../docs/architecture/crc-atlas.html';
const String _proposalOutDir = '../docs/architecture';
const String _proposalSuffix = '.proposal.yaml';
const List<String> _defaultIncludes = ['lib', 'tool'];

const String _usage = '''
Usage:
  dart run tool/crc_atlas.dart [options]

  --out <file>       where to write the page (default: $_defaultOut;
                     with --proposal: $_proposalOutDir/crc-atlas--<name>.html)
  --include <dirs>   comma-separated roots to scan (default: lib,tool)
  --proposal <file>  lay a <name>$_proposalSuffix over the scan and draw both
  --check            do not write; exit 1 if the file on disk differs
  --gate             exit 1 if any dependency points away from the core
                     (with --proposal: after the proposal is applied)
  --json             print the scanned model as JSON instead of a page
  --gaps             list classes and files with no description, then exit
  --quiet            no progress output
''';

// <description>
// The atlas command line: reads the flags, runs a scan, writes the page, and
// reports what it found — how many cards landed at each granularity and in
// each ring, which carry no description, and any dependency pointing away from
// the core, which `--gate` turns into a failed build.
// </description>
Future<void> main(List<String> args) async {
  if (args.contains('--help') || args.contains('-h')) {
    stdout.write(_usage);
    exit(0);
  }

  final flags = <String>{};
  final options = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--out' || arg == '--include' || arg == '--proposal') {
      if (i + 1 >= args.length) {
        stderr.writeln('crc_atlas: $arg needs a value.');
        exit(2);
      }
      options[arg] = args[++i];
    } else if (arg.startsWith('--')) {
      flags.add(arg);
    } else {
      stderr
        ..writeln('crc_atlas: unexpected argument "$arg".\n')
        ..write(_usage);
      exit(2);
    }
  }

  final root = _packageRoot();
  if (root == null) {
    stderr.writeln('crc_atlas: run this from inside the Flutter package '
        '(no pubspec.yaml above ${Directory.current.path}).');
    exit(2);
  }

  final includes = (options['--include'] ?? _defaultIncludes.join(','))
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  final quiet = flags.contains('--quiet') || flags.contains('--json');

  if (!quiet) {
    stderr.writeln('crc_atlas: resolving ${includes.join(', ')} — '
        'this takes a moment, the whole package is type-checked.');
  }

  final stopwatch = Stopwatch()..start();
  // A proposal is read before the scan, so a broken file fails in a moment
  // rather than after twenty seconds of type-checking.
  final proposalPath = options['--proposal'];
  Proposal? proposal;
  if (proposalPath != null) {
    final file = File(proposalPath);
    if (!file.existsSync()) {
      stderr.writeln('crc_atlas: no such proposal — $proposalPath');
      exit(2);
    }
    try {
      proposal = Proposal.parse(
        file.readAsStringSync(),
        package: _packageName(root),
        source: _repoRelative(file, root),
      );
    } on ProposalException catch (e) {
      _reportProblems(proposalPath, e);
      exit(2);
    }
  }

  ScanResult scan;
  try {
    scan = await scanPackage(root, includes: includes);
  } on ScanException catch (e) {
    stderr.writeln('crc_atlas: ${e.message}');
    exit(2);
  }

  ProposalMeta? meta;
  ScanResult? before;
  if (proposal != null) {
    before = scan;
    try {
      scan = applyProposal(before, proposal);
    } on ProposalException catch (e) {
      _reportProblems(proposalPath!, e);
      exit(2);
    }
    meta = metaFor(proposal, before, scan);
  }

  final atlas = scan.toAtlas(proposal: meta);
  layoutAtlas(atlas);

  if (flags.contains('--gaps')) {
    if (atlas.undescribed.isEmpty) {
      stdout.writeln('crc_atlas: every class and file carries a '
          'CRC description.');
      exit(0);
    }
    stdout.writeln('crc_atlas: ${atlas.undescribed.length} without a CRC '
        'description comment — `<module>` is a file that never says what it '
        'is for (on a folder\'s barrel, the folder card that has nothing to '
        'say), `<functions>` a file whose top-level functions do not:');
    for (final gap in atlas.undescribed) {
      stdout.writeln('  $gap');
    }
    exit(0);
  }

  if (flags.contains('--json')) {
    stdout.writeln(atlas.toJsonString());
    exit(0);
  }

  final template = File('${root.path}/tool/crc_atlas/template.html');
  if (!template.existsSync()) {
    stderr.writeln('crc_atlas: template missing — ${template.path}');
    exit(2);
  }

  final html = renderAtlas(atlas, template: template);
  final target = File(
    options['--out'] ??
        (proposalPath == null
            ? '${root.path}/$_defaultOut'
            : '${root.path}/$_proposalOutDir/'
                'crc-atlas--${_proposalName(proposalPath)}.html'),
  );

  if (flags.contains('--check')) {
    final current = target.existsSync() ? target.readAsStringSync() : null;
    if (current == html) {
      stdout.writeln('crc_atlas: ${_short(target)} is up to date.');
      exit(0);
    }
    stderr.writeln('crc_atlas: ${_short(target)} is stale — '
        're-run `dart run tool/crc_atlas.dart`.');
    exit(1);
  }

  target.parent.createSync(recursive: true);
  target.writeAsStringSync(html);

  stdout.writeln(
    'crc_atlas: wrote ${_short(target)} — ${atlas.filesScanned} files '
    'in ${(stopwatch.elapsedMilliseconds / 1000).toStringAsFixed(1)}s.',
  );
  for (final view in atlas.views) {
    final under = view.bypasses.length;
    stdout.writeln('    ${view.label.padRight(12)} '
        '${view.cards.length} cards, ${view.links.length} wires'
        '${_deltaSummary(view)}'
        '${view.folder == null ? '' : ' (opened by double-click'
            '${under == 0 ? '' : '; !! ${_plural(under, 'wire')} from '
                'outside ${under == 1 ? 'reaches' : 'reach'} under src/'})'}');
  }
  if (meta != null && before != null) {
    final made =
        atlas.classes.violations.where((l) => l.st == ChangeStatus.added);
    stdout.writeln('  proposal "${meta.title}" from ${meta.source}: '
        '${_plural(meta.breachesBefore, 'red wire')} before, '
        '${meta.breachesAfter} after '
        '(heals ${atlas.classes.healed.length}, introduces ${made.length}).');
  }
  for (final ring in kRings) {
    final n = atlas.classes.inOnion.where((c) => c.ring == ring.n).length;
    final m = atlas.modules.inOnion.where((c) => c.ring == ring.n).length;
    stdout.writeln('    ring ${ring.n}  ${ring.label.padRight(22)} '
        '${m.toString().padLeft(3)} modules  ${n.toString().padLeft(3)} '
        'classes');
  }

  final violations = atlas.classes.violations;
  final breaches = violations.length;
  if (breaches == 0) {
    stdout.writeln('  ok  every dependency points inward.');
  } else {
    stdout.writeln('  !!  $breaches dependencies point away from the core:');
    final named = {for (final c in atlas.classes.cards) c.id: c.name};
    final shown = breaches > 12 ? violations.take(12) : violations;
    for (final v in shown) {
      stdout.writeln('        ring ${v.fromRing} -> ${v.toRing}  '
          '${named[v.from]} ${v.primary.label} ${named[v.to]}');
    }
  }
  if (atlas.undescribed.isNotEmpty) {
    stdout.writeln('  !   ${atlas.undescribed.length} classes and files have '
        'no description and were left off — `--gaps` lists them.');
  }
  exit(breaches > 0 && flags.contains('--gate') ? 1 : 0);
}

Directory? _packageRoot() {
  var dir = Directory.current;
  while (true) {
    if (File('${dir.path}/pubspec.yaml').existsSync()) return dir;
    final parent = dir.parent;
    if (parent.path == dir.path) return null;
    dir = parent;
  }
}

String _short(FileSystemEntity f) => f.path
    .replaceAll(r'\', '/')
    .replaceFirst('${Directory.current.path.replaceAll(r'\', '/')}/', '');

/// The pubspec `name:`, which every `package:` id starts with.
String _packageName(Directory root) {
  final pubspec = File('${root.path}/pubspec.yaml').readAsStringSync();
  final match = RegExp(r'^name:\s*(\S+)', multiLine: true).firstMatch(pubspec);
  if (match == null) {
    stderr.writeln('crc_atlas: pubspec.yaml has no `name:`.');
    exit(2);
  }
  return match.group(1)!;
}

/// `docs/architecture/proposals/x.proposal.yaml` — the path as the repository
/// knows it, for the page; the path as given when it lies elsewhere.
String _repoRelative(File file, Directory root) {
  String normal(String path) => Uri.file(path, windows: Platform.isWindows)
      .normalizePath()
      .toFilePath(windows: Platform.isWindows)
      .replaceAll(r'\', '/');
  final repo = '${normal(root.parent.absolute.path)}/';
  final absolute = normal(file.absolute.path);
  return absolute.startsWith(repo)
      ? absolute.substring(repo.length)
      : file.path.replaceAll(r'\', '/');
}

/// `x` for `…/x.proposal.yaml` — the name the rendered page is filed under.
String _proposalName(String path) {
  final base = path.replaceAll(r'\', '/').split('/').last;
  return base.endsWith(_proposalSuffix)
      ? base.substring(0, base.length - _proposalSuffix.length)
      : base.replaceFirst(RegExp(r'\.ya?ml$'), '');
}

void _reportProblems(String path, ProposalException e) {
  stderr.writeln('crc_atlas: $path does not resolve against the code — '
      '${_plural(e.problems.length, 'problem')}:');
  for (final p in e.problems) {
    stderr.writeln('    $p');
  }
}

String _plural(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

/// ` (+3 ~2 −1 cards, +5 −2 wires)` — empty when nothing is proposed.
String _deltaSummary(AtlasView view) {
  int cards(ChangeStatus s) => view.cards.where((c) => c.st == s).length;
  int wires(ChangeStatus s) => view.links.where((l) => l.st == s).length;
  final added = cards(ChangeStatus.added);
  final changed = cards(ChangeStatus.changed);
  final removed = cards(ChangeStatus.removed);
  final wAdded = wires(ChangeStatus.added);
  final wRemoved = wires(ChangeStatus.removed);
  if (added + changed + removed + wAdded + wRemoved == 0) return '';
  return ' (+$added ~$changed −$removed cards, +$wAdded −$wRemoved wires)';
}
