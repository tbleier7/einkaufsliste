// <module>
// The reflection half: resolves the package with the analyzer's element model
// and reads the atlas out of it — which classes, libraries and files carry a
// description, and every relationship between them the compiler can vouch for.
// </module>
//
// It deliberately does *not* match names in text.
//
// Two classes called
// `Logger` in different packages are different nodes here, `ShoppingItem` in a
// generic argument is the same node as `ShoppingItem` in a `new`, and a call
// through a variable is attributed to the type the variable actually holds.
// That is the whole reason the tool pays for full resolution (~20s) instead of
// parsing each file alone.
library;

import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';

import 'model.dart';

/// Files whose classes are generated, not authored — they have no
/// responsibilities worth carding.
final RegExp _generated = RegExp(r'\.(g|freezed|config)\.dart$');

// <description>
// The one way a scan can fail for a reason the caller can fix — a root that
// does not exist. Carries the message the CLI prints, so the entrypoint never
// has to catch an Error to report a bad invocation.
// </description>
class ScanException implements Exception {
  ScanException(this.message);

  final String message;

  @override
  String toString() => message;
}

// <description>
// Resolves the whole package and reads the atlas out of the analyzer's element
// model: every described class and module, and every relationship between them
// the compiler can actually vouch for. Matches no names in text, which is why
// it can say a wire exists rather than that it probably does.
// </description>
/// Resolves every Dart file under [includes] (package-relative directories)
/// and returns the described classes plus the wires between them, unfolded:
/// [ScanResult.toAtlas] makes the page's two views of it.
Future<ScanResult> scanPackage(
  Directory root, {
  required List<String> includes,
  void Function(String)? onProgress,
}) async {
  final rootPath = root.absolute.path;
  final paths = <String>[
    for (final dir in includes)
      if (Directory('$rootPath/$dir').existsSync())
        Directory('$rootPath/$dir').absolute.resolveSymbolicLinksSync(),
  ];
  if (paths.isEmpty) {
    throw ScanException('none of $includes exist under ${root.path}');
  }

  final collection = AnalysisContextCollection(includedPaths: paths);

  // Pass 1 — find every described class, so pass 2 knows which references
  // are worth keeping. A wire to an undescribed class is not drawn; the
  // atlas only claims to map what the codebase bothered to explain.
  final cards = <String, CrcCard>{};
  final moduleDocs = <String, ModuleDoc>{};
  final undescribed = <String>[];
  final units = <ResolvedUnitResult>[];

  for (final context in collection.contexts) {
    final files = context.contextRoot
        .analyzedFiles()
        .where((f) => f.endsWith('.dart') && !_generated.hasMatch(f))
        .toList()
      ..sort();

    for (final path in files) {
      final result = await context.currentSession.getResolvedUnit(path);
      if (result is! ResolvedUnitResult) continue;
      units.add(result);
      onProgress?.call(_relative(path, rootPath));

      final relative = _relative(path, rootPath);
      final lines = const LineSplitter().convert(result.content);

      // The file's own responsibility statement, for the card that stands for
      // the whole file. Read before anything in it: at module grain nothing
      // else about the file matters if it has not been described.
      final moduleDoc = _moduleDescribed(lines);
      if (moduleDoc != null) moduleDocs[relative] = ModuleDoc(moduleDoc);
      final ring = ringFor(relative);

      for (final declaration in result.unit.declarations) {
        final decl = _Declared.from(declaration);
        if (decl == null) continue;

        final description = _describedAbove(lines, result, decl.nameOffset);
        if (description == null) {
          undescribed.add('$relative:${decl.name}');
          continue;
        }

        final element = decl.element;
        final card = CrcCard(
          id: idOf(element)!,
          name: decl.name,
          kind: decl.kind,
          badge: _badgeFor(decl, relative),
          ring: ring,
          feature: featureFor(relative),
          file: relative,
          line: result.lineInfo.getLocation(decl.nameOffset).lineNumber,
          description: description,
          surface: _surfaceOf(element),
          private: decl.name.startsWith('_'),
        );
        cards[card.id] = card;
      }

      // Everything a file declares outside a class is one more card. Dart's
      // unit of encapsulation is the library, not the class — `_foo` is private
      // to this file — so a file with a public function has an interface worth
      // drawing even when it has no class at all.
      final api = _publicFunctionsOf(result.unit);
      if (api.isEmpty) continue;

      final description = _describedAbove(lines, result, api.first.name.offset);
      if (description == null) {
        undescribed.add('$relative:<functions>');
        continue;
      }
      final module = CrcCard(
        id: libraryIdOf(result.libraryElement),
        name: relative.split('/').last.replaceAll('.dart', ''),
        kind: 'library',
        badge: 'functions',
        ring: ring,
        feature: featureFor(relative),
        file: relative,
        line: result.lineInfo.getLocation(api.first.name.offset).lineNumber,
        description: description,
        surface: [
          for (final f in api)
            f.isGetter ? f.name.lexeme : '${f.name.lexeme}()',
        ],
        private: false,
      );
      cards[module.id] = module;
    }
  }

  // Pass 2 — walk each described class and resolve what it reaches.
  final links = <String, CrcLink>{};
  final exports = <String, Set<String>>{};
  final imports = <String, Set<String>>{};

  void connect(String from, String? to, LinkKind kind) {
    if (to == null || to == from || !cards.containsKey(to)) return;
    links
        .putIfAbsent(
          '$from>$to',
          () => CrcLink(
            from: from,
            to: to,
            kinds: {},
            fromRing: cards[from]!.ring,
            toRing: cards[to]!.ring,
          ),
        )
        .kinds
        .add(kind);
  }

  for (final result in units) {
    // What the file lets an importer see: its own public names and everything
    // it re-exports, as card ids. A barrel declares nothing and exports the
    // whole interface of its folder, so this is the only place that interface
    // can be read from.
    exports[_relative(result.path, rootPath)] = {
      for (final element
          in result.libraryElement.exportNamespace.definedNames2.values)
        cardIdOf(element),
    }.nonNulls.toSet();

    // Which files of this package the file imports. An opened folder reads
    // off this whether an outsider came in through the barrel or reached
    // straight under `src/` — the analyzer resolves the reference to the
    // class either way, so the import directive is the only place the door
    // is recorded.
    imports[_relative(result.path, rootPath)] = {
      for (final fragment in result.libraryElement.fragments)
        for (final directive in fragment.libraryImports)
          _inPackage(
            directive.importedLibrary?.firstFragment.source.fullName,
            rootPath,
          ),
    }.nonNulls.toSet();

    for (final declaration in result.unit.declarations) {
      final decl = _Declared.from(declaration);
      if (decl == null) continue;
      final id = idOf(decl.element);
      final card = id == null ? null : cards[id];
      if (card == null) continue;

      final element = decl.element;
      if (element is InterfaceElement) {
        for (final entry in [
          (element.supertype, LinkKind.extends_),
          ...element.interfaces.map((t) => (t, LinkKind.implements_)),
          ...element.mixins.map((t) => (t, LinkKind.mixes)),
        ]) {
          final (type, kind) = entry;
          if (type == null || type.isDartCoreObject) continue;
          connect(card.id, idOf(type.element), kind);
        }
        card
          ..superLabel = _superLabelFor(element, cards)
          ..stateOf = _stateOf(element, cards);
      }

      final refs = _ReferenceCollector();
      declaration.accept(refs);
      for (final entry in refs.found.entries) {
        connect(card.id, entry.key, entry.value);
      }
    }

    // Everything outside a class is the module's, private helpers included:
    // they are how the module does its work, and what they reach, it reaches.
    final library = cards[libraryIdOf(result.libraryElement)];
    if (library == null) continue;
    for (final declaration in result.unit.declarations) {
      if (declaration is! FunctionDeclaration &&
          declaration is! TopLevelVariableDeclaration) {
        continue;
      }
      final refs = _ReferenceCollector();
      declaration.accept(refs);
      for (final entry in refs.found.entries) {
        connect(library.id, entry.key, entry.value);
      }
    }
  }

  // A file that contributes a card but never says what it is for is a gap at
  // module grain, exactly as an undescribed class is one at class grain.
  final cardFiles = {for (final c in cards.values) c.file};
  for (final file in cardFiles) {
    if (!moduleDocs.containsKey(file)) undescribed.add('$file:<module>');
  }
  // A folder module is described by its barrel; a folder whose barrel says
  // nothing is a gap at module grain, the same way an undescribed file is.
  undescribed.addAll(folderGaps(cardFiles, moduleDocs));

  final classes = AtlasView(
    grain: Grain.klass,
    cards: cards.values.toList()..sort(compareCards),
    links: links.values.toList()
      ..sort((a, b) => '${a.from}${a.to}'.compareTo('${b.from}${b.to}')),
  );

  return ScanResult(
    classes: classes,
    modules: moduleDocs,
    undescribed: undescribed..sort(),
    filesScanned: units.length,
    exports: exports,
    imports: imports,
  );
}

