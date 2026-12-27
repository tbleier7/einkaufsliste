// <module>
// The atlas as data: what a card is, what a wire is, which ring of the onion
// something sits in, and how the class-level graph folds up to one card per
// file. No analyzer, no HTML — both halves of the tool agree here.
// </module>
library;

import 'dart:convert';

/// Card geometry is uniform in the onion layout: a ring frame only stays tidy
/// if every card in it is the same size, and fixed sizes let the generator
/// compute exact positions instead of deferring to the browser.
const int kCardW = 274;
const int kCardH = 148;

/// How a card or wire differs from the code, when the atlas is drawing a
/// proposal over it. Null on everything the scan found and the proposal left
/// alone — which is everything, on the plain atlas.
enum ChangeStatus { added, changed, removed }

/// The sort line a proposed card is given: past any line a real file has, so a
/// class that does not exist yet reads after the ones that do, in the order
/// the proposal named them. Never shown — the page prints the file alone.
const int kProposedLine = 100000;

// <description>
// What a proposed card used to be, for the reader who asks "changed from
// what?": the name, file, description or surface the code still has. Only the
// fields the proposal touched are filled.
// </description>
class CardWas {
  CardWas({this.name, this.file, this.description, this.surface});

  final String? name;
  final String? file;
  final String? description;
  final List<String>? surface;

  bool get isEmpty =>
      name == null && file == null && description == null && surface == null;

  CardWas merge(CardWas other) => CardWas(
        name: name ?? other.name,
        file: file ?? other.file,
        description: description ?? other.description,
        surface: surface ?? other.surface,
      );

  Map<String, Object?> toJson() => {
        if (name != null) 'name': name,
        if (file != null) 'file': file,
        if (description != null) 'desc': description,
        if (surface != null) 'surface': surface,
      };
}

// <description>
// One ring of the onion — a depth in the architecture rather than a folder.
// Knows only its own identity; which classes land in it is decided by
// [ringFor], and where it is drawn by the layout pass.
// </description>
class CrcRing {
  const CrcRing(this.n, this.id, this.label, this.sub);

  /// 0 is the core. Dependencies may point from a higher [n] to a lower one.
  final int n;
  final String id;
  final String label;
  final String sub;

  Map<String, Object?> toJson() =>
      {'n': n, 'id': id, 'label': label, 'sub': sub};
}

/// Innermost first. The onion's rule is that a class may depend on its own
/// ring or any ring inside it, never on one outside.
const List<CrcRing> kRings = [
  CrcRing(0, 'core', 'Core',
      'Everything that is not UI: models, repositories, providers, parsing, '
          'cache, logging.'),
  CrcRing(1, 'presentation', 'Presentation',
      'Screens, dialogs, shared widgets — and the app shell that composes '
          'them.'),
];

/// The rings a folder module is drawn in once it is opened: its own small
/// onion. What lies under `src/` is the core; the public face — the barrel and
/// anything beside it — wraps it. The same rule holds: the face may reach into
/// `src/`, `src/` must never reach back out for its own door.
const List<CrcRing> kFolderRings = [
  CrcRing(0, 'src', 'Inside',
      'Under src/ — the folder\'s own business, reached only through the '
          'face.'),
  CrcRing(1, 'face', 'Public face',
      'The barrel and any file beside it: what the folder exports, and the '
          'only way in.'),
];

// <description>
// Where a class belongs, read off its path alone: which ring of the onion it
// sits in — or none at all, for dev tooling — and which folder it reads
// under. The two judgements both halves of the tool have to agree on.
// </description>
/// Which ring a class belongs to, or null when it sits outside the onion
/// altogether — dev tooling is not part of the app's architecture.
///
/// The rings are the source tree's two folders, no finer: `lib/core/` is the
/// core, `lib/presentation/` wraps it. `lib/app/` and `main.dart` compose the
/// screens into an application, so they sit in the outer ring with them —
/// a composition root that pointed inward from anywhere else would be drawn
/// red for building the UI it exists to build.
int? ringFor(String path) {
  if (!path.startsWith('lib/')) return null;
  if (path.startsWith('lib/core/')) return 0;
  return 1;
}

/// Which direction a dependency runs across the onion.
enum Flow {
  /// Toward the core — the direction the onion is built to enforce.
  inward,

  /// Within one ring. Allowed; the two classes are peers.
  lateral,

  /// Away from the core. The wrong direction, and the only thing the map
  /// draws in red.
  outward,
}

// <description>
// One CRC card: a class the codebase saw fit to describe, placed in a ring and
// carrying everything the element model could tell us about it — what it
// declares, what it inherits from outside, where it lives.
// </description>
class CrcCard {
  CrcCard({
    required this.id,
    required this.name,
    required this.kind,
    required this.badge,
    required this.ring,
    required this.feature,
    required this.file,
    required this.line,
    required this.description,
    required this.surface,
    required this.private,
  });

  /// `package:…/foo.dart#Bar` — unique across the package, stable across runs.
  final String id;
  final String name;

  /// `class`, `abstract`, `enum`, `mixin`, `extension type`.
  final String kind;

  /// The stereotype shown on the card — `widget`, `repository`, `entity`…
  final String badge;

  /// Null for classes outside the onion (dev tooling).
  final int? ring;
  final String feature;

  /// Package-relative, posix-separated: `lib/core/x.dart`.
  final String file;
  final int line;

  /// The prose lifted from the `<description>` comment.
  final String description;

  /// Public members, in declaration order — the class's advertised surface.
  final List<String> surface;
  final bool private;

  /// `extends ConsumerWidget` when the supertype is outside the atlas.
  /// Filled once card membership is known.
  String? superLabel;

  /// When this class is the `State` half of a Flutter stateful widget, the id
  /// of the widget half. The framework makes you write one component as two
  /// classes; the atlas draws both and boxes them back together.
  String? stateOf;

