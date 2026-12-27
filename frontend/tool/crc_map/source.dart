// <module>
// What a Dart file actually declares — the ground truth both halves of the map
// are measured against. Parses only, never resolves: every question it answers
// is a question about one file's syntax.
// </module>
//
// This parses only; it never resolves. Resolution would mean building an
// analysis context for the whole package (seconds, and a pubspec that must be
// in sync), and none of the checks here need it: "does this file declare
// `extractPdfLines`, and on which line" is a question about one file's syntax.
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/features.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

// <description>
// Holds the syntactic ground truth of one parsed Dart file — which names it
// declares and on which line, which of those are public at top level, and
// every identifier it mentions. The fact base a card's anchors, `declares:`
// strip and wires are all measured against.
// </description>
class FileFacts {
  FileFacts({
    required this.lineOf,
    required this.publicTopLevel,
    required this.identifiers,
  });

  /// Every declared name to the line it sits on. Class members appear twice:
  /// bare (`build`) and qualified (`ListsScreen.build`).
  final Map<String, int> lineOf;

  /// Public top-level names only — the surface a `declares:` strip claims to
  /// enumerate.
  final Set<String> publicTopLevel;

  /// Every identifier mentioned anywhere in the file, used to answer "does this
  /// file reach that symbol at all".
  final Set<String> identifiers;

  bool declares(String symbol) => lineOf.containsKey(symbol);

  int? lineFor(String symbol) => lineOf[symbol];
}

// <description>
// Reads what one Dart file actually declares — the ground truth the curated
// maps are measured against. Parses only, never resolves: every question it
// answers is about a single file's syntax, so it costs milliseconds where a
// resolved context would cost seconds.
// </description>
/// Parses [file], or returns null when it does not exist.
FileFacts? factsFor(File file) {
  if (!file.existsSync()) return null;

  final result = parseString(
    content: file.readAsStringSync(),
    featureSet: FeatureSet.latestLanguageVersion(),
    throwIfDiagnostics: false,
  );
  final unit = result.unit;
  final lineInfo = result.lineInfo;

  final lineOf = <String, int>{};
  final publicTopLevel = <String>{};

  void record(String name, int offset, {required bool topLevel, String? owner}) {
    final line = lineInfo.getLocation(offset).lineNumber;
    lineOf.putIfAbsent(name, () => line);
    if (owner != null) lineOf.putIfAbsent('$owner.$name', () => line);
    if (topLevel && !name.startsWith('_')) publicTopLevel.add(name);
  }

  void recordMembers(String owner, List<ClassMember> members) {
    for (final m in members) {
      if (m is MethodDeclaration) {
        record(m.name.lexeme, m.name.offset, topLevel: false, owner: owner);
      } else if (m is FieldDeclaration) {
        for (final v in m.fields.variables) {
          record(v.name.lexeme, v.name.offset, topLevel: false, owner: owner);
        }
      } else if (m is ConstructorDeclaration) {
        final n = m.name;
        if (n != null) {
          record(n.lexeme, n.offset, topLevel: false, owner: owner);
        }
      }
    }
  }

  for (final d in unit.declarations) {
    if (d is NamedCompilationUnitMember) {
      record(d.name.lexeme, d.name.offset, topLevel: true);
    } else if (d is ExtensionDeclaration) {
      final n = d.name;
      if (n != null) record(n.lexeme, n.offset, topLevel: true);
    } else if (d is TopLevelVariableDeclaration) {
      for (final v in d.variables.variables) {
        record(v.name.lexeme, v.name.offset, topLevel: true);
      }
    }

    if (d is ClassDeclaration) {
      recordMembers(d.name.lexeme, d.members);
    } else if (d is MixinDeclaration) {
      recordMembers(d.name.lexeme, d.members);
    } else if (d is EnumDeclaration) {
      recordMembers(d.name.lexeme, d.members);
    } else if (d is ExtensionDeclaration) {
      recordMembers(d.name?.lexeme ?? '', d.members);
    } else if (d is ExtensionTypeDeclaration) {
      recordMembers(d.name.lexeme, d.members);
    }
  }

  final collector = _IdentifierCollector();
  unit.accept(collector);

  return FileFacts(
    lineOf: lineOf,
    publicTopLevel: publicTopLevel,
    identifiers: collector.names,
  );
}

// <description>
// Walks a parsed file and collects every name it mentions, treating type
// positions as mentions too. Knows the one AST detail that matters here: a
// type token is not an identifier, so both must be visited or a `throws` or
// `catches` wire looks unfounded.
// </description>
class _IdentifierCollector extends RecursiveAstVisitor<void> {
  final Set<String> names = {};

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    names.add(node.name);
    super.visitSimpleIdentifier(node);
  }

  /// Type positions — `on PdfNoTextException`, `List<ParsedItem>`, a variable's
  /// declared type. These are plain tokens rather than identifiers, so
  /// [visitSimpleIdentifier] never sees them; without this a `catches` wire
  /// looks unfounded even when the catch clause is right there.
  @override
  void visitNamedType(NamedType node) {
    names.add(node.name.lexeme);
    final prefix = node.importPrefix;
    if (prefix != null) names.add(prefix.name.lexeme);
    super.visitNamedType(node);
  }
}
