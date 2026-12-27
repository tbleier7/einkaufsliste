// Proposals are pure functions over a scan, so a five-card scan built by hand
// is enough to check every verb — no analyzer, no package resolution.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/crc_atlas/model.dart';
import '../../tool/crc_atlas/proposal.dart';

const package = 'app';

String idOf(String file, String name) =>
    'package:$package/${file.substring('lib/'.length)}#$name';

CrcCard card(
  String file,
  String name, {
  String kind = 'class',
  String badge = 'class',
  List<String> surface = const [],
  int line = 10,
}) =>
    CrcCard(
      id: idOf(file, name),
      name: name,
      kind: kind,
      badge: badge,
      ring: ringFor(file),
      feature: featureFor(file),
      file: file,
      line: line,
      description: 'What $name is for.',
      surface: surface,
      private: name.startsWith('_'),
    );

CrcLink wire(CrcCard a, CrcCard b, LinkKind kind) => CrcLink(
      from: a.id,
      to: b.id,
      kinds: {kind},
      fromRing: a.ring,
      toRing: b.ring,
    );

/// Two core cards in one file, a widget and its State in another, a third
/// widget alone — and one wire pointing the wrong way, so there is a breach
/// to heal.
ScanResult fixture() {
  final a = card('lib/core/a.dart', 'A', surface: ['run()']);
  final af = card('lib/core/a.dart', '<functions>',
      kind: 'library', badge: 'functions', surface: ['helper()'], line: 30);
  final s = card('lib/presentation/s.dart', 'S', badge: 'widget');
  final ss = card('lib/presentation/s.dart', '_SState',
      badge: 'widget state', line: 20)
    ..stateOf = s.id;
  final t = card('lib/presentation/t.dart', 'T', badge: 'widget');
  return ScanResult(
    classes: AtlasView(
      grain: Grain.klass,
      cards: [a, af, s, ss, t]..sort(compareCards),
      links: [
        wire(s, a, LinkKind.calls),
        wire(ss, a, LinkKind.holds),
        wire(t, s, LinkKind.calls),
        wire(a, ss, LinkKind.mentions),
      ],
    ),
    modules: {
      'lib/core/a.dart': ModuleDoc('The a module.'),
      'lib/presentation/s.dart': ModuleDoc('The s screen.'),
      'lib/presentation/t.dart': ModuleDoc('The t screen.'),
    },
    undescribed: const [],
    filesScanned: 3,
  );
}

Proposal parse(String body) => Proposal.parse(
      'title: T\nintro: I\n$body',
      package: package,
      source: 'test.proposal.yaml',
    );

ScanResult apply(String body, {ScanResult? scan}) =>
    applyProposal(scan ?? fixture(), parse(body));

List<String> problemsOf(void Function() run) {
  try {
    run();
  } on ProposalException catch (e) {
    return e.problems;
  }
  fail('expected a ProposalException');
}

CrcCard cardAt(ScanResult r, String file, String name) =>
    r.classes.cards.singleWhere((c) => c.id == idOf(file, name));

CrcLink? linkOf(AtlasView v, String from, String to) =>
    v.links.where((l) => l.from == from && l.to == to).firstOrNull;

