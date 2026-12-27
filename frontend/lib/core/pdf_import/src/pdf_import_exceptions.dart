// <module>
// The PDF import module's failure vocabulary: every way a recipe PDF can fail
// to become a shopping list, as one sealed family so a caller can switch over
// every case without a default branch.
// </module>

// <description>
// The PDF import module's failure vocabulary — a caller catches this to
// switch exhaustively over every way an import can fail, without a default
// branch. Sealed so `PdfImportException` and its two variants are the whole
// story.
// </description>
/// The failure family the PDF import module raises. Sealed: `switch` over it
/// exhaustively, no `default` needed.
sealed class PdfImportException implements Exception {
  const PdfImportException();
}

// <description>
// A document Syncfusion could not open, or one it opened but found no text
// layer in — a scanned image, for instance. Shown to the user as "PDF nicht
// lesbar". Carries nothing else; the module's interface names the failure and
// stops there.
// </description>
/// Thrown when the PDF cannot be opened, or has no extractable text layer.
final class PdfUnreadableException extends PdfImportException {
  const PdfUnreadableException();
}

// <description>
// The parser's "this is not a recipe we can read" outcome — no ingredient
// section to slice out. Part of the module's interface, so callers can answer
// it with their own message; it names the failure and carries nothing else.
// </description>
/// Thrown by `filterZutatenSection` when no "Zutaten" header is found.
final class NoZutatenSectionException extends PdfImportException {
  const NoZutatenSectionException();
}