  /// How this card differs from the code under a proposal; null when it is
  /// exactly what the scan found.
  ChangeStatus? st;

  /// What the code still says, for the fields a proposal changed.
  CardWas? was;

  /// Filled by the layout pass.
  int x = 0;
  int y = 0;

  /// A placement the code does not have yet — an added class, or one the
  /// proposal moved to another file. Its line is a sort key, not a location.
  bool get proposedPlacement => st == ChangeStatus.added || was?.file != null;

  CrcCard copyWith({
    String? id,
    String? name,
    String? kind,
    String? badge,
    int? Function()? ring,
    String? feature,
    String? file,
    int? line,
    String? description,
    List<String>? surface,
    bool? private,
    ChangeStatus? Function()? st,
    CardWas? Function()? was,
    String? Function()? superLabel,
    String? Function()? stateOf,
  }) =>
      CrcCard(
        id: id ?? this.id,
        name: name ?? this.name,
        kind: kind ?? this.kind,
        badge: badge ?? this.badge,
        ring: ring == null ? this.ring : ring(),
        feature: feature ?? this.feature,
        file: file ?? this.file,
        line: line ?? this.line,
        description: description ?? this.description,
        surface: surface ?? this.surface,
        private: private ?? this.private,
      )
        ..st = st == null ? this.st : st()
        ..was = was == null ? this.was : was()
        ..superLabel = superLabel == null ? this.superLabel : superLabel()
        ..stateOf = stateOf == null ? this.stateOf : stateOf()
        ..x = x
        ..y = y;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'kind': kind,
        'badge': badge,
        'ring': ring,
        'feature': feature,
        'file': file,
        if (!proposedPlacement) 'line': line,
        'desc': description,
        if (superLabel != null) 'super': superLabel,
        if (stateOf != null) 'stateOf': stateOf,
        'surface': surface,
        if (private) 'private': true,
        if (st != null) 'st': st!.name,
        if (was != null && !was!.isEmpty) 'was': was!.toJson(),
        'x': x,
        'y': y,
      };
}

/// How one card reaches another. Ordered strongest-first: when two classes
/// touch in several ways at once, the strongest kind is the one drawn.
enum LinkKind {
  extends_('extends', 'inherit'),
  implements_('implements', 'inherit'),
  mixes('mixes in', 'inherit'),

  /// A file re-exporting what another declares — the barrel's one relationship
  /// to the files behind it. Drawn only inside an opened folder; the analyzer
  /// never resolves it from a declaration, the export namespace says it.
  exports('exports', 'compose'),
  holds('holds', 'compose'),
  creates('creates', 'compose'),
  takes('takes', 'use'),
  returns('returns', 'use'),
  catches('catches', 'use'),
  calls('calls', 'use'),
  mentions('mentions', 'use');

  const LinkKind(this.label, this.family);

  /// Wording for the wire label — "ItemsScreen *holds* ItemRepository".
  final String label;

  /// The wire style: `inherit`, `compose` or `use`.
  final String family;
}

// <description>
// One wire: a directed reach from one card to another, remembering every way
// the two classes touch. Judges itself against the onion's dependency rule —
// which way it flows across the rings, and how many it crosses.
// </description>
class CrcLink {
  CrcLink({
    required this.from,
    required this.to,
    required this.kinds,
    required this.fromRing,
    required this.toRing,
    this.st,
    this.judged,
  });

  final String from;
  final String to;
  final Set<LinkKind> kinds;
  final int? fromRing;
  final int? toRing;

  /// How this wire differs from the code under a proposal; null when the
  /// analyzer found it and the proposal left both ends alone.
  ChangeStatus? st;

  /// A verdict the rings alone cannot give. Inside an opened folder a wire
  /// from the outside has no ring to start from, yet it is the one wire the
  /// black box has an opinion about: through the face is the way in, straight
  /// under `src/` is the breach. Null everywhere the rings decide.
  final Flow? judged;

  /// The map key every wire is stored under: one directed pair, kinds merged.
  String get key => '$from>$to';

  LinkKind get primary => kinds.reduce((a, b) => a.index <= b.index ? a : b);

  Flow? get flow {
    if (judged != null) return judged;
    final a = fromRing;
    final b = toRing;
    if (a == null || b == null) return null;
    if (b < a) return Flow.inward;
    if (b == a) return Flow.lateral;
    return Flow.outward;
  }

  /// How many ring boundaries the dependency jumps.
  int get hops {
    final a = fromRing;
    final b = toRing;
    return a == null || b == null ? 0 : (a - b).abs();
  }

  Map<String, Object?> toJson() => {
        'from': from,
        'to': to,
        'kind': primary.label,
        'family': primary.family,
        'all': (kinds.toList()..sort((a, b) => a.index - b.index))
            .map((k) => k.label)
            .toList(),
        if (flow != null) 'flow': flow!.name,
        'hops': hops,
        if (st != null) 'st': st!.name,
      };
}

// <description>
// A file boundary: the cards one source file contributes to one ring. Dart
// lets a file declare as many classes as it likes and the atlas draws a card
// for each, so this is what puts them back inside the file they were written
// in. A file whose classes land in different rings gets one of these per ring.
// </description>
class CrcGroup {
  CrcGroup(this.file, this.ring, this.ids, {required this.split});

  /// Package-relative, posix-separated — the same string the cards carry.
  final String file;

  /// The ring these members sit in; null for the dev-tooling slab.
  final int? ring;
  final List<String> ids;

  /// True when the file's classes do not all live in this ring, so this box is
  /// one of several drawn for the same file. Worth seeing: a file that
  /// straddles a ring boundary declares classes at two different depths.
  final bool split;

  /// The basename is enough to name the box — the full path is on every card.
  String get label => file.split('/').last;

  Map<String, Object?> toJson() => {
        'file': file,
        'label': label,
        'ring': ring,
        'ids': ids,
        if (split) 'split': true,
      };
}

