// <module>
// CRC module maps — render one, and check it has not drifted from the code it
// describes. The command line for both halves: build a curated `.crc.yaml`
// into its page, or gate a build on the map still being true.
// </module>
//
// A CRC map is the draggable card canvas under docs/architecture/: one card per
// class, banded by layer, wired by labelled arrows. Until now those were
// hand-written HTML, which means two problems — only whoever drew it can
// redraw it, and it starts lying the moment the code moves.
//
// So the map is split. `docs/architecture/*.crc.yaml` holds the judgement
// (responsibilities, bands, the warts worth arguing about); `tool/crc_map/
// template.html` holds the mechanism (theme, layout, wire routing, drag);
// this tool joins them. Line numbers are never written down — they are
// resolved from the source at build time.
//
// Usage:
//   dart run tool/crc_map.dart build  ../docs/architecture/pdf-parsing.crc.yaml
//   dart run tool/crc_map.dart build  <model> --check   # CI: fail if stale
//   dart run tool/crc_map.dart verify <model>           # report drift
//   dart run tool/crc_map.dart verify <model> --gate    # exit 1 on drift
//
// Exit codes: 0 = clean, 1 = drift or stale output (only with --gate/--check),
// 2 = the model or the invocation is broken.
library;

import 'dart:io';

import 'crc_map/model.dart';
import 'crc_map/render.dart';
import 'crc_map/verify.dart';

const String _usage = '''
Usage:
  dart run tool/crc_map.dart build  <model.crc.yaml> [--out <file>] [--check]
  dart run tool/crc_map.dart verify <model.crc.yaml> [--gate]

  build   render the map to the `out:` named in the model
    --out    write somewhere else instead
    --check  do not write; exit 1 if the file on disk differs
  verify  check the model against the source it describes
    --gate   exit 1 when anything drifted
''';

// <description>
// The curated-map command line: builds one `.crc.yaml` model into its page, or
// checks that model against the code it claims to describe. Owns the exit
// codes CI reads — clean, drifted, or a broken invocation.
// </description>
void main(List<String> args) {
  if (args.isEmpty || args.contains('--help') || args.contains('-h')) {
    stdout.write(_usage);
    exit(args.isEmpty ? 2 : 0);
  }

  final command = args.first;
  final rest = args.skip(1).toList();
  final positional = <String>[];
  final flags = <String>{};
  String? outPath;
  for (var i = 0; i < rest.length; i++) {
    final arg = rest[i];
    if (arg == '--out') {
      if (i + 1 >= rest.length) {
        stderr.writeln('crc_map: --out needs a file path.');
        exit(2);
      }
      outPath = rest[++i];
    } else if (arg.startsWith('--')) {
      flags.add(arg);
    } else {
      positional.add(arg);
    }
  }

  if (positional.isEmpty) {
    stderr.writeln('crc_map: no model file given.\n');
    stderr.write(_usage);
    exit(2);
  }

  final modelFile = File(positional.first);
  if (!modelFile.existsSync()) {
    stderr.writeln('crc_map: no such model file — ${modelFile.path}');
    exit(2);
  }

  final root = _packageRoot();
  if (root == null) {
    stderr.writeln('crc_map: run this from inside the Flutter package '
        '(no pubspec.yaml found above ${Directory.current.path}).');
    exit(2);
  }

  final CrcMap map;
  try {
    map = CrcMap.parse(modelFile.readAsStringSync());
  } on ModelException catch (e) {
    stderr.writeln('crc_map: ${modelFile.path}\n  $e');
    exit(2);
  }

  switch (command) {
    case 'build':
      exit(_build(map, modelFile, root, flags, outPath));
    case 'verify':
      exit(_verify(map, root, gate: flags.contains('--gate')));
    default:
      stderr.writeln('crc_map: unknown command "$command".\n');
      stderr.write(_usage);
      exit(2);
  }
}

int _build(
  CrcMap map,
  File modelFile,
  Directory root,
  Set<String> flags,
  String? outPath,
) {
  final template = File('${root.path}/tool/crc_map/template.html');
  if (!template.existsSync()) {
    stderr.writeln('crc_map: template missing — ${template.path}');
    return 2;
  }

  final target = outPath != null
      ? File(outPath)
      : File('${modelFile.parent.path}/${map.out}');

  final result = renderMap(map, packageRoot: root, template: template);
  for (final note in result.footerNotes) {
    stderr.writeln('  ! $note');
  }

  if (flags.contains('--check')) {
    final current = target.existsSync() ? target.readAsStringSync() : null;
    if (current == result.html) {
      stdout.writeln('crc_map: ${_short(target)} is up to date.');
      return 0;
    }
    stderr.writeln(
      'crc_map: ${_short(target)} is stale — '
      're-run `dart run tool/crc_map.dart build ${_short(modelFile)}`.',
    );
    return 1;
  }

  target.parent.createSync(recursive: true);
  target.writeAsStringSync(result.html);
  stdout.writeln(
    'crc_map: wrote ${_short(target)} '
    '(${map.cards.length} cards, ${map.edges.length} wires).',
  );
  return 0;
}

int _verify(CrcMap map, Directory root, {required bool gate}) {
  final findings = verifyMap(map, packageRoot: root);
  if (findings.isEmpty) {
    stdout.writeln(
      'crc_map: ${map.cards.length} cards, ${map.edges.length} wires — '
      'no drift.',
    );
    return 0;
  }

  final errors = findings.where((f) => f.severity == Severity.error).toList();
  final warnings = findings.where((f) => f.severity == Severity.warning).toList();

  for (final group in [errors, warnings]) {
    for (final f in group) {
      final mark = f.severity == Severity.error ? 'DRIFT' : 'stale';
      stdout.writeln('  $mark  ${f.scope}: ${f.message}');
    }
  }
  stdout.writeln(
    '\ncrc_map: ${errors.length} broken, ${warnings.length} questionable.',
  );
  return gate ? 1 : 0;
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

String _short(FileSystemEntity f) =>
    f.path.replaceAll(r'\', '/').replaceFirst(
          '${Directory.current.path.replaceAll(r"\", "/")}/',
          '',
        );
