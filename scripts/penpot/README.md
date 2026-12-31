# Penpot ohne Browser unter Windows

Das Paket enthält eine lokale CLI für den MCP-Server
[@ai-dala/penpot-headless 0.3.0](https://github.com/tvolodi/penpot-mcp).
Sie startet nur für die Dauer eines Aufrufs einen Node-Prozess. Keine
Registrierung in Codex, kein Browser, kein Penpot-Plugin. Der Bildexport
des Servers benötigt eine zusätzliche Anmeldung und ist hier deaktiviert.

## Installation

Im Projektstamm genügt `just penpot-setup`. Auch `just setup` installiert
die CLI. Ohne `just` lässt sich das Skript direkt ausführen.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/penpot/setup.ps1
```

Das Setup installiert bei fehlendem Node.js die LTS-Version über WinGet.
Bei vorhandener älterer Version zuerst auf mindestens Node 22 aktualisieren.
Für echte Aufrufe muss Doppler CLI installiert und im Projekt angemeldet sein
(`doppler login`). Die CLI liest ausschließlich `PENPOT_CODEX_ACCESS_TOKEN`
aus `einkaufsliste/dev`. Keine Schlüssel in JSON-Dateien speichern.

## Verwendung

Alle Befehle im Projektstamm ausführen. Die ersten beiden funktionieren
ohne Anmeldung. Die Datei-ID steht in der Penpot-URL.

```powershell
node scripts/penpot/cli.mjs
node scripts/penpot/cli.mjs schema penpot_update_shapes
$request = Join-Path $env:TEMP 'penpot-pages.json'
'{"fileId":"<Datei-ID>"}' | Set-Content -Encoding utf8 -LiteralPath $request
node scripts/penpot/cli.mjs penpot_list_pages $request
```

Im Projektstamm kann `just penpot` den Aufruf
`node scripts/penpot/cli.mjs` ersetzen. Die CLI erwartet pro Aufruf eine
JSON-Datei mit den Argumenten des Werkzeugs. Für eine Verschiebung zum Beispiel
`penpot_update_shapes` mit folgendem Inhalt verwenden.

```json
{
  "fileId": "<Datei-ID>",
  "pageId": "<Seiten-ID>",
  "patches": [{ "shapeId": "<Element-ID>", "x": 120 }]
}
```

Vor und nach einer Änderung mit `penpot_get_shape` und den drei IDs die
Position prüfen. Bei einem Fehler den aktuellen Zustand erneut lesen, bevor
ein Schreibvorgang wiederholt wird. Der Adapter in `server.mjs` korrigiert
die Rückmeldung der eigenen Revision in Version 0.3.0. Bei einem Update
des Pakets diese Sonderbehandlung erneut prüfen.
