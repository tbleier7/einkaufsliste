"""Generate original synthetic PDF parser fixtures (requires reportlab).

Run from frontend/: python tool/generate_pdf_fixtures.py
All ingredient data and layouts below were created for this project's tests.
No external recipe, image or embedded font file is used. Deterministic metadata
keeps repeated generations byte-identical.
"""

from pathlib import Path

from reportlab.lib.pagesizes import A4
from reportlab.pdfbase.pdfmetrics import stringWidth
from reportlab.pdfgen.canvas import Canvas


OUTPUT = Path(__file__).resolve().parents[1] / "integration_test" / "fixtures"
QUANTITY_ROWS = [
    "2 Karotten",
    "150 g Reis",
    "1 Dose Bohnen",
    "3 EL Olivenöl",
    "1 Zwiebel",
    "250 ml Wasser",
    "1 Bund Schnittlauch",
]
MULTIWORD_ROWS = [
    "2 rote Paprika",
    "1 Dose weiße Bohnen",
    "200 g Reis aus dem Vorrat",
    "1 Zwiebel",
    "250 ml Wasser",
    "1 Bund glatte Petersilie",
    "2 EL Öl zum Wenden",
    "1 TL mildes Currypulver",
    "1 Pr. Salz und Pfeffer",
    "1 Pck. knusprige Brotchips",
]
GEOMETRY_ROWS = [
    "3 gelbe Karotten",
    "1 Zwiebel",
    "2 Dose schwarze Bohnen",
    "150 g Langkornreis",
    "1 EL mildes Olivenöl",
    "250 ml klare Tomatensoße",
    "1 Bund frische Petersilie",
    "2 rote Paprika",
    "1 TL grobes Meersalz",
    "1 Pr. Salz und Pfeffer",
    "1 TL mildes Currypulver",
    "1 Msp. Koriander",
    "2 Scheiben geröstetes Brot",
    "1 Pck. knusprige Brotchips",
    "1 Becher Naturjoghurt",
]


def write_fixture(filename, title, rows):
    OUTPUT.mkdir(parents=True, exist_ok=True)
    canvas = Canvas(str(OUTPUT / filename), pagesize=A4, invariant=True)
    canvas.setTitle(title)
    canvas.setAuthor("Einkaufsliste test fixtures")
    canvas.setSubject("Original synthetic parser fixture; not a cooking recipe")
    canvas.setFont("Helvetica-Bold", 18)
    canvas.drawString(48, 790, title)
    canvas.setFont("Helvetica", 10)
    canvas.drawString(48, 768, "Synthetic test data - created for Einkaufsliste")
    canvas.setFont("Helvetica-Bold", 13)
    canvas.drawString(48, 730, "Zutaten")
    canvas.setFont("Helvetica", 12)
    for index, row in enumerate(rows):
        # Separate text objects model PDFs whose flat extraction fragments rows.
        x, y = 48, 700 - index * 26
        for word in row.split():
            canvas.drawString(x, y, word)
            x += stringWidth(word + " ", "Helvetica", 12)
    y = 700 - len(rows) * 26 - 20
    canvas.setFont("Helvetica-Bold", 13)
    canvas.drawString(48, y, "Zubereitung")
    canvas.setFont("Helvetica", 10)
    canvas.drawString(48, y - 22, "No preparation instructions: this is a parser test document.")
    canvas.showPage()
    canvas.save()
    print(filename)


if __name__ == "__main__":
    write_fixture("synthetic_quantities.pdf", "Synthetic quantities", QUANTITY_ROWS)
    write_fixture("synthetic_multiword.pdf", "Synthetic multi-word names", MULTIWORD_ROWS)
    write_fixture("synthetic_geometry.pdf", "Synthetic visual rows", GEOMETRY_ROWS)
