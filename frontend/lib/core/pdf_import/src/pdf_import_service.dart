// <module>
// The PDF import module's one working part: reads a recipe PDF into a draft
// and turns a vetted draft into a real recipe list. Everything the extractor,
// the parser and the two repositories know how to do, joined into two calls.
// </module>

import 'package:einkaufsliste/core/item_providers.dart';
import 'package:einkaufsliste/core/item_repository.dart';
import 'package:einkaufsliste/core/list_providers.dart';
import 'package:einkaufsliste/core/list_repository.dart';
import 'package:einkaufsliste/core/shopping_list.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'pdf_item_parser.dart';
import 'pdf_text_extractor.dart';
import 'recipe_draft.dart';

part 'pdf_import_service.g.dart';

// <description>
// Reads a recipe PDF into an editable draft and turns a vetted draft into a
// real recipe list plus its items. Extraction, parsing and the two
// repositories are hidden behind these two calls — a caller never sees the
// PDF library, the parser or the repositories themselves.
// </description>
/// The PDF import module's service: read a recipe PDF, create it as a list.
class PdfImportService {
  PdfImportService(this._lists, this._items);

  final ListRepository _lists;
  final ItemRepository _items;

  /// Reads the PDF at [path] and parses it into an editable [RecipeDraft].
  ///
  /// The draft's name is derived from the file name (directory and extension
  /// stripped). Throws [PdfUnreadableException] when the file has no
  /// extractable text layer or cannot be opened, and
  /// [NoZutatenSectionException] when no "Zutaten" section is found.
  Future<RecipeDraft> readRecipe(String path) async {
    final lines = await extractPdfLines(path);
    final items = parsePdfLines(filterZutatenSection(lines));
    return RecipeDraft(name: _nameFromPath(path), items: items);
  }

  /// Creates [draft] as a recipe list plus its items, in order, and returns
  /// the created list.
  Future<ShoppingList> createRecipe(RecipeDraft draft) async {
    final list = await _lists.createList(draft.name, isRecipe: true);
    for (final item in draft.items) {
      await _items.addItem(list.id, item.name, quantity: item.quantity);
    }
    return list;
  }
}

String _nameFromPath(String path) {
  final fileName = path.replaceAll('\\', '/').split('/').last;
  final dotIndex = fileName.lastIndexOf('.');
  return dotIndex > 0 ? fileName.substring(0, dotIndex) : fileName;
}

// <description>
// Builds the service over the app's real repositories. autoDispose like every
// other non-app-lifetime provider.
// </description>
@riverpod
Future<PdfImportService> pdfImportService(Ref ref) async => PdfImportService(
      ref.watch(listRepositoryProvider),
      await ref.watch(itemRepositoryProvider.future),
    );
