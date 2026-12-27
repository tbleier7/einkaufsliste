// <module>
// The currency the import pipeline passes along: one ingredient reduced to a
// quantity and a name, immutable and free of any PDF vocabulary. Every layer
// from parser through preview to repository speaks in these.
// </module>

import 'package:freezed_annotation/freezed_annotation.dart';

part 'parsed_item.freezed.dart';

// <description>
// The currency the import pipeline passes along: one ingredient reduced to a
// quantity and a name, immutable and free of any PDF vocabulary. Every layer
// from parser through preview to repository speaks in these.
// </description>
/// A single item parsed from a PDF ingredient line.
@freezed
abstract class ParsedItem with _$ParsedItem {
  const factory ParsedItem({required int quantity, required String name}) =
      _ParsedItem;
}