/// The identity a wire points at: library uri plus name. Anything without both
/// (a dynamic type, an unresolved reference) cannot be a card.
String? idOf(Element? element) {
  if (element == null) return null;
  final name = element.name;
  final library = element.library;
  if (name == null || name.isEmpty || library == null) return null;
  return '${library.uri}#$name';
}

/// The id of a library's own card — the one standing for everything it
/// declares outside a class. `<functions>` is not a legal Dart name, so the
/// sentinel can never collide with a class declared in the same file.
String libraryIdOf(LibraryElement library) => '${library.uri}#<functions>';

/// Which card a reference is attributed to. A top-level function, getter or
/// variable belongs to no class, so it belongs to its library's own card —
/// that is what lets a call into `filterZutatenSection` land somewhere.
String? cardIdOf(Element? element) {
  if (element == null) return null;
  final topLevel = element is TopLevelFunctionElement ||
      element is TopLevelVariableElement ||
      (element is PropertyAccessorElement &&
          element.enclosingElement is LibraryElement);
  if (!topLevel) return idOf(element);
  final library = element.library;
  return library == null ? null : libraryIdOf(library);
}

/// The public top-level functions a unit declares, in source order — a
/// module's advertised surface, and the anchor its description hangs above.
/// Setters are left out: `set foo(v)` reads as state, not as an operation.
List<FunctionDeclaration> _publicFunctionsOf(CompilationUnit unit) => [
      for (final d in unit.declarations)
        if (d is FunctionDeclaration &&
            !d.isSetter &&
            !d.name.lexeme.startsWith('_'))
          d,
    ];

