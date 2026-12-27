// A subfolder of the core folds into one card at module grain, and opens by
// double-click into a view of its own. Both are pure functions over a scan, so
// a hand-built scan with one folder in it is enough to check every rule — no
// analyzer, no package resolution.
import 'package:flutter_test/flutter_test.dart';

import '../../tool/crc_atlas/layout.dart';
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

const barrel = 'lib/core/pdf/pdf.dart';
const service = 'lib/core/pdf/src/service.dart';
const draft = 'lib/core/pdf/src/draft.dart';
const parser = 'lib/core/pdf/src/parser.dart';
const extra = 'lib/core/pdf/extra.dart';
const a = 'lib/core/a.dart';
const s = 'lib/presentation/s.dart';

const util = 'lib/core/pdf/src/util.dart';

/// One folder module `lib/core/pdf/` — a barrel that exports the service and
/// the draft, three files under `src/` — beside a loose core file and a screen.
/// The screen reaches the service and the draft; the service reaches the
/// parser, the draft and the loose file; the parser reaches the loose file.
///
/// The screen imports the barrel, as it should; [screenImportsSrc] has it
/// import the service's file directly instead. [withUndescribed] adds a file
/// under `src/` the scan read but nobody described; [withScreenToLoose] wires
/// the screen to the loose file, a wire that never touches the folder.
ScanResult fixture({
  bool describeBarrel = true,
  bool withExports = true,
  bool withExtra = false,
  bool withImports = true,
  bool screenImportsSrc = false,
  bool withUndescribed = false,
  bool withScreenToLoose = false,
}) {
  final svc = card(service, 'Service', surface: ['read()']);
  final svcF = card(service, '<functions>',
      kind: 'library', badge: 'functions', surface: ['provide()'], line: 30);
  final drf = card(draft, 'Draft', badge: 'entity');
  final prs = card(parser, 'Parser');
  final hid = card(parser, '_Hidden', line: 40);
  final ext = card(extra, 'Extra');
  final loose = card(a, 'A');
  final screen = card(s, 'S', badge: 'widget');
  return ScanResult(
    classes: AtlasView(
      grain: Grain.klass,
      cards: [
        svc,
        svcF,
        drf,
        prs,
        hid,
        if (withExtra) ext,
        loose,
        screen,
      ]..sort(compareCards),
      links: [
        wire(screen, svc, LinkKind.calls),
        wire(screen, drf, LinkKind.holds),
        wire(svc, prs, LinkKind.calls),
        wire(svc, drf, LinkKind.creates),
        wire(svc, loose, LinkKind.holds),
        wire(prs, loose, LinkKind.mentions),
        wire(hid, prs, LinkKind.calls),
        wire(svcF, svc, LinkKind.creates),
        if (withScreenToLoose) wire(screen, loose, LinkKind.calls),
      ],
    ),
    modules: {
      if (describeBarrel) barrel: ModuleDoc('The PDF import, behind one door.'),
      service: ModuleDoc('The service.'),
      draft: ModuleDoc('The draft.'),
      parser: ModuleDoc('The parser.'),
      if (withExtra) extra: ModuleDoc('Something on the public face.'),
      a: ModuleDoc('The a module.'),
      s: ModuleDoc('The s screen.'),
    },
    exports: {
      if (withExports) barrel: {idOf(service, 'Service'), idOf(draft, 'Draft')},
      if (withUndescribed) util: <String>{},
    },
    imports: {
      if (withImports) ...{
        s: {screenImportsSrc ? service : barrel},
        service: {parser, draft, a},
        parser: {a},
      },
    },
    undescribed: const [],
    filesScanned: 6,
  );
}

/// The inside of the fixture's folder — the view a double-click opens.
AtlasView opened(ScanResult scan) =>
    scan.toAtlas().views.singleWhere((v) => v.folder == folder);

CrcCard cardIn(AtlasView view, String id) =>
    view.cards.singleWhere((c) => c.id == id);

const folder = 'lib/core/pdf';
final String folderId = folderIdOf(folder);

CrcCard folderCard(AtlasView modules) =>
    modules.cards.singleWhere((c) => c.id == folderId);

