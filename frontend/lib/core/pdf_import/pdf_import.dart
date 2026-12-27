// <module>
// The PDF import module's only door. A caller reads a recipe PDF and creates
// the shopping list it describes through what this file exports — the
// service, the draft, the parsed item and the sealed failure family — and
// never reaches into `src/` for the extractor, the parser or the Syncfusion
// types that do the actual work. Everything under `src/` is this module's
// private implementation.
// </module>

export 'src/parsed_item.dart';
export 'src/pdf_import_exceptions.dart';
export 'src/recipe_draft.dart';
export 'src/pdf_import_service.dart';