/// Top-level folders in the order they should read inside a ring.
const List<String> kFeatureOrder = [
  'app',
  'core',
  'presentation',
  'tool',
];

/// Which top-level folder a package-relative path belongs to. The tree is
/// flat by design, so this is the only grouping the path still carries.
String featureFor(String path) {
  if (path.startsWith('tool/')) return 'tool';
  if (path.startsWith('lib/app/') || path == 'lib/main.dart') return 'app';
  if (path.startsWith('lib/presentation/')) return 'presentation';
  return 'core';
}

/// Where a feature sorts inside a ring; anything unlisted sorts last.
int featureIndex(String feature) {
  final i = kFeatureOrder.indexOf(feature);
  return i < 0 ? kFeatureOrder.length : i;
}

/// The reading order of cards on the canvas: outermost ring last, features in
/// the order they belong to each other, and a file's cards together and in
/// source order. The layout leans on this — it boxes *consecutive* cards from
/// one file, so a file split apart here would be split apart on the page.
int compareCards(CrcCard a, CrcCard b) {
  final ring = (a.ring ?? 99) - (b.ring ?? 99);
  if (ring != 0) return ring;
  final feature = featureIndex(a.feature) - featureIndex(b.feature);
  if (feature != 0) return feature;
  final file = a.file.compareTo(b.file);
  if (file != 0) return file;
  return a.line - b.line;
}

/// A drawn ring boundary — where the layout put one of [kRings].
class RingBox {
  RingBox(this.ring, this.x, this.y, this.w, this.h, this.count);

  final CrcRing ring;
  final int x;
  final int y;
  final int w;
  final int h;
  final int count;

  Map<String, Object?> toJson() => {
        ...ring.toJson(),
        'x': x,
        'y': y,
        'w': w,
        'h': h,
        'count': count,
      };
}

/// How coarse a card is. The atlas is drawn twice from one scan: a card is a
/// whole file (or a whole core subfolder) at [Grain.module], and a single
/// class at [Grain.klass]. Same rings, same dependency rule, same red — only
/// the grain differs. An opened folder is a third kind of view, at module
/// grain but scoped to one folder — see [AtlasView.folder].
enum Grain {
  module(
    'module',
    'Modules',
    'module',
    'modules',
    'One card per file — or per core subfolder, showing only what it exports '
        '— carrying every wire the classes inside draw to somewhere outside.',
  ),
  klass(
    'class',
    'Classes',
    'class',
    'classes',
    'One card per described class — the finest grain the code offers.',
  );

  const Grain(this.id, this.label, this.noun, this.plural, this.blurb);

  final String id;
  final String label;
  final String noun;
  final String plural;
  final String blurb;

  String count(int n) => '$n ${n == 1 ? noun : plural}';
}

// <description>
// The atlas at one granularity: the cards at that altitude, the wires between
// them, and where the layout put everything. Answers the questions that depend
// on the grain — which cards sit in the onion, which files need boxing, which
// wires break the dependency rule. Scoped to one folder, it is that folder
// opened: its files as the cards, its own two rings, its neighbours outside.
// </description>
class AtlasView {
  AtlasView({
    required this.grain,
    required this.cards,
    required this.links,
    this.folder,
  });

  final Grain grain;
  final List<CrcCard> cards;
  final List<CrcLink> links;

  /// The folder module this view is the inside of — `lib/core/pdf_import` —
  /// or null for a view of the whole package. An opened folder is drawn in
  /// [kFolderRings] rather than [kRings], names itself after the folder, and
  /// shares its id with the folder's card at module grain, which is how the
  /// page knows that card can be opened.
  final String? folder;

  /// The rings this view is laid out in.
  List<CrcRing> get rings => folder == null ? kRings : kFolderRings;

  /// What the page mounts the view under. A folder view answers to the same
  /// id as the folder's card, so double-clicking the card opens it.
  String get id => folder == null ? grain.id : folderIdOf(folder!);

  /// The view the page returns to when a folder is closed; null at the top.
  String? get parent => folder == null ? null : grain.id;

  String get label => folder == null ? grain.label : '${_folderName()}/';
  String get noun => folder == null ? grain.noun : 'file';
  String get plural => folder == null ? grain.plural : 'files';
  String get blurb => folder == null
      ? grain.blurb
      : 'The inside of $folder/: one card per file, what lies under src/ at '
          'the centre and the public face around it — and, outside, only the '
          'modules that reach across the folder\'s boundary.';

  /// What the slab below the onion is called and holds.
  String get outsideLabel =>
      folder == null ? 'Outside the onion' : 'Outside the folder';
  String get outsideSub => folder == null
      ? 'dev tooling — not part of the app'
      : 'what reaches in, and what the folder reaches out to — judged on the '
          'atlas, not here';

  String _folderName() => folder!.split('/').last;

  /// Filled by the layout pass.
  List<RingBox> ringBoxes = [];
  Map<String, int> outside = {};

  Iterable<CrcCard> get inOnion => cards.where((c) => c.ring != null);

  /// Widget/State pairs, widget first. Both halves must be described for a
  /// pair to exist — a State whose widget carries no card is just a card.
  ///
  /// The two are one component the framework makes you write as two classes,
  /// so the wires between them say nothing; the page leaves them undrawn. The
  /// box around them is the file's, not theirs — they always share a file.
  List<(CrcCard, CrcCard)> get pairs {
    final byId = {for (final c in cards) c.id: c};
    return [
      for (final c in cards)
        if (c.stateOf != null && byId[c.stateOf] != null) (byId[c.stateOf]!, c),
    ];
  }

