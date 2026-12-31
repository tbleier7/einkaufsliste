# Einkaufsliste

Eine gemeinsame Einkaufsliste für Android. Wer im Laden etwas abhakt, aktualisiert die Liste für den ganzen Haushalt. Rezepte lassen sich aus PDFs übernehmen und Artikel nach Markt sortieren.

## Entwicklung

Die App verwendet Flutter, Supabase und Firebase Crashlytics. Für lokale Tests reichen Flutter und die Abhängigkeiten aus dem Ordner `frontend`.

```powershell
cd frontend
flutter pub get
dart run build_runner build
flutter analyze
flutter test
```

### Windows-Setup mit Doppler

Auf einem eingerichteten Rechner genügen nach `git pull` die Befehle
`just penpot-setup` für die [Penpot-CLI](scripts/penpot/README.md) oder
`just setup` für die gesamte Entwicklungsumgebung.

Auf einem neuen Windows-Rechner mit WinGet im Projektstamm ausführen

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File setup.ps1
```

Das Skript installiert fehlende Werkzeuge einschließlich Git und just.
Das vollständige Setup benötigt Zugriff auf das Doppler-Projekt
`einkaufsliste/dev`. Falls die Anmeldung fehlt, nach der Installation
der Doppler-CLI ein neues Terminal öffnen, `doppler login` ausführen und
`just setup` wiederholen. Dabei werden die lokalen Android- und Flutter-
Konfigurationen aus Doppler aktualisiert. Android-Lizenzen interaktiv
bestätigen. Mit `just devices` die verfügbaren Geräte anzeigen.

## Auf Android starten

1. Ein eigenes Firebase-Projekt für die Android-App `de.bleier.einkaufsliste` einrichten und die zugehörige `google-services.json` in `frontend/android/app/` ablegen. Firebase liest die Konfiguration beim Start aus den Android-Ressourcen.
2. Ein kompatibles Supabase-Projekt mit Auth und Realtime bereitstellen. Die SQL-Migrationen unter `supabase/` setzen ein bestehendes Basisschema mit Profilen, Listen, Mitgliedschaften und Artikeln voraus. Das ursprüngliche Basisschema fehlt in diesem Quellstand.
3. In `frontend/` die Datei `dart_defines.example.json` nach `dart_defines.json` kopieren. Die eigene Projekt-URL, den Supabase-Clientschlüssel und die Anmeldedaten für den automatischen Login eintragen. Für Integrationstests ein separates Testkonto verwenden.
4. In `frontend/` mit `flutter run --dart-define-from-file=dart_defines.json` starten.

Die App enthält die beim Build übergebenen Zugangsdaten. APKs mit Haushaltslogin nur privat verteilen. Lokale Konfiguration und Signaturschlüssel sind von Git ausgeschlossen.

## Secret-Verteilung

Das Projekt verwendet Doppler mit `dev` für das Testkonto und `prd` für den Haushalt.
Beide verwenden dasselbe Backend. Die sechs gemeinsamen Werte für Supabase,
Firebase-Android und Workers AI werden in `dev` aus `prd` referenziert.
Die [Verteilungsregeln](.github/scripts/secrets.json) enthalten nur Namen.
Die Befehle laufen vom Projektstamm mit Python 3, Doppler CLI und für den
Remote-Abgleich zusätzlich GitHub CLI. Der Sync zielt fest auf dieses Repository.

```powershell
python .github/scripts/secret_distribution.py show
python .github/scripts/secret_distribution.py local
python .github/scripts/secret_distribution.py check
```

`local` ersetzt die beiden ignorierten App-Konfigurationen aus Development.
`check` prüft lokale Dateien, gemeinsame Werte, getrennte Konten, die Namen in
GitHub und die Prüfsummen der drei Edge-Secrets. GitHub gibt keine Werte zurück.
Nach Änderungen in Doppler mit `sync` beide Ziele aktualisieren oder mit `dev`
nur GitHub Development und mit `prd` GitHub Production und Supabase aktualisieren.
Die Prüfung der gemeinsamen Werte erfordert Zugriff auf beide Configs.
Der Sync löscht keine Namen. Nach einem Teilfehler erneut ausführen.
Keinen parallelen vollständigen Doppler-Sync für diese Ziele einrichten.

Der Management-Token aus Development dient lokal zur Supabase-Verwaltung.
Er gehört weder in die App noch nach GitHub. Live-Tests benötigen `APP_ENV=dev`.
Ein geändertes Haushaltspasswort erfordert einen neuen privaten Release-Build.

## Lizenz

Der eigene Quellcode steht unter der [Apache License 2.0](LICENSE). Für Abhängigkeiten gelten deren eigene Lizenzen. Für den PDF-Import wird [Syncfusion Flutter PDF](https://pub.dev/packages/syncfusion_flutter_pdf) verwendet. Dafür ist eine passende Community- oder kommerzielle Lizenz erforderlich.