CrcLink? linkOf(AtlasView v, String from, String to) =>
    v.links.where((l) => l.from == from && l.to == to).firstOrNull;

ScanResult apply(String body, {ScanResult? scan}) => applyProposal(
      scan ?? fixture(),
      Proposal.parse('title: T\nintro: I\n$body',
          package: package, source: 'test.proposal.yaml'),
    );

List<String> problemsOf(void Function() run) {
  try {
    run();
  } on ProposalException catch (e) {
    return e.problems;
  }
  fail('expected a ProposalException');
}

void main() {
  group('paths', () {
    test('a folder is a subfolder of the core, and nothing else', () {
      expect(folderOf('lib/core/pdf/src/x.dart'), 'lib/core/pdf');
      expect(folderOf('lib/core/pdf/pdf.dart'), 'lib/core/pdf');
      expect(folderOf('lib/core/pdf/src/deep/y.dart'), 'lib/core/pdf');
      expect(folderOf('lib/core/a.dart'), isNull);
      expect(folderOf('lib/presentation/sub/s.dart'), isNull);
      expect(folderOf('tool/x.dart'), isNull);
    });

    test('the barrel is the file named after the folder', () {
      expect(barrelOf('lib/core/pdf'), 'lib/core/pdf/pdf.dart');
    });

    test('src/ is the inside; everything else is the public face', () {
      expect(isPublicIn('lib/core/pdf/pdf.dart', folder), isTrue);
      expect(isPublicIn('lib/core/pdf/extra.dart', folder), isTrue);
      expect(isPublicIn('lib/core/pdf/src/x.dart', folder), isFalse);
    });

    test('a file folds to its folder card, or to its own', () {
      expect(homeIdOf('lib/core/pdf/src/x.dart'), 'folder:lib/core/pdf');
      expect(homeIdOf('lib/core/a.dart'), 'file:lib/core/a.dart');
    });

    test('a folder whose barrel says nothing is a gap', () {
      expect(
        folderGaps(['lib/core/pdf/src/x.dart', 'lib/core/a.dart'], {}),
        ['lib/core/pdf/pdf.dart:<module>'],
      );
      expect(
        folderGaps(['lib/core/pdf/src/x.dart'],
            {'lib/core/pdf/pdf.dart': ModuleDoc('described')}),
        isEmpty,
      );
    });
  });

  group('fold', () {
    test('the folder is one card, named after itself, in the core', () {
      final modules = fixture().toAtlas().modules;
      final f = folderCard(modules);
      expect(f.name, 'pdf');
      expect(f.kind, 'folder');
      expect(f.ring, 0);
      expect(f.feature, 'core');
      expect(f.file, 'lib/core/pdf/');
      expect(f.badge, '4 files',
          reason: 'the barrel counts, cardless as it is');
      expect(f.description, 'The PDF import, behind one door.');
      expect(f.private, isFalse);
      expect(f.st, isNull);
      // None of the files inside gets a card of its own.
      expect(
        modules.cards.where((c) => c.file.startsWith('lib/core/pdf/')),
        [f],
      );
      // The loose file and the screen are untouched.
      expect(modules.cards.map((c) => c.id),
          containsAll(['file:$a', 'file:$s']));
      expect(modules.cards, hasLength(3));
    });

    test('the surface is what the barrel exports, in card order', () {
      final f = folderCard(fixture().toAtlas().modules);
      // draft.dart sorts before service.dart; the parser is not exported and
      // the service's functions are not either.
      expect(f.surface, ['Draft', 'Service']);
      expect(f.superLabel, 'Draft · Service');
    });

    test('a public file with no export record contributes what it declares',
        () {
      final f = folderCard(fixture(withExtra: true).toAtlas().modules);
      expect(f.surface, ['Extra', 'Draft', 'Service']);
      expect(f.badge, '5 files');
    });

    test('a folder that exports nothing reads as private', () {
      final f = folderCard(fixture(withExports: false).toAtlas().modules);
      expect(f.surface, isEmpty);
      expect(f.private, isTrue);
    });

    test('an undescribed barrel leaves the card with a placeholder', () {
      final f = folderCard(fixture(describeBarrel: false).toAtlas().modules);
      expect(f.description, contains('lib/core/pdf/pdf.dart'));
      expect(f.description, contains('<module>'));
      expect(f.badge, '4 files',
          reason: 'the barrel is still a file the scan saw, comment or not');
    });

    test('wires crossing the boundary are kept and merged; inside ones drop',
        () {
      final modules = fixture().toAtlas().modules;
      expect(modules.links, hasLength(2));

      final into = linkOf(modules, 'file:$s', folderId)!;
      expect(into.kinds, {LinkKind.calls, LinkKind.holds});
      expect(into.primary, LinkKind.holds);
      expect(into.flow, Flow.inward);

      final outOf = linkOf(modules, folderId, 'file:$a')!;
      expect(outOf.kinds, {LinkKind.holds, LinkKind.mentions},
          reason: "the parser's wire leaves the folder too, hidden or not");
      expect(outOf.flow, Flow.lateral);
    });

    test('the module json carries the folder card without a line', () {
      final f = folderCard(fixture().toAtlas().modules);
      final json = f.toJson();
      expect(json['kind'], 'folder');
      expect(json['file'], 'lib/core/pdf/');
      expect(json['surface'], ['Draft', 'Service']);
    });
  });

  group('open', () {
    test('the atlas carries one more view per folder, sharing the card\'s id',
        () {
      final atlas = fixture().toAtlas();
      expect(atlas.views, hasLength(3));
      expect(atlas.views.take(2).map((v) => v.folder), [null, null]);
      final inside = atlas.views.last;
      expect(inside.folder, folder);
      expect(inside.id, folderId,
          reason: 'the page opens a card whose id names a view');
      expect(inside.parent, Grain.module.id);
      expect(inside.grain, Grain.module);
      expect(inside.label, 'pdf/');
      expect(inside.noun, 'file');
      expect(inside.rings, kFolderRings);
      // The whole-package lookups never answer with the opened folder.
      expect(atlas.modules.folder, isNull);
      expect(atlas.classes.folder, isNull);
      expect(atlas.folders.single, inside);
    });

    test('every file inside is a card: src/ at the centre, the face around',
        () {
      final inside = opened(fixture());
      final ids = inside.cards.map((c) => c.id);
      expect(ids, containsAll([
        'file:$barrel', 'file:$service', 'file:$draft', 'file:$parser',
      ]));
      for (final f in [service, draft, parser]) {
        final c = cardIn(inside, 'file:$f');
        expect(c.ring, 0, reason: '$f is under src/');
        expect(c.kind, 'module');
      }
      final door = cardIn(inside, 'file:$barrel');
      expect(door.ring, 1, reason: 'the barrel is the public face');
      expect(door.badge, 'barrel');
      expect(door.description, 'The PDF import, behind one door.');
      expect(door.surface, ['Draft', 'Service'],
          reason: 'a file that declares nothing shows what it re-exports');
      expect(door.private, isFalse);
      expect(door.name, 'pdf.dart');
      // The service's card is the one the module view would draw for it.
      final svc = cardIn(inside, 'file:$service');
      expect(svc.name, 'service.dart');
      expect(svc.surface, ['Service', 'provide()'],
          reason: 'the class, then what the file declares outside one');
      expect(svc.badge, '1 class');
    });

    test('the neighbours sit outside, with no ring, and nothing else does',
        () {
      final inside = opened(fixture(withScreenToLoose: true));
      final screen = cardIn(inside, 'file:$s');
      final loose = cardIn(inside, 'file:$a');
      expect(screen.ring, isNull);
      expect(loose.ring, isNull);
      expect(screen.description, 'The s screen.',
          reason: 'the card is the module view\'s, brought in as is');
      expect(inside.cards, hasLength(6));
      expect(linkOf(inside, 'file:$s', 'file:$a'), isNull,
          reason: 'a wire between two outsiders never touches the folder');
    });

    test('a file the scan read but nobody described is still inside the box',
        () {
      final inside = opened(fixture(withUndescribed: true));
      final u = cardIn(inside, 'file:$util');
      expect(u.ring, 0);
      expect(u.description, contains('<module>'));
      expect(u.description, contains(util));
      expect(u.surface, isEmpty);
      expect(u.private, isTrue);
      expect(u.badge, 'exports');
    });

    test('a wire from outside lands on the door the importer came through',
        () {
      final inside = opened(fixture());
      final through = linkOf(inside, 'file:$s', 'file:$barrel')!;
      expect(through.kinds, {LinkKind.calls, LinkKind.holds},
          reason: 'both of the screen\'s reaches came in by the barrel');
      expect(through.flow, Flow.inward);
      expect(through.fromRing, isNull);
      expect(linkOf(inside, 'file:$s', 'file:$service'), isNull);
      expect(linkOf(inside, 'file:$s', 'file:$draft'), isNull);
      expect(inside.violations, isEmpty);
      expect(inside.bypasses, isEmpty);
    });

    test('an importer that reaches straight under src/ is drawn red', () {
      final inside = opened(fixture(screenImportsSrc: true));
      final under = linkOf(inside, 'file:$s', 'file:$service')!;
      expect(under.kinds, {LinkKind.calls});
      expect(under.flow, Flow.outward);
      expect(inside.bypasses, [under]);
      expect(inside.violations, [under]);
      // The draft was never imported directly, so its reach still goes by
      // the door the screen does not import — the only door there is.
      final through = linkOf(inside, 'file:$s', 'file:$barrel')!;
      expect(through.kinds, {LinkKind.holds});
      expect(through.flow, Flow.inward);
    });

    test('with no import record, any door that exports the target will do',
        () {
      final inside = opened(fixture(withImports: false));
      expect(linkOf(inside, 'file:$s', 'file:$barrel')!.kinds,
          {LinkKind.calls, LinkKind.holds});
      expect(linkOf(inside, 'file:$s', 'file:$service'), isNull);
    });

    test('a target no door exports is reached where it lives, unjudged red',
        () {
      // Nothing exports the parser; an outsider reaching it can only be
      // reaching under src/.
      final scan = fixture();
      final prs = scan.classes.cards.singleWhere((c) => c.name == 'Parser');
      final screen = scan.classes.cards.singleWhere((c) => c.name == 'S');
      scan.classes.links.add(wire(screen, prs, LinkKind.mentions));
      final inside = opened(scan);
      final under = linkOf(inside, 'file:$s', 'file:$parser')!;
      expect(under.flow, Flow.outward);
      expect(under.kinds, {LinkKind.mentions});
    });

    test('the face draws an exports wire to each file it re-exports from',
        () {
      final inside = opened(fixture());
      final toSvc = linkOf(inside, 'file:$barrel', 'file:$service')!;
      final toDrf = linkOf(inside, 'file:$barrel', 'file:$draft')!;
      expect(toSvc.kinds, {LinkKind.exports});
      expect(toDrf.kinds, {LinkKind.exports});
      expect(toSvc.flow, Flow.inward, reason: 'the face reaching into src/');
      expect(toSvc.st, isNull);
      expect(linkOf(inside, 'file:$barrel', 'file:$parser'), isNull,
          reason: 'the parser is not exported');
    });

    test('wires between files of the folder keep their kinds; inside a file '
        'they drop', () {
      final inside = opened(fixture());
      final svcToPrs = linkOf(inside, 'file:$service', 'file:$parser')!;
      expect(svcToPrs.kinds, {LinkKind.calls});
      expect(svcToPrs.flow, Flow.lateral, reason: 'both under src/');
      expect(linkOf(inside, 'file:$service', 'file:$draft')!.kinds,
          {LinkKind.creates});
      expect(linkOf(inside, 'file:$parser', 'file:$parser'), isNull,
          reason: '_Hidden calling Parser is one file talking to itself');
      expect(linkOf(inside, 'file:$service', 'file:$service'), isNull,
          reason: 'the functions creating the Service likewise');
    });

    test('what the folder reaches out to is kept and left unjudged', () {
      final inside = opened(fixture());
      final svcOut = linkOf(inside, 'file:$service', 'file:$a')!;
      final prsOut = linkOf(inside, 'file:$parser', 'file:$a')!;
      expect(svcOut.kinds, {LinkKind.holds});
      expect(prsOut.kinds, {LinkKind.mentions});
      expect(svcOut.flow, isNull);
      expect(prsOut.flow, isNull);
      expect(svcOut.toRing, isNull);
    });

    test('the whole wire list is exactly the boundary plus the inside', () {
      final inside = opened(fixture());
      expect(
        inside.links.map((l) => '${l.from}>${l.to}').toSet(),
        {
          'file:$s>file:$barrel',
          'file:$barrel>file:$service',
          'file:$barrel>file:$draft',
          'file:$service>file:$parser',
          'file:$service>file:$draft',
          'file:$service>file:$a',
          'file:$parser>file:$a',
        },
      );
    });

    test('the folder is laid out in its own two rings, neighbours on the slab',
        () {
      final atlas = fixture().toAtlas();
      layoutAtlas(atlas);
      final inside = atlas.folders.single;
      expect(inside.ringBoxes.map((b) => b.ring.label), ['Inside', 'Public face']);
      expect(inside.ringBoxes[0].count, 3);
      expect(inside.ringBoxes[1].count, 1);
      expect(inside.outside['count'], 2);
      // The ring boxes nest: the face frames the inside.
      final core = inside.ringBoxes[0];
      final face = inside.ringBoxes[1];
      expect(face.x, lessThan(core.x));
      expect(face.y, lessThan(core.y));
      expect(face.x + face.w, greaterThan(core.x + core.w));
      expect(face.y + face.h, greaterThan(core.y + core.h));
      // Every inside card sits within its ring's box.
      for (final c in inside.inOnion) {
        final box = inside.ringBoxes[c.ring!];
        expect(c.x, greaterThanOrEqualTo(box.x));
        expect(c.y, greaterThanOrEqualTo(box.y));
        expect(c.x + kCardW, lessThanOrEqualTo(box.x + box.w));
        expect(c.y + kCardH, lessThanOrEqualTo(box.y + box.h));
      }
    });

    test('the json names the view after the folder and the slab after the '
        'boundary', () {
      final atlas = fixture().toAtlas();
      layoutAtlas(atlas);
      final json = atlas.folders.single.toJson();
      expect(json['id'], folderId);
      expect(json['folder'], folder);
      expect(json['parent'], 'module');
      expect(json['label'], 'pdf/');
      expect(json['noun'], 'file');
      final outside = json['outside'] as Map<String, Object?>;
      expect(outside['label'], 'Outside the folder');
      expect(outside['sub'], contains('judged on the atlas'));
      final rings = json['rings'] as List<Object?>;
      expect((rings[0] as Map<String, Object?>)['label'], 'Inside');
      // The whole-package views carry no folder and keep the old slab words.
      final top = atlas.modules.toJson();
      expect(top.containsKey('folder'), isFalse);
      expect(top.containsKey('parent'), isFalse);
      expect(top['id'], 'module');
      expect(atlas.classes.toJson()['id'], 'class');
    });

    test('the export wire in json reads as exports', () {
      final inside = opened(fixture());
      final json = linkOf(inside, 'file:$barrel', 'file:$service')!.toJson();
      expect(json['kind'], 'exports');
      expect(json['family'], 'compose');
      expect(json['flow'], 'inward');
    });

    test('under a proposal the inside follows the classes', () {
      final r = apply('''
classes:
  - rename: {class: lib/core/pdf/src/service.dart#Service, to: Importer}
  - remove: lib/core/pdf/src/parser.dart#Parser
  - remove: lib/core/pdf/src/parser.dart#_Hidden
''');
      final inside = opened(r);
      final door = cardIn(inside, 'file:$barrel');
      expect(door.surface, ['Draft', 'Importer'],
          reason: 'the barrel re-exports the renamed class');
      final svc = cardIn(inside, 'file:$service');
      expect(svc.st, ChangeStatus.changed);
      expect(svc.surface, ['Importer', 'provide()']);
      expect(svc.was!.surface, ['Service', 'provide()']);
      final prs = cardIn(inside, 'file:$parser');
      expect(prs.st, ChangeStatus.changed,
          reason: 'the file stays; only what it declares is gone');
      expect(prs.surface, ['Parser', '_Hidden'],
          reason: 'an emptied file still shows what it declared');
      expect(linkOf(inside, 'file:$service', 'file:$parser')!.st,
          ChangeStatus.removed);
    });

    test('a new folder the proposal adds opens like a real one', () {
      final r = apply('''
files:
  - add: lib/core/n/n.dart
    module: The n module.
    exports: [lib/core/n/src/x.dart]
  - add: lib/core/n/src/x.dart
    module: X lives here.
classes:
  - add: lib/core/n/src/x.dart#X
    description: x
wires:
  - add: {from: lib/presentation/s.dart#S, to: lib/core/n/src/x.dart#X}
''');
      final atlas = r.toAtlas();
      expect(atlas.folders.map((v) => v.folder), ['lib/core/n', folder],
          reason: 'folders open in path order');
      final inside =
          atlas.folders.singleWhere((v) => v.folder == 'lib/core/n');
      final door = cardIn(inside, 'file:lib/core/n/n.dart');
      expect(door.ring, 1);
      expect(door.surface, ['X']);
      expect(door.st, ChangeStatus.added);
      final x = cardIn(inside, 'file:lib/core/n/src/x.dart');
      expect(x.st, ChangeStatus.added);
      // The screen has no record of importing a file that does not exist
      // yet, so its wire is routed through the one door that exports X.
      final through = linkOf(inside, 'file:$s', door.id)!;
      expect(through.st, ChangeStatus.added);
      expect(through.flow, Flow.inward);
      final exports = linkOf(inside, door.id, x.id)!;
      expect(exports.kinds, {LinkKind.exports});
      expect(exports.st, ChangeStatus.added);
    });
  });

  group('proposal', () {
    test('parses exports on an added and on a changed file', () {
      final p = Proposal.parse('''
title: T
intro: I
files:
  - add: lib/core/n/n.dart
    module: The door.
    exports: [lib/core/n/src/x.dart, lib/core/n/src/y.dart#Y]
  - change: {file: lib/core/pdf/pdf.dart, exports: [lib/core/pdf/src/parser.dart#Parser]}
  - change: {file: lib/core/a.dart, module: Reworded.}
''', package: package, source: 't');
      expect(p.files[0].exports!.map((a) => a.toString()),
          ['lib/core/n/src/x.dart', 'lib/core/n/src/y.dart#Y']);
      expect(p.files[1].module, isNull);
      expect(p.files[1].exports, hasLength(1));
      expect(p.files[2].exports, isNull);
    });

    test('a file change with neither module nor exports is refused', () {
      final problems = problemsOf(() => Proposal.parse('''
title: T
intro: I
files:
  - change: {file: lib/core/a.dart}
  - add: lib/core/n/n.dart
    module: x
    exports: nope
''', package: package, source: 't'));
      expect(problems, hasLength(2));
      expect(problems[0], contains('nothing to change'));
      expect(problems[1], contains('must be a list'));
    });

    test('a new folder is an added card whose surface is what it exports', () {
      final r = apply('''
files:
  - add: lib/core/n/n.dart
    module: The n module.
    exports: [lib/core/n/src/x.dart]
  - add: lib/core/n/src/x.dart
    module: X lives here.
  - add: lib/core/n/src/y.dart
    module: Y lives here.
classes:
  - add: lib/core/n/src/x.dart#X
    description: x
  - add: lib/core/n/src/x.dart#_Priv
    description: hidden
  - add: lib/core/n/src/y.dart#Y
    description: y
wires:
  - add: {from: lib/presentation/s.dart#S, to: lib/core/n/src/x.dart#X}
  - add: {from: lib/core/n/src/x.dart#X, to: lib/core/n/src/y.dart#Y, kind: holds}
''');
      expect(r.exports['lib/core/n/n.dart'],
          {idOf('lib/core/n/src/x.dart', 'X')},
          reason: 'a file address exports its public cards only');
      final modules = r.toAtlas().modules;
      final n = modules.cards.singleWhere((c) => c.id == folderIdOf('lib/core/n'));
      expect(n.name, 'n');
      expect(n.st, ChangeStatus.added);
      expect(n.was, isNull);
      expect(n.surface, ['X']);
      expect(n.description, 'The n module.');
      final into = linkOf(modules, 'file:$s', n.id)!;
      expect(into.st, ChangeStatus.added);
      expect(linkOf(modules, n.id, n.id), isNull,
          reason: 'the wire inside the folder is dropped');
    });

    test('a folder made of files moved in from outside is still new', () {
      final r = apply('''
files:
  - add: lib/core/n/n.dart
    module: The n module.
    exports: [lib/core/n/src/a.dart#A]
  - rename: {from: lib/core/a.dart, to: lib/core/n/src/a.dart}
''');
      final n = r.toAtlas().modules.cards
          .singleWhere((c) => c.id == folderIdOf('lib/core/n'));
      expect(n.st, ChangeStatus.added);
      expect(n.surface, ['A']);
      // The folder that lost nothing of its own is untouched; the old loose
      // card is gone from module grain.
      expect(r.toAtlas().modules.cards.any((c) => c.id == 'file:$a'), isFalse);
    });

    test('changing what the barrel exports changes the folder card', () {
      final r = apply('''
files:
  - change: {file: lib/core/pdf/pdf.dart, exports: [lib/core/pdf/src/parser.dart#Parser]}
''');
      final f = folderCard(r.toAtlas().modules);
      expect(f.st, ChangeStatus.changed);
      expect(f.surface, ['Parser']);
      expect(f.description, 'The PDF import, behind one door.',
          reason: 'the words stay when only the exports change');
    });

    test('exports follow a renamed class', () {
      final r = apply('''
classes:
  - rename: {class: lib/core/pdf/src/service.dart#Service, to: Importer}
''');
      expect(r.exports[barrel], contains(idOf(service, 'Importer')));
      final f = folderCard(r.toAtlas().modules);
      expect(f.surface, ['Draft', 'Importer']);
      expect(f.st, ChangeStatus.changed);
      expect(f.was!.surface, ['Draft', 'Service']);
    });

    test('removing every file in the folder removes the folder', () {
      final r = apply('''
files:
  - remove: lib/core/pdf/pdf.dart
  - remove: lib/core/pdf/src/service.dart
  - remove: lib/core/pdf/src/draft.dart
  - remove: lib/core/pdf/src/parser.dart
''');
      final f = folderCard(r.toAtlas().modules);
      expect(f.st, ChangeStatus.removed);
      expect(f.surface, ['Draft', 'Service'],
          reason: 'a removed folder still shows what it exported');
      expect(linkOf(r.toAtlas().modules, 'file:$s', folderId)!.st,
          ChangeStatus.removed);
    });

    test('removing one file inside leaves the folder changed', () {
      final r = apply('''
files:
  - remove: lib/core/pdf/src/parser.dart
''');
      final f = folderCard(r.toAtlas().modules);
      expect(f.st, ChangeStatus.changed);
      expect(f.surface, ['Draft', 'Service']);
    });

    test('exports naming nothing the atlas knows are reported', () {
      final problems = problemsOf(() => apply('''
files:
  - change:
      file: lib/core/pdf/pdf.dart
      exports: [lib/core/pdf/src/nowhere.dart, lib/core/pdf/src/parser.dart#Nope]
'''));
      expect(problems, hasLength(2));
      expect(problems[0], contains('neither in the scan nor added'));
      expect(problems[1], contains('no card there'));
    });

    test('a file-to-file wire naming a file inside lands on the folder', () {
      final r = apply('''
files:
  - add: lib/presentation/t.dart
    module: The t screen.
classes:
  - add: lib/presentation/t.dart#T
    description: t
wires:
  - add: {from: lib/presentation/t.dart, to: lib/core/pdf/src/draft.dart, kind: holds}
''');
      expect(r.moduleWires.single.to, folderId);
      final l = linkOf(r.toAtlas().modules, 'file:lib/presentation/t.dart',
          folderId)!;
      expect(l.st, ChangeStatus.added);
      expect(l.primary, LinkKind.holds);
    });

    test('a file-to-file wire between two files of one folder is refused', () {
      final problems = problemsOf(() => apply('''
wires:
  - add: {from: lib/core/pdf/src/service.dart, to: lib/core/pdf/src/draft.dart}
'''));
      expect(problems.single, contains('same card at module grain'));
    });
  });
}