  /// One box per file per ring, for every file that declares more than one
  /// described class. A file confined to a single ring yields one group; a
  /// file that straddles rings yields one per ring — each marked `split`, so
  /// even a lone card is boxed and named when its file continues elsewhere.
  List<CrcGroup> get groups {
    final perFile = <String, List<CrcCard>>{};
    final segments = <(String, int?), List<CrcCard>>{};
    for (final card in cards) {
      perFile.putIfAbsent(card.file, () => []).add(card);
      segments.putIfAbsent((card.file, card.ring), () => []).add(card);
    }
    return [
      for (final entry in segments.entries)
        if (perFile[entry.key.$1]!.length > 1)
          CrcGroup(
            entry.key.$1,
            entry.key.$2,
            [for (final card in entry.value) card.id],
            split: perFile[entry.key.$1]!.length != entry.value.length,
          ),
    ];
  }

  Iterable<CrcLink> get onionLinks => links.where((l) => l.flow != null);

  /// Wires that break the dependency rule by pointing away from the core.
  /// These, and only these, are drawn in red. A wire a proposal removes is
  /// judged gone: the question a proposal answers is what the onion looks
  /// like afterwards.
  List<CrcLink> get violations => onionLinks
      .where((l) => l.flow == Flow.outward && l.st != ChangeStatus.removed)
      .toList();

  /// Red wires the proposal takes away — the breaches it heals.
  List<CrcLink> get healed => onionLinks
      .where((l) => l.flow == Flow.outward && l.st == ChangeStatus.removed)
      .toList();

  /// Inside an opened folder: wires from outside that land under `src/`
  /// without passing the face — the one thing a black box forbids. Empty on a
  /// whole-package view, where every judged wire starts in a ring.
  List<CrcLink> get bypasses =>
      violations.where((l) => l.fromRing == null).toList();

  Map<String, Object?> toJson() => {
        'id': id,
        'label': label,
        'noun': noun,
        'plural': plural,
        'blurb': blurb,
        if (folder != null) 'folder': folder,
        if (parent != null) 'parent': parent,
        'rings': [for (final b in ringBoxes) b.toJson()],
        'outside': {
          ...outside,
          if (outside.isNotEmpty) 'label': outsideLabel,
          if (outside.isNotEmpty) 'sub': outsideSub,
        },
        'cards': [for (final c in cards) c.toJson()],
        'pairs': [for (final p in pairs) [p.$1.id, p.$2.id]],
        'groups': [for (final g in groups) g.toJson()],
        'links': [for (final l in links) l.toJson()],
      };
}

/// The id of the card standing for a whole file. `file:` is not a package uri
/// scheme the class ids use, so a module card can never collide with one.
String moduleIdOf(String file) => 'file:$file';

// <description>
// Where a folder module begins and ends, read off a path alone: which
// subfolder of the core a file belongs to, which file is that folder's door,
// and whether a file is on the folder's public face or hidden under `src/`.
// The judgements the scan, the proposal and the fold all have to share.
// </description>
/// The folder module a file belongs to — `lib/core/pdf_import` for anything
/// under `lib/core/pdf_import/` — or null for a file lying directly in a ring
/// folder. Only the core is folded this way: a subfolder there is a module
/// with an inside and an outside, and the atlas draws it as one card.
String? folderOf(String file) {
  const core = 'lib/core/';
  if (!file.startsWith(core)) return null;
  final rest = file.substring(core.length);
  final slash = rest.indexOf('/');
  return slash < 0 ? null : '$core${rest.substring(0, slash)}';
}

/// The folder's door: the barrel named after it, so for `lib/core/pdf_import`
/// the file `lib/core/pdf_import/pdf_import.dart`. Its `<module>` comment is
/// what the folder card says, and what it exports is the folder's interface.
String barrelOf(String folder) => '$folder/${folder.split('/').last}.dart';

/// Whether a file in [folder] is part of its public face. Dart's convention:
/// anything under `src/` is the module's own business, whatever it declares.
bool isPublicIn(String file, String folder) =>
    !file.startsWith('$folder/src/');

/// The id of the card standing for a whole folder. `folder:` collides with
/// neither a class id nor a file id.
String folderIdOf(String folder) => 'folder:$folder';

/// The module-grain card a file's classes fold into: the folder's card when
/// the file sits in a folder module, the file's own card otherwise.
String homeIdOf(String file) {
  final folder = folderOf(file);
  return folder == null ? moduleIdOf(file) : folderIdOf(folder);
}

/// The barrels that ought to carry a `<module>` comment and do not — one per
/// folder that holds a described class. Listed like any other gap, because a
/// folder card with nothing to say is a card nobody has described.
List<String> folderGaps(
  Iterable<String> files,
  Map<String, ModuleDoc> modules,
) {
  final folders = {for (final f in files) folderOf(f)}.nonNulls;
  return [
    for (final folder in folders)
      if (!modules.containsKey(barrelOf(folder)))
        '${barrelOf(folder)}:<module>',
  ]..sort();
}

// <description>
// What a file says it is for — its `<module>` comment — plus, under a
// proposal, whether the file itself is new, gone or reworded. Keyed by the
// package-relative path; the only thing the module fold knows about a file
// that its classes do not carry.
// </description>
class ModuleDoc {
  ModuleDoc(this.description, {this.st, this.was});

  final String description;
  final ChangeStatus? st;
  final CardWas? was;
}