void main() {
  group('parse', () {
    test('reads a minimal proposal', () {
      final p = parse('');
      expect(p.title, 'T');
      expect(p.intro, 'I');
      expect(p.files, isEmpty);
      expect(p.classes, isEmpty);
      expect(p.wires, isEmpty);
    });

    test('reads every verb', () {
      final p = parse('''
files:
  - add: lib/core/n.dart
    module: New file.
  - remove: lib/core/a.dart
  - rename: {from: lib/presentation/s.dart, to: lib/presentation/z.dart}
  - change: {file: lib/presentation/t.dart, module: Reworded.}
classes:
  - add: lib/core/n.dart#N
    kind: abstract
    badge: service
    super: implements Exception
    description: New class.
    surface: [go()]
  - remove: lib/core/a.dart#A
  - move: {class: lib/presentation/t.dart#T, to: lib/core/n.dart}
  - rename: {class: lib/core/n.dart#T, to: U}
  - change: {class: lib/core/n.dart#U, description: Reworded.}
wires:
  - add: {from: lib/core/n.dart#N, to: lib/core/n.dart#U, kind: holds}
  - remove: {from: lib/presentation/s.dart#S, to: lib/core/a.dart#A}
  - add: {from: lib/presentation/s.dart, to: lib/core/n.dart}
''');
      expect(p.files.map((d) => d.verb),
          [Verb.add, Verb.remove, Verb.rename, Verb.change]);
      expect(p.files[2].to, 'lib/presentation/z.dart');
      expect(p.classes.map((d) => d.verb),
          [Verb.add, Verb.remove, Verb.move, Verb.rename, Verb.change]);
      expect(p.classes.first.kind, 'abstract');
      expect(p.classes.first.surface, ['go()']);
      expect(p.classes[2].to, 'lib/core/n.dart');
      expect(p.classes[3].to, 'U');
      expect(p.wires.map((w) => w.remove), [false, true, false]);
      expect(p.wires.first.kind, LinkKind.holds);
      expect(p.wires.last.kind, LinkKind.calls, reason: 'kind defaults');
      expect(p.wires.last.from.isModule, isTrue);
    });

    test('reports every problem at once', () {
      final problems = problemsOf(() => parse('''
files:
  - add: lib/core/n.dart
    remove: lib/core/a.dart
    module: x
  - add: tool/x.dart
    module: x
classes:
  - add: lib/core/a.dart#9Nope
    description: x
  - add: lib/core/a.dart#B
    kind: struct
    description: x
  - add: lib/core/a.dart#<functions>
    kind: class
    description: x
  - change: {class: lib/core/a.dart#A}
wires:
  - add: {from: lib/core/a.dart#A, to: lib/core/a.dart, kind: calls}
  - add: {from: lib/core/a.dart#A, to: lib/core/a.dart#B, kind: pokes}
'''));
      expect(problems, hasLength(8));
      expect(problems[0], contains('exactly one of'));
      expect(problems[1], contains('not an address'));
      expect(problems[2], contains('not an address'));
      expect(problems[3], contains('kind "struct"'));
      expect(problems[4], contains('does not apply'));
      expect(problems[5], contains('nothing to change'));
      expect(problems[6], contains('same grain'));
      expect(problems[7], contains('kind "pokes"'));
    });

    test('requires title and intro', () {
      final problems = problemsOf(() => Proposal.parse('files: []',
          package: package, source: 's'));
      expect(problems, hasLength(2));
    });
  });

  group('classes', () {
    test('add', () {
      final r = apply('''
classes:
  - add: lib/core/a.dart#FooRepository
    description: Fetches foos.
    surface: [all()]
  - add: lib/core/a.dart#_Hidden
    description: Private helper.
''');
      final repo = cardAt(r, 'lib/core/a.dart', 'FooRepository');
      expect(repo.st, ChangeStatus.added);
      expect(repo.badge, 'repository');
      expect(repo.line, kProposedLine);
      expect(repo.ring, 0);
      expect(repo.surface, ['all()']);
      expect(repo.toJson().containsKey('line'), isFalse);
      expect(repo.toJson()['st'], 'added');

      final hidden = cardAt(r, 'lib/core/a.dart', '_Hidden');
      expect(hidden.private, isTrue);
      expect(hidden.line, kProposedLine + 1);

      // Added cards sort after the file's real members, in proposal order.
      final ids = r.classes.cards
          .where((c) => c.file == 'lib/core/a.dart')
          .map((c) => c.name)
          .toList();
      expect(ids, ['A', '<functions>', 'FooRepository', '_Hidden']);
    });

    test('add into an unknown file fails; into an added file works', () {
      expect(
        problemsOf(() => apply('''
classes:
  - add: lib/core/nowhere.dart#X
    description: x
''')).single,
        contains('neither in the scan nor added'),
      );

      final r = apply('''
files:
  - add: lib/core/n.dart
    module: New.
classes:
  - add: lib/core/n.dart#X
    description: x
''');
      expect(cardAt(r, 'lib/core/n.dart', 'X').st, ChangeStatus.added);
      final modules = r.toAtlas().modules;
      final n = modules.cards.singleWhere((c) => c.file == 'lib/core/n.dart');
      expect(n.st, ChangeStatus.added);
      expect(n.was, isNull);
      expect(n.surface, ['X']);
    });

    test('remove marks the card and its wires, and heals the breach', () {
      final before = fixture();
      expect(before.classes.violations, hasLength(1));

      final r = apply('''
classes:
  - remove: lib/presentation/s.dart#_SState
''');
      final ss = cardAt(r, 'lib/presentation/s.dart', '_SState');
      expect(ss.st, ChangeStatus.removed);
      expect(ss.toJson()['line'], 20, reason: 'a removed card keeps its slot');
      final a = idOf('lib/core/a.dart', 'A');
      expect(linkOf(r.classes, ss.id, a)!.st, ChangeStatus.removed);
      expect(linkOf(r.classes, a, ss.id)!.st, ChangeStatus.removed);
      expect(r.classes.violations, isEmpty);
      expect(r.classes.healed, hasLength(1));
      // The untouched wires stay untouched.
      expect(linkOf(r.classes, idOf('lib/presentation/s.dart', 'S'), a)!.st,
          isNull);
    });

    test('move re-homes the card, its wires and its State pairing', () {
      final r = apply('''
files:
  - add: lib/core/s.dart
    module: S at the core.
classes:
  - move: {class: lib/presentation/s.dart#S, to: lib/core/s.dart}
''');
      final s = cardAt(r, 'lib/core/s.dart', 'S');
      expect(s.st, ChangeStatus.changed);
      expect(s.ring, 0);
      expect(s.feature, 'core');
      expect(s.was!.file, 'lib/presentation/s.dart');
      expect(s.toJson().containsKey('line'), isFalse);
      expect(
        r.classes.cards.any((c) => c.id == idOf('lib/presentation/s.dart', 'S')),
        isFalse,
      );

      final ss = cardAt(r, 'lib/presentation/s.dart', '_SState');
      expect(ss.stateOf, s.id);

      final a = idOf('lib/core/a.dart', 'A');
      final sToA = linkOf(r.classes, s.id, a)!;
      expect(sToA.flow, Flow.lateral, reason: 'both ends now in the core');
      expect(sToA.st, ChangeStatus.changed);
      final tToS = linkOf(r.classes, idOf('lib/presentation/t.dart', 'T'), s.id)!;
      expect(tToS.st, ChangeStatus.changed);
      expect(tToS.flow, Flow.inward);
    });

    test('rename gives a new id and re-addresses what follows', () {
      final r = apply('''
classes:
  - rename: {class: lib/core/a.dart#A, to: B}
  - change: {class: lib/core/a.dart#B, description: B does it now.}
''');
      final b = cardAt(r, 'lib/core/a.dart', 'B');
      expect(b.name, 'B');
      expect(b.st, ChangeStatus.changed);
      expect(b.was!.name, 'A');
      expect(b.was!.description, 'What A is for.');
      expect(b.description, 'B does it now.');
      expect(linkOf(r.classes, idOf('lib/presentation/s.dart', 'S'), b.id),
          isNotNull);
      expect(linkOf(r.classes, b.id, idOf('lib/presentation/s.dart', '_SState')),
          isNotNull);

      expect(
        problemsOf(() => apply('''
classes:
  - rename: {class: lib/core/a.dart#A, to: B}
  - change: {class: lib/core/a.dart#A, description: stale address}
''')).single,
        contains('no card at lib/core/a.dart#A'),
      );
    });

    test('change records what the code still says', () {
      final r = apply('''
classes:
  - change: {class: lib/core/a.dart#A, surface: [run(), stop()], badge: service}
''');
      final a = cardAt(r, 'lib/core/a.dart', 'A');
      expect(a.st, ChangeStatus.changed);
      expect(a.badge, 'service');
      expect(a.surface, ['run()', 'stop()']);
      expect(a.was!.surface, ['run()']);
      expect(a.was!.description, isNull);
      expect(a.toJson()['was'], {'surface': ['run()']});
    });

    test('a change on an added card stays added, with no before', () {
      final r = apply('''
classes:
  - add: lib/core/a.dart#N
    description: first
  - change: {class: lib/core/a.dart#N, description: second}
''');
      final n = cardAt(r, 'lib/core/a.dart', 'N');
      expect(n.st, ChangeStatus.added);
      expect(n.was, isNull);
      expect(n.description, 'second');
    });
  });

  group('files', () {
    test('remove takes every card in the file with it', () {
      final r = apply('''
files:
  - remove: lib/presentation/s.dart
''');
      expect(cardAt(r, 'lib/presentation/s.dart', 'S').st, ChangeStatus.removed);
      expect(cardAt(r, 'lib/presentation/s.dart', '_SState').st,
          ChangeStatus.removed);
      final modules = r.toAtlas().modules;
      final s = modules.cards.singleWhere((c) => c.file == 'lib/presentation/s.dart');
      expect(s.st, ChangeStatus.removed);
      expect(s.surface, ['S', '_SState'],
          reason: 'a removed file still shows what it declared');
      expect(r.classes.violations, isEmpty);
    });

    test('rename moves every card in the file', () {
      final r = apply('''
files:
  - rename: {from: lib/presentation/s.dart, to: lib/presentation/screen_s.dart}
''');
      final s = cardAt(r, 'lib/presentation/screen_s.dart', 'S');
      expect(s.was!.file, 'lib/presentation/s.dart');
      final ss = cardAt(r, 'lib/presentation/screen_s.dart', '_SState');
      expect(ss.stateOf, s.id);
      expect(r.modules.containsKey('lib/presentation/s.dart'), isFalse);
      expect(r.modules['lib/presentation/screen_s.dart']!.was!.file,
          'lib/presentation/s.dart');
      final modules = r.toAtlas().modules;
      final card = modules.cards
          .singleWhere((c) => c.file == 'lib/presentation/screen_s.dart');
      expect(card.st, ChangeStatus.changed);
      expect(card.was!.file, 'lib/presentation/s.dart');
    });

    test('rename carries the functions card along under the sentinel', () {
      final r = apply('''
files:
  - rename: {from: lib/core/a.dart, to: lib/core/pdf/a_lib.dart}
classes:
  - change: {class: lib/core/pdf/a_lib.dart#<functions>, description: Reworded.}
wires:
  - add: {from: lib/presentation/t.dart#T, to: lib/core/pdf/a_lib.dart#<functions>, kind: calls}
''');
      final af = cardAt(r, 'lib/core/pdf/a_lib.dart', '<functions>');
      expect(af.name, 'a_lib', reason: 'shown under the new basename');
      expect(af.kind, 'library');
      expect(af.was!.file, 'lib/core/a.dart');
      expect(af.description, 'Reworded.');
      expect(
        linkOf(r.classes, idOf('lib/presentation/t.dart', 'T'), af.id)!.st,
        ChangeStatus.added,
      );
      expect(
        r.classes.cards.where((c) => c.file == 'lib/core/a.dart'),
        isEmpty,
      );
    });

    test('change rewords the module card', () {
      final r = apply('''
files:
  - change: {file: lib/core/a.dart, module: "The a module, reworded."}
''');
      final a = r.toAtlas().modules.cards.singleWhere((c) => c.file == 'lib/core/a.dart');
      expect(a.st, ChangeStatus.changed);
      expect(a.description, 'The a module, reworded.');
      expect(a.was!.description, 'The a module.');
    });

    test('unknown files are reported', () {
      final problems = problemsOf(() => apply('''
files:
  - remove: lib/core/gone.dart
  - add: lib/core/a.dart
    module: dup
  - change: {file: lib/core/gone.dart, module: x}
'''));
      expect(problems, hasLength(3));
    });
  });

  group('wires', () {
    test('add defaults to calls and judges the flow', () {
      final r = apply('''
wires:
  - add: {from: lib/presentation/t.dart#T, to: lib/core/a.dart#A}
  - add: {from: lib/core/a.dart#A, to: lib/presentation/t.dart#T, kind: creates}
''');
      final t = idOf('lib/presentation/t.dart', 'T');
      final a = idOf('lib/core/a.dart', 'A');
      final inward = linkOf(r.classes, t, a)!;
      expect(inward.st, ChangeStatus.added);
      expect(inward.primary, LinkKind.calls);
      expect(inward.flow, Flow.inward);
      final outward = linkOf(r.classes, a, t)!;
      expect(outward.flow, Flow.outward);
      expect(r.classes.violations, hasLength(2),
          reason: 'a proposal can introduce a breach');
    });

    test('remove marks the wire; removing twice is harmless', () {
      final r = apply('''
wires:
  - remove: {from: lib/presentation/s.dart#S, to: lib/core/a.dart#A}
  - remove: {from: lib/presentation/s.dart#S, to: lib/core/a.dart#A}
''');
      final l = linkOf(
          r.classes, idOf('lib/presentation/s.dart', 'S'), idOf('lib/core/a.dart', 'A'))!;
      expect(l.st, ChangeStatus.removed);
    });

    test('faulty wires are reported together', () {
      final problems = problemsOf(() => apply('''
wires:
  - add: {from: lib/presentation/s.dart#S, to: lib/core/a.dart#A}
  - remove: {from: lib/presentation/t.dart#T, to: lib/core/a.dart#A}
  - add: {from: lib/presentation/t.dart#T, to: lib/core/a.dart#Nope}
'''));
      expect(problems, hasLength(3));
      expect(problems[0], contains('already in the atlas'));
      expect(problems[1], contains('no such wire'));
      expect(problems[2], contains('no card at'));
    });

    test('a wire cannot be removed and drawn again', () {
      final problems = problemsOf(() => apply('''
wires:
  - remove: {from: lib/presentation/s.dart#S, to: lib/core/a.dart#A}
  - add: {from: lib/presentation/s.dart#S, to: lib/core/a.dart#A, kind: holds}
'''));
      expect(problems.single, contains('taken away and drawn again'));
    });
  });

  group('module fold', () {
    test('statuses follow the files and their members', () {
      final atlas = apply('''
files:
  - add: lib/core/n.dart
    module: New.
  - remove: lib/presentation/t.dart
classes:
  - add: lib/core/n.dart#N
    description: x
  - change: {class: lib/core/a.dart#A, description: reworded}
''').toAtlas();
      final m = {for (final c in atlas.modules.cards) c.file: c};
      expect(m['lib/core/n.dart']!.st, ChangeStatus.added);
      expect(m['lib/core/a.dart']!.st, ChangeStatus.changed);
      expect(m['lib/core/a.dart']!.was, isNull,
          reason: 'the file declares the same things');
      expect(m['lib/presentation/t.dart']!.st, ChangeStatus.removed);
      expect(m['lib/presentation/s.dart']!.st, isNull);
    });

    test('a file whose surface changes remembers the old one', () {
      final atlas = apply('''
classes:
  - add: lib/core/a.dart#B
    description: x
''').toAtlas();
      final a = atlas.modules.cards.singleWhere((c) => c.file == 'lib/core/a.dart');
      expect(a.surface, ['A', 'helper()', 'B']);
      expect(a.was!.surface, ['A', 'helper()']);
    });

    test('merged wires are added, removed or changed by their parts', () {
      // s.dart → a.dart is made of S→A and _SState→A. Remove one of them.
      final atlas = apply('''
wires:
  - remove: {from: lib/presentation/s.dart#_SState, to: lib/core/a.dart#A}
''').toAtlas();
      final l = linkOf(atlas.modules, 'file:lib/presentation/s.dart',
          'file:lib/core/a.dart')!;
      expect(l.st, ChangeStatus.changed);

      final both = apply('''
wires:
  - remove: {from: lib/presentation/s.dart#_SState, to: lib/core/a.dart#A}
  - remove: {from: lib/presentation/s.dart#S, to: lib/core/a.dart#A}
''').toAtlas();
      expect(
        linkOf(both.modules, 'file:lib/presentation/s.dart', 'file:lib/core/a.dart')!.st,
        ChangeStatus.removed,
      );
    });

    test('file-to-file wires land at module grain only', () {
      final r = apply('''
wires:
  - add: {from: lib/presentation/t.dart, to: lib/core/a.dart, kind: holds}
  - remove: {from: lib/presentation/s.dart, to: lib/core/a.dart}
''');
      expect(r.moduleWires, hasLength(2));
      final atlas = r.toAtlas();
      final added = linkOf(atlas.modules, 'file:lib/presentation/t.dart',
          'file:lib/core/a.dart')!;
      expect(added.st, ChangeStatus.added);
      expect(added.primary, LinkKind.holds);
      expect(added.flow, Flow.inward);
      final removed = linkOf(atlas.modules, 'file:lib/presentation/s.dart',
          'file:lib/core/a.dart')!;
      expect(removed.st, ChangeStatus.removed);
      // Class grain knows nothing of either.
      expect(
        linkOf(r.classes, idOf('lib/presentation/t.dart', 'T'), idOf('lib/core/a.dart', 'A')),
        isNull,
      );
    });

    test('file-to-file wires are checked against the folded view', () {
      final problems = problemsOf(() => apply('''
wires:
  - add: {from: lib/presentation/s.dart, to: lib/core/a.dart}
  - remove: {from: lib/presentation/t.dart, to: lib/core/a.dart}
  - add: {from: lib/presentation/t.dart, to: lib/core/nope.dart}
'''));
      expect(problems, hasLength(3));
      expect(problems[0], contains('already wired'));
      expect(problems[1], contains('no such wire'));
      expect(problems[2], contains('no module card'));
    });
  });

  group('json', () {
    test('an untouched scan emits no proposal keys', () {
      final text = fixture().toAtlas().toJsonString();
      final json = jsonDecode(text) as Map<String, Object?>;
      expect(json.containsKey('proposal'), isFalse);
      expect(text, isNot(contains('"st"')));
      expect(text, isNot(contains('"was"')));
      for (final view in (json['views']! as List).cast<Map<String, Object?>>()) {
        for (final card
            in (view['cards']! as List).cast<Map<String, Object?>>()) {
          expect(card.containsKey('line'), isTrue);
        }
      }
    });

    test('a proposal emits its meta and the statuses', () {
      final before = fixture();
      final proposal = parse('''
classes:
  - remove: lib/presentation/s.dart#_SState
''');
      final after = applyProposal(before, proposal);
      final atlas = after.toAtlas(proposal: metaFor(proposal, before, after));
      final json = jsonDecode(atlas.toJsonString()) as Map<String, Object?>;
      expect(json['proposal'], {
        'title': 'T',
        'intro': 'I',
        'source': 'test.proposal.yaml',
        'breaches': {'before': 1, 'after': 0},
      });
      final classes = (json['views']! as List)
          .cast<Map<String, Object?>>()
          .singleWhere((v) => v['id'] == 'class');
      final cards = (classes['cards']! as List).cast<Map<String, Object?>>();
      expect(cards.where((c) => c['st'] == 'removed'), hasLength(1));
      final links = (classes['links']! as List).cast<Map<String, Object?>>();
      expect(links.where((l) => l['st'] == 'removed'), hasLength(2));
    });
  });

  test('the scan handed in is left untouched', () {
    final before = fixture();
    final snapshot = before.toAtlas().toJsonString();
    apply('''
files:
  - remove: lib/presentation/t.dart
classes:
  - rename: {class: lib/core/a.dart#A, to: B}
''', scan: before);
    expect(before.toAtlas().toJsonString(), snapshot);
  });

  test('the real proposal parses', () {
    final file = File('../docs/architecture/proposals/pdf-import-module.proposal.yaml');
    if (!file.existsSync()) {
      markTestSkipped('no proposal committed yet');
      return;
    }
    final p = Proposal.parse(file.readAsStringSync(),
        package: 'einkaufsliste', source: file.path);
    expect(p.classes, isNotEmpty);
  });
}
