// <module>
// The household's one naming prompt: asks for a single line of text and
// answers with it, or with nothing when the user backs out. The dialog and its
// editing state are private to this file, so no caller can mishandle the
// controller.
// </module>

import 'package:flutter/material.dart';

// <description>
// Asks for a single line of text and returns it, or null when the user backs
// out. The one way into the naming prompt: the dialog and its editing state
// are private to this file, so a caller cannot mishandle the controller.
// </description>
/// Single-field text input dialog. Pops with the trimmed text on confirm,
/// or `null` on cancel.
///
/// Owns its [TextEditingController] in State so the controller is disposed
/// only after the dialog route is fully torn down. Disposing a controller
/// inside the caller (between `await showDialog(...)` and the dialog's
/// fade-out animation) makes Flutter's TextField rebuild against a disposed
/// controller and crash with `_dependents.isEmpty: is not true`.
Future<String?> showNameInputDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String? labelText,
  String? hintText,
  String initialText = '',
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _NameInputDialog(
      title: title,
      confirmLabel: confirmLabel,
      labelText: labelText,
      hintText: hintText,
      initialText: initialText,
    ),
  );
}

// <description>
// Describes one naming prompt: the title, the labels and hints for the field,
// and the text it starts out with. Carries the caller's wording; holds none
// of the editing state itself.
// </description>
class _NameInputDialog extends StatefulWidget {
  const _NameInputDialog({
    required this.title,
    required this.confirmLabel,
    this.labelText,
    this.hintText,
    this.initialText = '',
  });

  final String title;
  final String confirmLabel;
  final String? labelText;
  final String? hintText;
  final String initialText;

  @override
  State<_NameInputDialog> createState() => _NameInputDialogState();
}

// <description>
// Holds the text being typed for the whole life of the dialog route and
// decides what leaves it: the trimmed name on confirm or keyboard submit,
// nothing on cancel.
// </description>
class _NameInputDialogState extends State<_NameInputDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_ctrl.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const ValueKey('name_input_field'),
        controller: _ctrl,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: widget.labelText,
          hintText: widget.hintText,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          key: const ValueKey('name_input_submit'),
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