// <description>
// Folds the class view up to module altitude: one card per file, described by
// the file's own `<module>` comment — or one card per core subfolder, a black
// box named after the folder, described by its barrel and showing only what
// the folder exports — wired by every relationship the classes inside reach
// outside with. Decides nothing new — the ring, the direction of each wire
// and the red are the class view's, merged.
// </description>
/// The module-grain view of [classes]. A file appears only if [modules]
/// has a doc for it: same bargain as a class, which earns its card by being
/// described.
///
/// A subfolder of the core is one card, not one per file: the folder is a
/// module with an inside and an outside, and at this altitude only the
/// outside is drawn. Its card is named after the folder, says what the
/// barrel's `<module>` comment says, and lists as its surface what the files
/// on the folder's public face — anything not under `src/` — declare or
/// export ([exports], by file, as card ids). Wires between two classes of the
/// folder are dropped; every wire that crosses its boundary is kept.
///
/// Under a proposal the fold keeps the story straight: a file is `added` or
/// `removed` only when the proposal said so of the file, `changed` when it
/// said anything of a class inside; a folder is `added` when none of its
/// members was in it before; a merged wire is `added` or `removed` only when
/// every class wire behind it is, and `changed` when they disagree.
AtlasView moduleViewOf(
  AtlasView classes,
  Map<String, ModuleDoc> modules, {
  Map<String, Set<String>> exports = const {},
}) {
  final inside = <String, List<CrcCard>>{};
  for (final card in classes.cards) {
    inside.putIfAbsent(card.file, () => []).add(card);
  }

  // A file inside a folder module is not a card of its own — the folder is.
  final described = [
    for (final file in inside.keys)
      if (folderOf(file) == null && modules.containsKey(file)) file,
  ];
  final folders = <String, List<String>>{};
  for (final file in inside.keys) {
    final folder = folderOf(file);
    if (folder != null) folders.putIfAbsent(folder, () => []).add(file);
  }
  // `model.dart` twice on one canvas names neither of them. A basename that is
  // unique is left alone; one that is not takes the directory it sits in, which
  // is the smallest thing that tells the two apart.
  final basenames = <String, int>{};
  for (final file in described) {
    final base = file.split('/').last;
    basenames[base] = (basenames[base] ?? 0) + 1;
  }
  String nameOf(String file) {
    final parts = file.split('/');
    final base = parts.last;
    return basenames[base]! > 1 && parts.length > 1
        ? '${parts[parts.length - 2]}/$base'
        : base;
  }

  final cards = <String, CrcCard>{};
  for (final file in described) {
    final members = inside[file]!;
    cards[moduleIdOf(file)] = _fileCardOf(
      file,
      nameOf(file),
      members,
      modules[file]!,
      ring: members.first.ring,
    );
  }

  for (final entry in folders.entries) {
    final folder = entry.key;
    final files = entry.value;
    final members = [for (final f in files) ...inside[f]!];
    final doc = modules[barrelOf(folder)];

    // Every file the folder is known to hold — through a card or a `<module>`
    // comment — so the barrel counts even though it declares nothing.
    final known = {
      ...files,
      for (final f in [...modules.keys, ...exports.keys])
        if (folderOf(f) == folder) f,
    };

    // The interface: whatever the files on the folder's public face declare
    // or export, in card order. A file under `src/` is nobody's interface,
    // however public its classes are.
    List<CrcCard> face(Iterable<CrcCard> pool) {
      final ids = <String>{};
      for (final f in known) {
        if (!isPublicIn(f, folder)) continue;
        ids.addAll(exports[f] ??
            [
              for (final m in inside[f] ?? const <CrcCard>[])
                if (!m.private) m.id,
            ]);
      }
      return [
        for (final m in pool)
          if (ids.contains(m.id) && !m.private) m,
      ];
    }

    final living =
        members.where((m) => m.st != ChangeStatus.removed).toList();
    final present = members.where((m) => m.st != ChangeStatus.added).toList();
    final shown = living.isEmpty ? members : living;
    final surface = _surfaceOf(face(shown));
    final surfaceBefore = _surfaceOf(face(present), before: true);

    // A member was in the folder before the proposal unless the proposal put
    // it there — by adding it, or by moving it in from a file elsewhere.
    bool wasHere(CrcCard m) =>
        m.st != ChangeStatus.added &&
        folderOf(m.was?.file ?? m.file) == folder;
    final touched = doc?.st != null || members.any((m) => m.st != null);
    final ChangeStatus? st;
    if (!members.any(wasHere) &&
        (doc == null || doc.st == ChangeStatus.added)) {
      st = ChangeStatus.added;
    } else if (members.every((m) => m.st == ChangeStatus.removed) &&
        (doc == null || doc.st == ChangeStatus.removed)) {
      st = ChangeStatus.removed;
    } else {
      st = touched ? ChangeStatus.changed : null;
    }

    var was = doc?.was ?? CardWas();
    if (st == ChangeStatus.changed &&
        surface.join(' | ') != surfaceBefore.join(' | ')) {
      was = was.merge(CardWas(surface: surfaceBefore));
    }

    cards[folderIdOf(folder)] = CrcCard(
      id: folderIdOf(folder),
      name: folder.split('/').last,
      kind: 'folder',
      badge: '${known.length} ${known.length == 1 ? 'file' : 'files'}',
      ring: members.first.ring,
      feature: members.first.feature,
      file: '$folder/',
      line: 1,
      description: doc?.description ??
          'No description yet: ${barrelOf(folder)} carries no <module> '
              'comment saying what the folder is for.',
      surface: surface,
      // A folder that exports nothing is an implementation detail of
      // whatever imports it, and reads as one — greyed, like a private class.
      private: surface.isEmpty,
    )
      ..superLabel = surface.join(' · ')
      ..st = st
      ..was = was.isEmpty ? null : was;
  }

  final home = {for (final c in classes.cards) c.id: homeIdOf(c.file)};
  return AtlasView(
    grain: Grain.module,
    cards: cards.values.toList()..sort(compareCards),
    links: _foldLinks(classes.links, cards, (link) {
      final from = home[link.from];
      final to = home[link.to];
      return from == null || to == null ? null : (from, to);
    }),
  );
}

