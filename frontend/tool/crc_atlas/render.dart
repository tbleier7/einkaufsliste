// <module>
// Joins the scanned model to the page: the model as JSON and the sentences
// that introduce it, dropped into the slots template.html left behind. All
// mechanism lives in the template, all content comes from the atlas, and
// nothing is decided here.
// </module>
library;

import 'dart:io';

import 'model.dart';

// <description>
// Fills the page template with one scanned atlas: the model as JSON, and the
// two or three sentences that tell a reader what they are looking at. Joins
// the halves and decides nothing — every judgement was made upstream.
// </description>
/// Fills [template] with the atlas.
String renderAtlas(Atlas atlas, {required File template}) {
  final classes = atlas.classes;
  final modules = atlas.modules;
  final outside = classes.cards.length - classes.inOnion.length;
  final breaches = classes.violations.length;

  final proposal = atlas.proposal;
  bool real(CrcCard c) => c.st != ChangeStatus.added;
  bool realLink(CrcLink l) => l.st != ChangeStatus.added;

  final folders = modules.cards.where((c) => c.kind == 'folder' && real(c));
  final summary = '${modules.cards.where(real).length} described modules'
      '${folders.isEmpty ? '' : ' (${folders.length} of them '
          '${folders.length == 1 ? 'a folder' : 'folders'} you can '
          'double-click open)'}, '
      'holding ${classes.inOnion.where(real).length} described classes across '
      '${kRings.length} rings ($outside more in dev tooling, outside the '
      'onion), wired by ${classes.links.where(realLink).length} relationships '
      'the analyzer resolved from ${atlas.filesScanned} source files'
      '${proposal == null ? '.' : ' — with a proposed change drawn over them: '
          '${_delta(modules, Grain.module)}; ${_delta(classes, Grain.klass)}.'}';

  final String verdict;
  if (proposal == null) {
    verdict = breaches == 0
        ? 'Every dependency points inward. Nothing is drawn in red.'
        : '$breaches ${_dependencies(breaches)} point away from the core, '
            'drawn in red.';
  } else {
    final before = proposal.breachesBefore;
    final healed = classes.healed.length;
    final made =
        classes.violations.where((l) => l.st == ChangeStatus.added).length;
    verdict = '$before ${_dependencies(before)} point away from the core '
        'today; the proposal leaves $breaches'
        '${healed + made == 0 ? '' : ' (heals $healed, introduces $made)'}.'
        '${breaches == 0 ? ' Nothing would be drawn in red.' : ''}';
  }

  return template
      .readAsStringSync()
      .replaceAll('{{DATA}}', _scriptSafe(atlas.toJsonString()))
      .replaceAll('{{SUMMARY}}', _escapeHtml(summary))
      .replaceAll('{{VERDICT}}', _escapeHtml(verdict))
      .replaceAll('{{GAPS}}', atlas.undescribed.length.toString());
}

String _dependencies(int n) => n == 1 ? 'dependency' : 'dependencies';

/// `+2 ~5 −0 modules, +6 −3 wires` for one grain.
String _delta(AtlasView view, Grain grain) {
  int cards(ChangeStatus s) => view.cards.where((c) => c.st == s).length;
  int wires(ChangeStatus s) => view.links.where((l) => l.st == s).length;
  return '+${cards(ChangeStatus.added)} ~${cards(ChangeStatus.changed)} '
      '−${cards(ChangeStatus.removed)} ${grain.plural}, '
      '+${wires(ChangeStatus.added)} −${wires(ChangeStatus.removed)} wires';
}

/// The model rides inside a `<script>` block, so no description may be allowed
/// to close it early. JSON reads `\/` as `/`, so the text survives intact while
/// the HTML parser never sees a closing tag.
String _scriptSafe(String json) => json.replaceAll('</', r'<\/');

String _escapeHtml(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');
