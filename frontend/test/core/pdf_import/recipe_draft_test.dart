import 'package:einkaufsliste/core/pdf_import/pdf_import.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RecipeDraft', () {
    test('copyWith replaces items and keeps the name', () {
      const draft = RecipeDraft(
        name: 'Gnocchi',
        items: [ParsedItem(quantity: 1, name: 'Lachs')],
      );

      final updated = draft.copyWith(
        items: const [ParsedItem(quantity: 2, name: 'Zwiebeln')],
      );

      expect(updated.name, 'Gnocchi');
      expect(updated.items, [const ParsedItem(quantity: 2, name: 'Zwiebeln')]);
    });

    test('two drafts with the same fields compare equal', () {
      const a = RecipeDraft(
        name: 'Chili',
        items: [ParsedItem(quantity: 1, name: 'Bohnen')],
      );
      const b = RecipeDraft(
        name: 'Chili',
        items: [ParsedItem(quantity: 1, name: 'Bohnen')],
      );

      expect(a, b);
    });
  });
}
