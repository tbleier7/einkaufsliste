// <module>
// A proposed change to the architecture, read from a `.proposal.yaml` and laid
// over one scan: which classes, files and wires it adds, removes, moves or
// rewords. Applied at class grain before the fold, so module grain follows by
// itself — and every wire is re-judged against the rings the proposal puts
// its ends in, which is how a preview can show a red wire healed or made.
// </module>
//
// The proposal names things by address: `lib/core/foo.dart` is a file (a module
// card), `lib/core/foo.dart#Bar` a class in it, `lib/core/foo.dart#<functions>`
// the file's top-level functions. Entries apply in document order, each one
// resolved against the graph as the ones before it left it — so a class can be
// moved and then reworded at its new address, and wires name the after-state.
//
// A file entry may carry `exports:` — the addresses (files or classes) its
// public namespace makes visible. That is how a proposed barrel, which
// declares nothing, says what its folder module's interface is.
//
// Nothing here touches the analyzer: the scan is a value, and a proposal is a
// pure function over it. That is what lets a test build a five-card scan by
// hand and check every verb in milliseconds.
library;

import 'package:yaml/yaml.dart';

import 'model.dart';

const Set<String> _classKinds = {
  'class',
  'abstract',
  'enum',
  'mixin',
  'extension type',
};

const String _functions = '<functions>';

final RegExp _className = RegExp(r'^_?[A-Za-z]\w*$');

// <description>
// Every reason a proposal could not be read or applied, gathered into one
// throw so the author fixes the file once rather than one line per run.
// </description>
class ProposalException implements Exception {
  ProposalException(this.problems);

  final List<String> problems;

  @override
  String toString() => problems.join('\n');
}

// <description>
// One place in the codebase as a proposal names it — a file, or a class or
// the top-level functions in one — and the card id the atlas knows it by.
// </description>
class Address {
  Address(this.file, this.name);

  /// `lib/core/foo.dart`, package-relative and posix.
  final String file;

  /// A class name, `<functions>`, or null for the file itself.
  final String? name;

  bool get isModule => name == null;

  /// Null when the text is not an address the atlas can resolve — only
  /// `lib/…dart` files can be named, because only they have `package:` ids.
  static Address? tryParse(String text) {
    final hash = text.indexOf('#');
    final file = hash < 0 ? text : text.substring(0, hash);
    final name = hash < 0 ? null : text.substring(hash + 1);
    if (!file.startsWith('lib/') || !file.endsWith('.dart')) return null;
    if (name != null && name != _functions && !_className.hasMatch(name)) {
      return null;
    }
    return Address(file, name);
  }

  String id(String package) => name == null
      ? moduleIdOf(file)
      : 'package:$package/${file.substring('lib/'.length)}#$name';

  @override
  String toString() => name == null ? file : '$file#$name';
}

enum Verb { add, remove, move, rename, change }

// <description>
// One thing the proposal says about a file: it appears, disappears, takes a
// new path, says something new about what it is for, or exports something
// different — the last being how a barrel names its folder's interface.
// </description>
class FileDelta {
  FileDelta(this.verb, this.file, {this.to, this.module, this.exports});

  final Verb verb;
  final String file;

  /// The new path, on a rename.
  final String? to;

  /// The `<module>` text, on an add or a change.
  final String? module;

  /// What the file exports, on an add or a change: files (every public card
  /// in them) or single classes. Null leaves the scan's answer alone.
  final List<Address>? exports;
}

// <description>
// One thing the proposal says about a class or a file's functions: a card
// that appears or disappears, moves to another file, takes a new name, or
// reads differently — with whichever of its fields the author rewrote.
// </description>
class ClassDelta {
  ClassDelta(
    this.verb,
    this.at, {
    this.to,
    this.kind,
    this.badge,
    this.superLabel,
    this.description,
    this.surface,
  });

  final Verb verb;
  final Address at;

  /// The target file on a move; the new name on a rename.
  final String? to;
  final String? kind;
  final String? badge;
  final String? superLabel;
  final String? description;
  final List<String>? surface;
}

// <description>
// One wire the proposal draws or erases, by the addresses of its two ends.
// Both ends are classes, or both are files; the grain decides where it lands.
// </description>
class WireSpec {
  WireSpec(this.from, this.to, {required this.remove, this.kind});

