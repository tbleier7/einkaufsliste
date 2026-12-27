import 'package:einkaufsliste/core/pdf_import/pdf_import.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ParsedItem', () {
    test('copyWith changes one field and keeps the other', () {
      const item = ParsedItem(quantity: 2, name: 'Zwiebeln');

      final renamed = item.copyWith(name: 'Lauch');
      expect(renamed.name, 'Lauch');
      expect(renamed.quantity, 2);

      final requantified = item.copyWith(quantity: 5);
      expect(requantified.quantity, 5);
      expect(requantified.name, 'Zwiebeln');
    });

    test('two equal items compare equal', () {
      const a = ParsedItem(quantity: 1, name: 'Salz');
      const b = ParsedItem(quantity: 1, name: 'Salz');
      expect(a, b);
    });
  });
}