// <description>
// Opens one folder module: the view a reader lands in after double-clicking
// its black-box card. Every file in the folder is a card — what lies under
// `src/` at the centre, the public face around it — wired by the file-to-file
// relationships inside, by what each face file re-exports, and by every wire
// that crosses the folder's boundary. A wire from outside is routed to the
// face file the importer actually imports — the door it came through — and
// lands under `src/` only when the importer reaches there directly, which is
// the one thing the view draws in red.
// </description>
/// The inside of [folder], at module grain. The cards are its files, all of
/// them: one with a `<module>` comment says what it says, one without shows a
/// placeholder — inside a box, the fact that a file exists is structure. Files
/// under `src/` sit in ring 0, the rest in ring 1; the modules outside that
/// touch the folder sit on the slab, copied from [neighbours] (the module
/// view) with no ring, so nothing about them is judged here.
///
/// Wires between two files of the folder keep their kinds and are judged by
/// the folder's own onion: face into `src/` is inward, `src/` back out to the
/// face is red. A face file that re-exports another file's classes draws an
/// `exports` wire to it, read off [exports]. A class wire from outside is
/// routed by [imports]: if the importing file imports the target's file it
/// lands there — under `src/`, red — otherwise on a face file it imports that
/// exports the target, the barrel first; with no import record, on any such
/// door. Wires the folder draws to the outside are kept and left unjudged.
AtlasView folderViewOf(
  AtlasView classes,
  Map<String, ModuleDoc> modules,
  String folder, {
  required AtlasView neighbours,
  Map<String, Set<String>> exports = const {},
  Map<String, Set<String>> imports = const {},
}) {
  final byId = {for (final c in classes.cards) c.id: c};
  final inside = <String, List<CrcCard>>{};
  for (final card in classes.cards) {
    inside.putIfAbsent(card.file, () => []).add(card);
  }
  bool isInside(String file) => folderOf(file) == folder;

  // Every file the folder is known to hold: through a card, a `<module>`
  // comment, or an export record — the scan writes one for every unit it read.
  final files = {
    for (final f in [...inside.keys, ...modules.keys, ...exports.keys])
      if (isInside(f)) f,
  }.toList()
    ..sort();
  final barrel = barrelOf(folder);

  final basenames = <String, int>{};
  for (final file in files) {
    final base = file.split('/').last;
    basenames[base] = (basenames[base] ?? 0) + 1;
  }
  String nameOf(String file) => basenames[file.split('/').last]! > 1
      ? file.substring(folder.length + 1)
      : file.split('/').last;

  // What a file re-exports from elsewhere, as cards, in card order.
  List<CrcCard> reExportsOf(String file) => [
        for (final id in exports[file] ?? const <String>{})
          if (byId[id] != null && byId[id]!.file != file) byId[id]!,
      ]..sort(compareCards);

  final cards = <String, CrcCard>{};
  for (final file in files) {
    final members = inside[file] ?? const <CrcCard>[];
    final doc = modules[file] ??
        ModuleDoc('No description yet: $file carries no <module> comment '
            'saying what it is for.');
    cards[moduleIdOf(file)] = _fileCardOf(
      file,
      nameOf(file),
      members,
      doc,
      ring: isPublicIn(file, folder) ? 1 : 0,
      exports: reExportsOf(file),
      badge: members.isEmpty ? (file == barrel ? 'barrel' : 'exports') : null,
    );
  }

  // The doors a class can be reached through: the face files that export it,
  // the barrel first.
  List<String> doorsTo(CrcCard target) => [
        for (final f in files)
          if (f != target.file &&
              isPublicIn(f, folder) &&
              (exports[f] ?? const <String>{}).contains(target.id))
            f,
      ]..sort((a, b) => a == barrel ? -1 : (b == barrel ? 1 : a.compareTo(b)));

  // Where a wire from [importer] to [target], a class in the folder, lands.
  String landingOf(String importer, CrcCard target) {
    final doors = doorsTo(target);
    final imported = imports[importer];
    if (imported == null) return doors.firstOrNull ?? target.file;
    if (imported.contains(target.file)) return target.file;
    return doors.where(imported.contains).firstOrNull ??
        doors.firstOrNull ??
        target.file;
  }

  // Both ends of a class wire, once the folder is open; null for a wire that
  // never touches the folder. Wires between two files of the folder are
  // file-to-file; wires from outside are routed through the door they used.
  final home = {for (final c in classes.cards) c.id: homeIdOf(c.file)};
  (String, String)? route(CrcLink link) {
    final a = byId[link.from];
    final b = byId[link.to];
    if (a == null || b == null) return null;
    final aIn = isInside(a.file);
    final bIn = isInside(b.file);
    if (!aIn && !bIn) return null;
    if (aIn) return (moduleIdOf(a.file), bIn ? moduleIdOf(b.file) : home[b.id]!);
    return (home[a.id]!, moduleIdOf(landingOf(a.file, b)));
  }

  // The neighbours: whichever module cards the routed wires reach, brought in
  // off the module view with no ring — the slab is not judged.
  final outside = {for (final c in neighbours.cards) c.id: c};
  for (final link in classes.links) {
    final ends = route(link);
    if (ends == null) continue;
    for (final id in [ends.$1, ends.$2]) {
      if (cards.containsKey(id)) continue;
      final card = outside[id];
      if (card != null) cards[id] = card.copyWith(ring: () => null);
    }
  }

  // The black box's own rule, for the wires the rings cannot judge: from the
  // outside, the face is the way in and `src/` is the breach. What the folder
  // reaches out to is the atlas's business.
  Flow? judge(CrcCard from, CrcCard to) {
    if (from.ring != null || to.ring == null) return null;
    return to.ring == 1 ? Flow.inward : Flow.outward;
  }

  final links = {
    for (final l in _foldLinks(classes.links, cards, route, judge: judge))
      l.key: l,
  };

  // What each face file re-exports, as a wire to the file that declares it.
  for (final file in files) {
    if (!isPublicIn(file, folder)) continue;
    final from = cards[moduleIdOf(file)]!;
    for (final target in reExportsOf(file)) {
      if (!isInside(target.file)) continue;
      final to = cards[moduleIdOf(target.file)]!;
      final key = '${from.id}>${to.id}';
      final existing = links[key];
      if (existing != null) {
        existing.kinds.add(LinkKind.exports);
        continue;
      }
      final gone = from.st == ChangeStatus.removed ||
          to.st == ChangeStatus.removed ||
          target.st == ChangeStatus.removed;
      final fresh = from.st == ChangeStatus.added ||
          to.st == ChangeStatus.added ||
          target.st == ChangeStatus.added;
      links[key] = CrcLink(
        from: from.id,
        to: to.id,
        kinds: {LinkKind.exports},
        fromRing: from.ring,
        toRing: to.ring,
        st: gone
            ? ChangeStatus.removed
            : fresh
                ? ChangeStatus.added
                : null,
      );
    }
  }

  return AtlasView(
    grain: Grain.module,
    folder: folder,
    cards: cards.values.toList()..sort(compareCards),
    links: links.values.toList()
      ..sort((a, b) => '${a.from}${a.to}'.compareTo('${b.from}${b.to}')),
  );
}

