# Original synthetic PDF fixtures

These documents and their ingredient lists were created specifically for this
project. They contain no copied recipe, external image or embedded font file.
They are parser examples, not cooking instructions.

- `synthetic_quantities.pdf`: integer counts plus units that the parser strips.
- `synthetic_multiword.pdf`: multi-word names drawn as separate text objects.
- `synthetic_geometry.pdf`: 15 visual rows, including trailing rows that require
  scrolling in the import preview. Flat text extraction fragments their names;
  the geometry extractor must reconstruct them. A unit test asserts that this
  old failure mode remains present in the fixture itself.

Regenerate from `frontend/` using Python and ReportLab 5.2.0:

```powershell
python -m pip install reportlab==5.2.0
python tool/generate_pdf_fixtures.py
```

The generator uses built-in Helvetica and deterministic PDF metadata. Normal
Flutter tests consume the committed PDFs and need no Python packages. After
regeneration, run `flutter test test/core/pdf_import` and the full serial Android
acceptance bundle. Render and inspect the PDFs when changing their layout.

Historical copies of the previous third-party fixtures must also be removed from
any history destined for publication; deleting them from HEAD alone is not enough.