String _relative(String absolute, String rootPath) => absolute
    .replaceAll(r'\', '/')
    .replaceFirst('${rootPath.replaceAll(r'\', '/')}/', '');

/// The package-relative path of [absolute], or null when the file lies outside
/// the package — the SDK, a dependency — and so is nothing the atlas draws.
String? _inPackage(String? absolute, String rootPath) {
  if (absolute == null) return null;
  final root = '${rootPath.replaceAll(r'\', '/')}/';
  final path = absolute.replaceAll(r'\', '/');
  return path.startsWith(root) ? path.substring(root.length) : null;
}

/// The widget a `State` class belongs to, when the widget is on the map too.
///
/// Flutter splits one component across two classes, tying them together by
/// the type argument: `_FooState extends ConsumerState<Foo>`. That argument is
/// the whole tell — matching `_FooState` to `Foo` by name would be a guess,
/// and would miss `State<_Bar>` where both halves are private.
String? _stateOf(InterfaceElement element, Map<String, CrcCard> cards) {
  final supertype = element is ClassElement ? element.supertype : null;
  if (supertype == null) return null;
  if (!(supertype.element.name ?? '').endsWith('State')) return null;
  if (supertype.typeArguments.length != 1) return null;

  final widget = supertype.typeArguments.single;
  if (widget is! InterfaceType) return null;
  final id = idOf(widget.element);
  return cards.containsKey(id) ? id : null;
}

/// What a card should say about its ancestry. Only types *outside* the atlas
/// are named — an in-atlas parent is already drawn as a wire, and repeating it
/// on the card is noise.
String? _superLabelFor(InterfaceElement element, Map<String, CrcCard> cards) {
  final parts = <String>[];

  final supertype = element is ClassElement ? element.supertype : null;
  if (supertype != null &&
      !supertype.isDartCoreObject &&
      !cards.containsKey(idOf(supertype.element))) {
    parts.add('extends ${_typeLabel(supertype)}');
  }

  final interfaces = element.interfaces
      .where((t) => !cards.containsKey(idOf(t.element)))
      .map(_typeLabel);
  if (interfaces.isNotEmpty) parts.add('implements ${interfaces.join(', ')}');

  // A freezed model mixes in `_$Name`, which is generated noise, not ancestry.
  final mixins = element.mixins
      .map((m) => m.element.name)
      .nonNulls
      .where((n) => !n.startsWith(r'_$'));
  if (mixins.isNotEmpty) parts.add('with ${mixins.join(', ')}');

  return parts.isEmpty ? null : parts.join(' · ');
}

String _typeLabel(InterfaceType type) {
  final name = type.element.name ?? '?';
  if (type.typeArguments.isEmpty) return name;
  final args = type.typeArguments
      .map((t) => t is InterfaceType ? _typeLabel(t) : t.getDisplayString())
      .join(', ');
  return '$name<$args>';
}

/// Public methods and getters, in declaration order — a class's advertised
/// surface, which is the closest thing the code has to a responsibility list.
List<String> _surfaceOf(Element element) {
  if (element is! InstanceElement) return const [];
  final names = <String>[];
  for (final m in element.methods) {
    final n = m.name;
    if (n != null && !n.startsWith('_') && !m.isSynthetic) names.add('$n()');
  }
  for (final g in element.getters) {
    final n = g.name;
    if (n != null && !n.startsWith('_') && !g.isSynthetic) names.add(n);
  }
  if (element is EnumElement) {
    for (final c in element.constants) {
      final n = c.name;
      if (n != null && !n.startsWith('_')) names.add(n);
    }
  }
  return names;
}

/// Reads the `// <description> … // </description>` block sitting immediately
/// above a declaration. Returns null when there is none — that class simply
/// does not get a card.
String? _describedAbove(
  List<String> lines,
  ResolvedUnitResult result,
  int nameOffset,
) {
  final start = result.lineInfo.getLocation(nameOffset).lineNumber - 1;
  final block = <String>[];
  for (var i = start - 1; i >= 0; i--) {
    final text = lines[i].trim();
    // Annotations and doc comments can sit between the description and the
    // `class` keyword (`@freezed`, a `///` summary); keep walking through them.
    if (text.startsWith('//') || text.startsWith('@')) {
      block.insert(0, text);
      continue;
    }
    break;
  }

  return _tagged(block, 'description');
}

/// Reads the `// <module> … // </module>` block a file carries at its head —
/// what the file as a whole is for, which is the one thing no class inside it
/// can say. Returns null when there is none, and that file gets no card at
/// module grain.
///
/// The whole file is searched rather than just its first lines: the block is a
/// distinct tag that appears at most once, so there is nothing for a position
/// rule to disambiguate, and a file free to put its licence header or its
/// imports first is a file nobody has to reformat to describe.
String? _moduleDescribed(List<String> lines) =>
    _tagged([for (final l in lines) l.trim()], 'module');

/// The prose between `// <tag>` and `// </tag>`, unwrapped into one line.
/// The *last* opening before the closing wins, so a block quoted inside
/// another one cannot swallow the text that follows it.
String? _tagged(List<String> block, String tag) {
  final close = block.indexOf('// </$tag>');
  if (close < 0) return null;
  final open = block.lastIndexOf('// <$tag>', close);
  if (open < 0) return null;
  return _unwrapped(block.sublist(open + 1, close));
}

/// Comment lines joined into one line of prose, markers and wrapping gone.
String _unwrapped(List<String> lines) => lines
    .map((l) => l.replaceFirst(RegExp(r'^//\s?'), '').trim())
    .join(' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String _badgeFor(_Declared decl, String path) {
  final element = decl.element;
  final superName = element is ClassElement
      ? (element.supertype?.element.name ?? '')
      : '';
  final name = decl.name;

  if (decl.kind == 'enum') return 'enum';
  if (decl.kind == 'mixin') return 'mixin';
  // A freezed model is `abstract class X with _$X` — an artifact of code
  // generation, not an abstraction. It is an entity, and should read as one.
  if (element is InterfaceElement &&
      element.mixins.any((m) => m.element.name == '_\$$name')) {
    return 'entity';
  }
  if (superName.contains('Widget')) return 'widget';
  if (superName.contains('State')) return 'widget state';
  if (superName.contains('Notifier')) return 'notifier';
  if (superName.contains('Observer')) return 'observer';
  if (superName.endsWith('Visitor')) return 'visitor';
  if (name.endsWith('Repository')) return 'repository';
  if (name.endsWith('Exception') || name.endsWith('Error')) return 'failure';
  if (path.startsWith('tool/')) return 'tool';
  if (decl.kind == 'abstract') return 'abstract';
  return 'class';
}

/// The four declaration shapes that can carry a CRC description, normalised so
/// the scan does not care which one it is looking at.
class _Declared {
  _Declared(this.name, this.kind, this.nameOffset, this.element);

  final String name;
  final String kind;
  final int nameOffset;
  final Element element;

  static _Declared? from(CompilationUnitMember d) {
    final (String name, String kind, int offset, Element? element) =
        switch (d) {
      ClassDeclaration() => (
          d.name.lexeme,
          d.abstractKeyword != null ? 'abstract' : 'class',
          d.name.offset,
          d.declaredFragment?.element,
        ),
      EnumDeclaration() => (
          d.name.lexeme,
          'enum',
          d.name.offset,
          d.declaredFragment?.element,
        ),
      MixinDeclaration() => (
          d.name.lexeme,
          'mixin',
          d.name.offset,
          d.declaredFragment?.element,
        ),
      ExtensionTypeDeclaration() => (
          d.name.lexeme,
          'extension type',
          d.name.offset,
          d.declaredFragment?.element,
        ),
      _ => ('', '', 0, null),
    };
    return element == null ? null : _Declared(name, kind, offset, element);
  }
}

// <description>
// Walks one class body and records, for every other class it reaches, the
// strongest way it reaches it. Knows the handful of AST shapes that carry a
// relationship worth drawing — a field's type is composition, a `new` is
// creation, an invocation is mere use — and keeps the strongest per target.
// </description>
class _ReferenceCollector extends RecursiveAstVisitor<void> {
  final Map<String, LinkKind> found = {};

  void _note(Element? element, LinkKind kind) {
    final id = cardIdOf(element);
    if (id == null) return;
    final existing = found[id];
    // LinkKind is declared strongest-first, so a lower index wins.
    if (existing == null || kind.index < existing.index) found[id] = kind;
  }

  void _noteTypesIn(AstNode? node, LinkKind kind) {
    if (node == null) return;
    node.accept(_TypeSink((element) => _note(element, kind)));
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    _noteTypesIn(node.fields.type, LinkKind.holds);
    super.visitFieldDeclaration(node);
  }

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) {
    _noteTypesIn(node.parameters, LinkKind.takes);
    super.visitConstructorDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    _noteTypesIn(node.returnType, LinkKind.returns);
    _noteTypesIn(node.parameters, LinkKind.takes);
    super.visitMethodDeclaration(node);
  }

  @override
  void visitCatchClause(CatchClause node) {
    _noteTypesIn(node.exceptionType, LinkKind.catches);
    super.visitCatchClause(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _note(node.constructorName.element?.enclosingElement, LinkKind.creates);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    _noteTypesIn(node.returnType, LinkKind.returns);
    _noteTypesIn(node.functionExpression.parameters, LinkKind.takes);
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.methodName.element;
    if (target is MethodElement) {
      _note(target.enclosingElement, LinkKind.calls);
    } else if (target is TopLevelFunctionElement) {
      // A free function is its module's, so the wire lands on the module card
      // rather than nowhere — the case that made the PDF pipeline invisible.
      _note(target, LinkKind.calls);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    _noteAccessor(node.propertyName.element);
    super.visitPropertyAccess(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    _noteAccessor(node.identifier.element);
    super.visitPrefixedIdentifier(node);
  }

  void _noteAccessor(Element? element) {
    if (element is! PropertyAccessorElement) return;
    // A class's getter is the class's; a library's getter is its own card.
    final enclosing = element.enclosingElement;
    _note(enclosing is LibraryElement ? element : enclosing, LinkKind.calls);
  }

  /// Anything left over — a type argument, a static reference — still counts
  /// as knowing the other class exists, just weakly.
  @override
  void visitNamedType(NamedType node) {
    _note(node.element, LinkKind.mentions);
    super.visitNamedType(node);
  }
}

/// Pulls every named type out of a subtree, so `Future<List<ShoppingItem>>`
/// registers `ShoppingItem` and not just `Future`.
class _TypeSink extends RecursiveAstVisitor<void> {
  _TypeSink(this.sink);

  final void Function(Element?) sink;

  @override
  void visitNamedType(NamedType node) {
    sink(node.element);
    super.visitNamedType(node);
  }
}