  final Address from;
  final Address to;
  final bool remove;
  final LinkKind? kind;
}

// <description>
// A `.proposal.yaml` as data: the title and argument the page shows, and the
// file, class and wire deltas in the order they are to be applied. Knows the
// package name, so it can turn every address into the id a card carries.
// </description>
class Proposal {
  Proposal({
    required this.title,
    required this.intro,
    required this.package,
    required this.source,
    required this.files,
    required this.classes,
    required this.wires,
  });

  /// Reads a proposal, or throws a [ProposalException] naming every fault.
  factory Proposal.parse(
    String yaml, {
    required String package,
    required String source,
  }) {
    final problems = <String>[];
    final Object? doc;
    try {
      doc = loadYaml(yaml);
    } on YamlException catch (e) {
      throw ProposalException(['not valid YAML: ${e.message}']);
    }
    if (doc is! YamlMap) {
      throw ProposalException(['the document must be a map']);
    }
    final root = doc;

    String? text(YamlMap m, String key, String where, {bool required = true}) {
      final v = m[key];
      if (v == null) {
        if (required) problems.add('$where: `$key` is required');
        return null;
      }
      if (v is! String) {
        problems.add('$where: `$key` must be text');
        return null;
      }
      return v;
    }

    List<String>? strings(YamlMap m, String key, String where) {
      final v = m[key];
      if (v == null) return null;
      if (v is! YamlList || v.any((e) => e is! String)) {
        problems.add('$where: `$key` must be a list of text');
        return null;
      }
      return v.cast<String>().toList();
    }

    Address? address(Object? v, String where, {bool? module}) {
      if (v is! String) {
        problems.add('$where: an address is required');
        return null;
      }
      final a = Address.tryParse(v);
      if (a == null) {
        problems.add('$where: "$v" is not an address — expected '
            '`lib/….dart`, `lib/….dart#Name` or `lib/….dart#<functions>`');
        return null;
      }
      if (module == true && !a.isModule) {
        problems.add('$where: "$v" names a class, expected a file');
        return null;
      }
      if (module == false && a.isModule) {
        problems.add('$where: "$v" names a file, expected a class');
        return null;
      }
      return a;
    }

    /// The one verb an entry carries, or null (and a problem) otherwise.
    (Verb, Object?)? verbOf(Object? entry, Set<Verb> allowed, String where) {
      if (entry is! YamlMap) {
        problems.add('$where: each entry must be a map with one verb key');
        return null;
      }
      final found = [
        for (final v in allowed)
          if (entry.containsKey(v.name)) v,
      ];
      if (found.length != 1) {
        problems.add('$where: exactly one of '
            '${allowed.map((v) => '`${v.name}`').join(', ')} is required');
        return null;
      }
      return (found.single, entry[found.single.name]);
    }

    YamlMap? map(Object? v, String where) {
      if (v is! YamlMap) {
        problems.add('$where: expected a map');
        return null;
      }
      return v;
    }

    final title = text(root, 'title', 'top level');
    final intro = text(root, 'intro', 'top level');
    for (final key in root.keys) {
      if (!const {'title', 'intro', 'files', 'classes', 'wires'}
          .contains(key)) {
        problems.add('top level: unknown key `$key`');
      }
    }

    List<Object?> section(String key) {
      final v = root[key];
      if (v == null) return const [];
      if (v is! YamlList) {
        problems.add('`$key` must be a list');
        return const [];
      }
      return v.toList();
    }

    /// The `exports:` list of a file entry — addresses, each a file or a
    /// class — or null when the entry has none.
    List<Address>? exportsOf(YamlMap m, String where) {
      final v = m['exports'];
      if (v == null) return null;
      if (v is! YamlList) {
        problems.add('$where: `exports` must be a list of addresses');
        return null;
      }
      final found = <Address>[];
      for (final (j, item) in v.indexed) {
        final a = address(item, '$where exports[$j]');
        if (a != null) found.add(a);
      }
      return found;
    }

    final files = <FileDelta>[];
    for (final (i, entry) in section('files').indexed) {
      final where = 'files[$i]';
      final v = verbOf(
        entry,
        {Verb.add, Verb.remove, Verb.rename, Verb.change},
        where,
      );
      if (v == null) continue;
      final (verb, value) = v;
      final m = entry! as YamlMap;
      switch (verb) {
        case Verb.add:
          final a = address(value, '$where add', module: true);
          final module = text(m, 'module', '$where add');
          final exports = exportsOf(m, '$where add');
          if (a != null && module != null) {
            files.add(
              FileDelta(verb, a.file, module: module, exports: exports),
            );
          }
        case Verb.remove:
          final a = address(value, '$where remove', module: true);
          if (a != null) files.add(FileDelta(verb, a.file));
        case Verb.rename:
          final r = map(value, '$where rename');
          if (r == null) continue;
          final from = address(r['from'], '$where rename.from', module: true);
          final to = address(r['to'], '$where rename.to', module: true);
          if (from != null && to != null) {
            files.add(FileDelta(verb, from.file, to: to.file));
          }
        case Verb.change:
          final c = map(value, '$where change');
          if (c == null) continue;
          final a = address(c['file'], '$where change.file', module: true);
          final module = text(c, 'module', '$where change', required: false);
          final exports = exportsOf(c, '$where change');
          if (module == null && exports == null) {
            problems.add('$where change: nothing to change — give `module`, '
                '`exports` or both');
            continue;
          }
          if (a != null) {
            files.add(
              FileDelta(verb, a.file, module: module, exports: exports),
            );
          }
        case Verb.move:
          break;
      }
    }

    final classes = <ClassDelta>[];
    for (final (i, entry) in section('classes').indexed) {
      final where = 'classes[$i]';
      final v = verbOf(entry, Verb.values.toSet(), where);
      if (v == null) continue;
      final (verb, value) = v;
      final m = entry! as YamlMap;
      switch (verb) {
        case Verb.add:
          final a = address(value, '$where add', module: false);
          if (a == null) continue;
          final kind = text(m, 'kind', '$where add', required: false);
          if (kind != null && !_classKinds.contains(kind)) {
            problems.add('$where add: kind "$kind" is not one of '
                '${_classKinds.map((k) => '`$k`').join(', ')}');
          }
          if (kind != null && a.name == _functions) {
            problems.add(
              "$where add: `kind` does not apply to a file's functions",
            );
          }
          final description = text(m, 'description', '$where add');
          if (description == null) continue;
          classes.add(ClassDelta(
            verb,
            a,
            kind: kind,
            badge: text(m, 'badge', '$where add', required: false),
            superLabel: text(m, 'super', '$where add', required: false),
            description: description,
            surface: strings(m, 'surface', '$where add'),
          ));
        case Verb.remove:
          final a = address(value, '$where remove', module: false);
          if (a != null) classes.add(ClassDelta(verb, a));
        case Verb.move:
          final mv = map(value, '$where move');
          if (mv == null) continue;
          final a = address(mv['class'], '$where move.class', module: false);
          final to = address(mv['to'], '$where move.to', module: true);
          if (a != null && to != null) {
            classes.add(ClassDelta(verb, a, to: to.file));
          }
        case Verb.rename:
          final r = map(value, '$where rename');
          if (r == null) continue;
          final a = address(r['class'], '$where rename.class', module: false);
          final to = text(r, 'to', '$where rename');
          if (to != null && !_className.hasMatch(to)) {
            problems.add('$where rename: "$to" is not a class name');
            continue;
          }
          if (a != null && to != null) {
            if (a.name == _functions) {
              problems.add("$where rename: a file's functions have no name "
                  'to change — rename the file instead');
              continue;
            }
            classes.add(ClassDelta(verb, a, to: to));
          }
        case Verb.change:
          final c = map(value, '$where change');
          if (c == null) continue;
          final a = address(c['class'], '$where change.class', module: false);
          if (a == null) continue;
          final delta = ClassDelta(
            verb,
            a,
            badge: text(c, 'badge', '$where change', required: false),
            superLabel: text(c, 'super', '$where change', required: false),
            description:
                text(c, 'description', '$where change', required: false),
            surface: strings(c, 'surface', '$where change'),
          );
          if (delta.badge == null &&
              delta.superLabel == null &&
              delta.description == null &&
              delta.surface == null) {
            problems.add('$where change: nothing to change — give one of '
                '`description`, `surface`, `badge`, `super`');
            continue;
          }
          classes.add(delta);
      }
    }

    final wires = <WireSpec>[];
    for (final (i, entry) in section('wires').indexed) {
      final where = 'wires[$i]';
      final v = verbOf(entry, {Verb.add, Verb.remove}, where);
      if (v == null) continue;
      final (verb, value) = v;
      final w = map(value, '$where ${verb.name}');
      if (w == null) continue;
      final from = address(w['from'], '$where ${verb.name}.from');
      final to = address(w['to'], '$where ${verb.name}.to');
      if (from == null || to == null) continue;
      if (from.isModule != to.isModule) {
        problems.add('$where ${verb.name}: "$from" and "$to" are not the same '
            'grain — a wire joins two classes or two files');
        continue;
      }
      LinkKind? kind;
      if (verb == Verb.add) {
        final label = text(w, 'kind', '$where add', required: false) ?? 'calls';
        kind = LinkKind.values.where((k) => k.label == label).firstOrNull;
        if (kind == null) {
          problems.add('$where add: kind "$label" is not one of '
              '${LinkKind.values.map((k) => '`${k.label}`').join(', ')}');
          continue;
        }
      } else if (w.containsKey('kind')) {
        problems.add('$where remove: `kind` does not apply — the whole wire '
            'goes');
        continue;
      }
      wires.add(WireSpec(from, to, remove: verb == Verb.remove, kind: kind));
    }

    if (problems.isNotEmpty) throw ProposalException(problems);
    return Proposal(
      title: title!,
      intro: intro!,
      package: package,
      source: source,
      files: files,
      classes: classes,
      wires: wires,
    );
  }

