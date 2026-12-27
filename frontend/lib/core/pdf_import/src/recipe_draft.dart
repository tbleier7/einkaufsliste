// <module>
// The vetted parse result on its way to becoming a real list: a name and the
// items to create, both still editable, carried whole across the route
// boundary instead of two loose fields.
// </module>

import 'package:freezed_annotation/freezed_annotation.dart';

import 'parsed_item.dart';

part 'recipe_draft.freezed.dart';

// <description>
// The vetted parse result on its way to becoming a real list: a name and the
// items to create, both still editable. What the preview screen edits and
// what the service turns into a real list plus its items.
// </description>
/// A recipe PDF's parse result, still editable before it becomes a real list.
@freezed
abstract class RecipeDraft with _$RecipeDraft {
  const factory RecipeDraft({
    required String name,
    required List<ParsedItem> items,
  }) = _RecipeDraft;
}