/// What a run of members adds up to on a file's card. Asked for the "before",
/// a member the proposal renamed or reworded answers with what the code still
/// says.
List<String> _surfaceOf(Iterable<CrcCard> members, {bool before = false}) => [
      for (final m in members)
        if (m.kind == 'library')
          ...(before ? m.was?.surface ?? m.surface : m.surface)
        else if (before)
          m.was?.name ?? m.name
        else
          m.name,
    ];

/// The card standing for one file at module grain: named [name], saying what
/// [doc] says, declaring what its [members] add up to — or, for a file that
/// declares nothing of its own, what it re-[exports]. Under a proposal the
/// card is `added` or `removed` only when the proposal said so of the file,
/// `changed` when it said anything of a class inside, and keeps what the code
/// still declares beside what it will.
CrcCard _fileCardOf(
  String file,
  String name,
  List<CrcCard> members,
  ModuleDoc doc, {
  required int? ring,
  List<CrcCard> exports = const [],
  String? badge,
}) {
  // What the file will declare once the proposal is real; what it declares
  // today is kept beside it when the two differ.
  final living = members.where((m) => m.st != ChangeStatus.removed).toList();
  final present = members.where((m) => m.st != ChangeStatus.added).toList();
  // A file the proposal empties out is still drawn with what it declared —
  // struck through — rather than as a blank card.
  final shown = living.isEmpty ? members : living;
  final surface = _surfaceOf(shown.isEmpty ? exports : shown);
  final surfaceBefore =
      _surfaceOf(present.isEmpty ? exports : present, before: true);
  final touched = members.any((m) => m.st != null);

  var was = doc.was ?? CardWas();
  // A file that is new or gone has no "before" worth showing; one that
  // stays but declares something different does.
  if (doc.st == null &&
      touched &&
      surface.join(' | ') != surfaceBefore.join(' | ')) {
    was = was.merge(CardWas(surface: surfaceBefore));
  }

  return CrcCard(
    id: moduleIdOf(file),
    name: name,
    kind: 'module',
    badge: badge ?? _moduleBadge(shown),
    ring: ring,
    feature: members.isEmpty ? featureFor(file) : members.first.feature,
    file: file,
    line: 1,
    description: doc.description,
    surface: surface,
    // A file that declares nothing public is an implementation detail of
    // whatever imports it, and reads as one — greyed, like a private class.
    private: shown.isEmpty ? exports.isEmpty : shown.every((m) => m.private),
  )
    ..superLabel = surface.join(' · ')
    ..st = doc.st ?? (touched ? ChangeStatus.changed : null)
    ..was = was.isEmpty ? null : was;
}

/// Merges class wires into card wires. [route] names the two cards a class
/// wire runs between once folded, or null for a wire that is not drawn at
/// this altitude; a wire from a card to itself has nothing left to say and is
/// dropped, as is one whose ends [cards] does not hold. Kinds merge; the
/// status merges per [_mergedStatus]; [judge] may overrule the rings' verdict
/// on a pair of cards.
List<CrcLink> _foldLinks(
  Iterable<CrcLink> classLinks,
  Map<String, CrcCard> cards,
  (String, String)? Function(CrcLink link) route, {
  Flow? Function(CrcCard from, CrcCard to)? judge,
}) {
  final links = <String, CrcLink>{};
  final statuses = <String, Set<ChangeStatus?>>{};
  for (final link in classLinks) {
    final ends = route(link);
    if (ends == null) continue;
    final (from, to) = ends;
    if (from == to) continue;
    final a = cards[from];
    final b = cards[to];
    if (a == null || b == null) continue;
    links
        .putIfAbsent(
          '$from>$to',
          () => CrcLink(
            from: from,
            to: to,
            kinds: {},
            fromRing: a.ring,
            toRing: b.ring,
            judged: judge?.call(a, b),
          ),
        )
        .kinds
        .addAll(link.kinds);
    statuses.putIfAbsent('$from>$to', () => {}).add(link.st);
  }
  for (final link in links.values) {
    link.st = _mergedStatus(statuses[link.key]!);
  }
  return links.values.toList()
    ..sort((a, b) => '${a.from}${a.to}'.compareTo('${b.from}${b.to}'));
}

/// The status of a wire made of several: new only if all of them are, gone
/// only if all of them are, untouched only if none was — anything else is a
/// wire that will still be there, carrying something different.
ChangeStatus? _mergedStatus(Set<ChangeStatus?> parts) =>
    parts.length == 1 ? parts.single : ChangeStatus.changed;

/// What a module card says it is: how many classes it holds, or that it holds
/// none and is a page of functions. A count is a fact; a stereotype picked out
/// of the members would be a judgement, and the atlas does not make those.
String _moduleBadge(List<CrcCard> members) {
  final classes = members.where((m) => m.kind != 'library').length;
  return classes == 0 ? 'functions' : Grain.klass.count(classes);
}