  final String title;
  final String intro;

  /// The pubspec name, which every class id starts with.
  final String package;

  /// Repository-relative path of the file, for the page.
  final String source;
  final List<FileDelta> files;
  final List<ClassDelta> classes;
  final List<WireSpec> wires;
}

// <description>
// Lays one proposal over one scan and returns the scan as the proposal would
// leave it: every card and wire marked added, changed or removed, every wire
// re-judged against the rings its ends now sit in. Pure — the scan it was
// given is untouched, so before and after can be compared.
// </description>
/// Applies [proposal] to [scan]. Throws a [ProposalException] listing every
/// address that does not resolve and every addition that already exists.
ScanResult applyProposal(ScanResult scan, Proposal proposal) {
  final problems = <String>[];
  final package = proposal.package;

  final cards = <String, CrcCard>{
    for (final c in scan.classes.cards) c.id: c.copyWith(),
  };
  final modules = Map<String, ModuleDoc>.of(scan.modules);
  final exports = <String, Set<String>>{
    for (final e in scan.exports.entries) e.key: {...e.value},
  };
  // `exports:` lists are resolved after the classes are applied — a barrel
  // can export a class the proposal only adds further down.
  final pendingExports = <(String, List<Address>, String)>[];
  final renamed = <String, String>{};
  var ordinal = 0;

  bool fileKnown(String file) =>
      modules.containsKey(file) || cards.values.any((c) => c.file == file);

  Iterable<CrcCard> cardsIn(String file) =>
      cards.values.where((c) => c.file == file).toList();

  void moveCard(CrcCard card, String toFile, String where) {
    // A file's functions card is addressed by the `<functions>` sentinel and
    // shown under the file's basename, so both follow the file — its display
    // name is not part of its id.
    final functions = card.kind == 'library';
    final newId =
        Address(toFile, functions ? _functions : card.name).id(package);
    if (cards.containsKey(newId)) {
      problems.add('$where: $toFile already declares '
          '${functions ? 'top-level functions' : card.name}');
      return;
    }
    cards.remove(card.id);
    cards[newId] = card.copyWith(
      id: newId,
      name: functions ? toFile.split('/').last.replaceAll('.dart', '') : null,
      file: toFile,
      ring: () => ringFor(toFile),
      feature: featureFor(toFile),
      line: kProposedLine + ordinal++,
      st: () => card.st == ChangeStatus.added
          ? ChangeStatus.added
          : ChangeStatus.changed,
      was: () => card.st == ChangeStatus.added
          ? card.was
          : (card.was ?? CardWas()).merge(CardWas(file: card.file)),
    );
    renamed[card.id] = newId;
  }

  // ── files ──────────────────────────────────────────────────────────
  for (final (i, d) in proposal.files.indexed) {
    final where = 'files[$i] ${d.verb.name} ${d.file}';
    switch (d.verb) {
      case Verb.add:
        if (fileKnown(d.file)) {
          problems.add('$where: the file already exists');
          continue;
        }
        modules[d.file] = ModuleDoc(d.module!, st: ChangeStatus.added);
        if (d.exports != null) pendingExports.add((d.file, d.exports!, where));
      case Verb.remove:
        if (!fileKnown(d.file)) {
          problems.add('$where: no such file in the scan');
          continue;
        }
        final doc = modules[d.file];
        if (doc != null) {
          modules[d.file] =
              ModuleDoc(doc.description, st: ChangeStatus.removed);
        }
        // What the file exported is kept: a removed folder card, like a
        // removed file card, is drawn with what it used to offer, struck out.
        for (final c in cardsIn(d.file)) {
          c.st = ChangeStatus.removed;
        }
      case Verb.rename:
        if (!fileKnown(d.file)) {
          problems.add('$where: no such file in the scan');
          continue;
        }
        if (fileKnown(d.to!)) {
          problems.add('$where: ${d.to} already exists');
          continue;
        }
        final exported = exports.remove(d.file);
        if (exported != null) exports[d.to!] = exported;
        final doc = modules.remove(d.file);
        if (doc != null) {
          modules[d.to!] = ModuleDoc(
            doc.description,
            st: doc.st ?? ChangeStatus.changed,
            was: doc.st == null
                ? (doc.was ?? CardWas()).merge(CardWas(file: d.file))
                : doc.was,
          );
        }
        for (final c in cardsIn(d.file)) {
          moveCard(c, d.to!, where);
        }
      case Verb.change:
        final doc = modules[d.file];
        if (doc == null) {
          problems.add('$where: the file carries no <module> comment, so '
              'there is no module card to change');
          continue;
        }
        // A file that exports something different is a changed file even
        // when its words stay; what it exported before is not kept, because
        // the surface it made is only known once the fold has run.
        modules[d.file] = ModuleDoc(
          d.module ?? doc.description,
          st: doc.st ?? ChangeStatus.changed,
          was: doc.st == null && d.module != null
              ? (doc.was ?? CardWas())
                  .merge(CardWas(description: doc.description))
              : doc.was,
        );
        if (d.exports != null) pendingExports.add((d.file, d.exports!, where));
      case Verb.move:
        break;
    }
  }

  // ── classes ────────────────────────────────────────────────────────
  CrcCard? existing(Address a, String where) {
    final card = cards[a.id(package)];
    if (card == null) {
      problems.add('$where: no card at $a — is the address the after-state '
          'name, and does the class carry a <description>?');
    }
    return card;
  }

  for (final (i, d) in proposal.classes.indexed) {
    final where = 'classes[$i] ${d.verb.name} ${d.at}';
    switch (d.verb) {
      case Verb.add:
        final id = d.at.id(package);
        if (cards.containsKey(id)) {
          problems.add('$where: already in the atlas');
          continue;
        }
        if (!fileKnown(d.at.file)) {
          problems.add('$where: ${d.at.file} is neither in the scan nor '
              'added under `files:`');
          continue;
        }
        final functions = d.at.name == _functions;
        final kind = functions ? 'library' : (d.kind ?? 'class');
        cards[id] = CrcCard(
          id: id,
          name: functions
              ? d.at.file.split('/').last.replaceAll('.dart', '')
              : d.at.name!,
          kind: kind,
          badge: d.badge ??
              (functions ? 'functions' : defaultBadge(d.at.name!, kind)),
          ring: ringFor(d.at.file),
          feature: featureFor(d.at.file),
          file: d.at.file,
          line: kProposedLine + ordinal++,
          description: d.description!,
          surface: d.surface ?? const [],
          private: !functions && d.at.name!.startsWith('_'),
        )
          ..st = ChangeStatus.added
          ..superLabel = d.superLabel;
      case Verb.remove:
        final card = existing(d.at, where);
        if (card == null) continue;
        card.st = ChangeStatus.removed;
      case Verb.move:
        final card = existing(d.at, where);
        if (card == null) continue;
        if (!fileKnown(d.to!)) {
          problems.add('$where: ${d.to} is neither in the scan nor added '
              'under `files:`');
          continue;
        }
        moveCard(card, d.to!, where);
      case Verb.rename:
        final card = existing(d.at, where);
        if (card == null) continue;
        final newId = Address(card.file, d.to).id(package);
        if (cards.containsKey(newId)) {
          problems.add('$where: ${card.file} already declares ${d.to}');
          continue;
        }
        cards.remove(card.id);
        cards[newId] = card.copyWith(
          id: newId,
          name: d.to,
          private: d.to!.startsWith('_'),
          st: () => card.st ?? ChangeStatus.changed,
          was: () => card.st == ChangeStatus.added
              ? card.was
              : (card.was ?? CardWas()).merge(CardWas(name: card.name)),
        );
        renamed[card.id] = newId;
      case Verb.change:
        final card = existing(d.at, where);
        if (card == null) continue;
        final fresh = card.st == ChangeStatus.added;
        var was = card.was ?? CardWas();
        if (!fresh && d.description != null) {
          was = was.merge(CardWas(description: card.description));
        }
        if (!fresh && d.surface != null) {
          was = was.merge(CardWas(surface: card.surface));
        }
        cards[card.id] = card.copyWith(
          badge: d.badge,
          description: d.description,
          surface: d.surface,
          superLabel: d.superLabel == null ? null : () => d.superLabel,
          st: () => card.st ?? ChangeStatus.changed,
          was: () => was.isEmpty ? null : was,
        );
    }
  }

  // ── re-point and re-judge every wire ───────────────────────────────
  String resolve(String id) {
    var current = id;
    var seen = 0;
    while (renamed.containsKey(current) && seen++ < renamed.length) {
      current = renamed[current]!;
    }
    return current;
  }

  for (final card in cards.values) {
    if (card.stateOf != null) card.stateOf = resolve(card.stateOf!);
  }

  // ── exports ────────────────────────────────────────────────────────
  // What the scan saw exported follows the classes it named; what the
  // proposal says is exported is resolved now that every class exists.
  for (final entry in exports.entries) {
    exports[entry.key] = entry.value.map(resolve).toSet();
  }
  for (final (file, addresses, where) in pendingExports) {
    final ids = <String>{};
    for (final a in addresses) {
      if (a.isModule) {
        if (!fileKnown(a.file)) {
          problems.add('$where: exports ${a.file}, which is neither in the '
              'scan nor added under `files:`');
          continue;
        }
        ids.addAll([
          for (final c in cardsIn(a.file))
            if (!c.private && c.st != ChangeStatus.removed) c.id,
        ]);
      } else {
        final card = cards[a.id(package)];
        if (card == null) {
          problems.add('$where: exports $a, but there is no card there');
          continue;
        }
        ids.add(card.id);
      }
    }
    exports[file] = ids;
  }

  final links = <String, CrcLink>{};
  void connect(String from, String to, Set<LinkKind> kinds, ChangeStatus? st) {
    final a = cards[from];
    final b = cards[to];
    if (a == null || b == null || from == to) return;
    final removed =
        a.st == ChangeStatus.removed || b.st == ChangeStatus.removed;
    final moved = a.was?.file != null || b.was?.file != null;
    final status = removed
        ? ChangeStatus.removed
        : (st ?? (moved ? ChangeStatus.changed : null));
    final link = links.putIfAbsent(
      '$from>$to',
      () => CrcLink(
        from: from,
        to: to,
        kinds: {},
        fromRing: a.ring,
        toRing: b.ring,
        st: status,
      ),
    );
    link.kinds.addAll(kinds);
    if (status == ChangeStatus.removed) link.st = status;
  }

  for (final link in scan.classes.links) {
    connect(resolve(link.from), resolve(link.to), link.kinds, null);
  }

  // ── wires ──────────────────────────────────────────────────────────
  final moduleWires = <WireDelta>[];
  final moduleWireSpecs = <(WireSpec, String)>[];
  for (final (i, w) in proposal.wires.indexed) {
    final where =
        'wires[$i] ${w.remove ? 'remove' : 'add'} ${w.from} → ${w.to}';
    if (w.from.isModule) {
      moduleWireSpecs.add((w, where));
      continue;
    }
    final from = cards[w.from.id(package)];
    final to = cards[w.to.id(package)];
    if (from == null) problems.add('$where: no card at ${w.from}');
    if (to == null) problems.add('$where: no card at ${w.to}');
    if (from == null || to == null) continue;
    final key = '${from.id}>${to.id}';
    final link = links[key];
    if (w.remove) {
      if (link == null) {
        problems.add('$where: the analyzer found no such wire');
        continue;
      }
      link.st = ChangeStatus.removed;
    } else {
      if (link != null) {
        problems.add(link.st == ChangeStatus.removed
            ? '$where: removed earlier in this proposal — a wire cannot be '
                'taken away and drawn again'
            : '$where: already in the atlas (${link.primary.label})');
        continue;
      }
      if (from.st == ChangeStatus.removed || to.st == ChangeStatus.removed) {
        problems.add('$where: one end is removed by this proposal');
        continue;
      }
      connect(from.id, to.id, {w.kind!}, ChangeStatus.added);
    }
  }

  final classes = AtlasView(
    grain: Grain.klass,
    cards: cards.values.toList()..sort(compareCards),
    links: links.values.toList()
      ..sort((a, b) => '${a.from}${a.to}'.compareTo('${b.from}${b.to}')),
  );

  // File-to-file wires can only be checked against the folded view, so fold
  // once here to check them; the result keeps the deltas and folds again. A
  // file inside a folder module has no card of its own at that grain, so a
  // wire naming it lands on the folder's card.
  if (moduleWireSpecs.isNotEmpty) {
    final folded = moduleViewOf(classes, modules, exports: exports);
    final moduleIds = {for (final c in folded.cards) c.id: c};
    final moduleKeys = {for (final l in folded.links) l.key: l};
    for (final (w, where) in moduleWireSpecs) {
      final from = homeIdOf(w.from.file);
      final to = homeIdOf(w.to.file);
      if (from == to) {
        problems.add('$where: both ends fold into the same card at module '
            'grain, so there is no wire to draw');
        continue;
      }
      for (final (addr, id) in [(w.from, from), (w.to, to)]) {
        final card = moduleIds[id];
        if (card == null) {
          problems.add('$where: $addr has no module card — it is not in the '
              'scan, carries no <module> comment, or was not added under '
              '`files:`');
        } else if (card.st == ChangeStatus.removed) {
          problems.add('$where: $addr is removed by this proposal');
        }
      }
      final key = '$from>$to';
      final exists = moduleKeys.containsKey(key) ||
          moduleWires.any((d) => d.key == key && !d.remove);
      if (w.remove && !moduleKeys.containsKey(key)) {
        problems.add('$where: no such wire between the two files');
      } else if (!w.remove && exists) {
        problems.add('$where: the two files are already wired');
      }
      moduleWires.add(
        WireDelta(from: from, to: to, remove: w.remove, kind: w.kind),
      );
    }
  }

  if (problems.isNotEmpty) throw ProposalException(problems);

  return ScanResult(
    classes: classes,
    modules: modules,
    undescribed: scan.undescribed,
    filesScanned: scan.filesScanned,
    exports: exports,
    // A file the proposal renames or adds has no import record; the opened
    // folder then routes its wires through whichever door exports the target.
    imports: scan.imports,
    moduleWires: moduleWires,
  );
}

/// The stereotype a proposed class gets when the author gives none — the
/// scanner's own heuristics, minus what needs a resolved supertype.
String defaultBadge(String name, String kind) {
  if (kind == 'enum' || kind == 'mixin') return kind;
  if (name.endsWith('Widget') || name.endsWith('Screen')) return 'widget';
  if (name.endsWith('State')) return 'widget state';
  if (name.endsWith('Notifier')) return 'notifier';
  if (name.endsWith('Repository')) return 'repository';
  if (name.endsWith('Exception') || name.endsWith('Error')) return 'failure';
  if (kind == 'abstract') return 'abstract';
  return 'class';
}

/// What the page says about the proposal, judged from the finest grain.
ProposalMeta metaFor(Proposal proposal, ScanResult before, ScanResult after) =>
    ProposalMeta(
      title: proposal.title,
      intro: proposal.intro,
      source: proposal.source,
      breachesBefore: before.classes.violations.length,
      breachesAfter: after.classes.violations.length,
    );