// <description>
// The whole scanned graph, at both granularities: the same described code
// folded into one card per file and one card per class, plus the tally of what
// was passed over. The single value the scanner hands to the renderer.
// </description>
class Atlas {
  Atlas({
    required this.views,
    required this.undescribed,
    required this.filesScanned,
    this.proposal,
  });

  /// Coarsest first — the order the page offers them in, and the first is what
  /// it opens on. The opened folders follow the two whole-package views; the
  /// page reaches those by double-click, not from the granularity switch.
  final List<AtlasView> views;

  /// Classes, libraries and files that carry no description — the gap the tool
  /// is measuring.
  final List<String> undescribed;
  final int filesScanned;

  /// The proposal drawn over the code, or null for the plain atlas.
  final ProposalMeta? proposal;

  /// The whole-package view at [grain]; an opened folder is never this.
  AtlasView view(Grain grain) =>
      views.firstWhere((v) => v.grain == grain && v.folder == null);

  /// One view per folder module — the inside of each black box.
  Iterable<AtlasView> get folders => views.where((v) => v.folder != null);

  /// The finest view is the one the gate judges: a red wire between two files
  /// is only ever a red wire between two classes, seen from further away.
  AtlasView get classes => view(Grain.klass);
  AtlasView get modules => view(Grain.module);

  String toJsonString() => const JsonEncoder.withIndent('  ').convert({
        'views': [for (final v in views) v.toJson()],
        'card': {'w': kCardW, 'h': kCardH},
        if (proposal != null) 'proposal': proposal!.toJson(),
      });
}

// <description>
// What the page says about the proposal it is drawing: its title, the
// paragraph that argues for it, where the file lives, and the one number that
// judges it — how many red wires the onion has before and after.
// </description>
class ProposalMeta {
  ProposalMeta({
    required this.title,
    required this.intro,
    required this.source,
    required this.breachesBefore,
    required this.breachesAfter,
  });

  final String title;
  final String intro;

  /// Repository-relative path of the `.proposal.yaml`, for the rail.
  final String source;
  final int breachesBefore;
  final int breachesAfter;

  Map<String, Object?> toJson() => {
        'title': title,
        'intro': intro,
        'source': source,
        'breaches': {'before': breachesBefore, 'after': breachesAfter},
      };
}

// <description>
// One wire a proposal adds or removes between two whole files. A class wire
// folds up into a file wire by itself; this is the wire with no class behind
// it, so it is drawn at module grain only, after the fold.
// </description>
class WireDelta {
  WireDelta({
    required this.from,
    required this.to,
    required this.remove,
    this.kind,
  });

  /// Card ids — module ids here, class ids when a proposal holds one at
  /// class grain before it reaches the fold.
  final String from;
  final String to;
  final bool remove;

  /// Null on a removal.
  final LinkKind? kind;

  String get key => '$from>$to';
}

// <description>
// What one scan of the package found, before it is folded: the class view,
// the module comment of every file, the tally of what carries no description.
// The seam a proposal is applied at — and the only shape that can be folded
// into the atlas the page draws.
// </description>
class ScanResult {
  ScanResult({
    required this.classes,
    required this.modules,
    required this.undescribed,
    required this.filesScanned,
    this.exports = const {},
    this.imports = const {},
    this.moduleWires = const [],
  });

  final AtlasView classes;

  /// `<module>` comments by package-relative path.
  final Map<String, ModuleDoc> modules;
  final List<String> undescribed;
  final int filesScanned;

  /// What each file's public namespace makes visible, as card ids — its own
  /// public declarations and whatever it re-exports. This is how a barrel
  /// that declares nothing still says what its folder's interface is.
  final Map<String, Set<String>> exports;

  /// Which files of the package each file imports, by package-relative path.
  /// An opened folder reads off this which door an outsider came through —
  /// the barrel, or a straight import of something under `src/`.
  final Map<String, Set<String>> imports;

  /// File-to-file wires a proposal added or removed; empty for a plain scan.
  /// Drawn on the module view only: a folder's inside has no card for the
  /// folder, so a wire naming the folder has nowhere to land there.
  final List<WireDelta> moduleWires;

  /// Folds the class view into the views the page draws: the two of the whole
  /// package, then one for the inside of every folder module.
  Atlas toAtlas({ProposalMeta? proposal}) {
    final modulesView = moduleViewOf(classes, modules, exports: exports);
    _applyWires(modulesView, moduleWires);
    final folders = {for (final c in classes.cards) folderOf(c.file)}.nonNulls
        .toList()
      ..sort();
    return Atlas(
      views: [
        modulesView,
        classes,
        for (final folder in folders)
          folderViewOf(
            classes,
            modules,
            folder,
            neighbours: modulesView,
            exports: exports,
            imports: imports,
          ),
      ],
      undescribed: undescribed,
      filesScanned: filesScanned,
      proposal: proposal,
    );
  }
}

/// Puts [deltas] onto [view]: a removal marks the wire gone, an addition draws
/// one that was never there. The proposal has already checked both ends exist.
void _applyWires(AtlasView view, List<WireDelta> deltas) {
  if (deltas.isEmpty) return;
  final byId = {for (final c in view.cards) c.id: c};
  final byKey = {for (final l in view.links) l.key: l};
  for (final d in deltas) {
    final existing = byKey[d.key];
    if (d.remove) {
      existing?.st = ChangeStatus.removed;
      continue;
    }
    if (existing != null) {
      existing.kinds.add(d.kind!);
      continue;
    }
    final from = byId[d.from];
    final to = byId[d.to];
    if (from == null || to == null) continue;
    final link = CrcLink(
      from: d.from,
      to: d.to,
      kinds: {d.kind!},
      fromRing: from.ring,
      toRing: to.ring,
      st: ChangeStatus.added,
    );
    byKey[link.key] = link;
    view.links.add(link);
  }
  view.links.sort((a, b) => '${a.from}${a.to}'.compareTo('${b.from}${b.to}'));
}
