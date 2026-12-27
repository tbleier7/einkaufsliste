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

## Auf Android starten

1. Ein eigenes Firebase-Projekt für die Android-App `de.bleier.einkaufsliste` einrichten und die zugehörige `google-services.json` in `frontend/android/app/` ablegen. Firebase liest die Konfiguration beim Start aus den Android-Ressourcen.
2. Ein kompatibles Supabase-Projekt mit Auth und Realtime bereitstellen. Die SQL-Migrationen unter `supabase/` setzen ein bestehendes Basisschema mit Profilen, Listen, Mitgliedschaften und Artikeln voraus. Das ursprüngliche Basisschema fehlt in diesem Quellstand.
3. In `frontend/` die Datei `dart_defines.example.json` nach `dart_defines.json` kopieren. Die eigene Projekt-URL, den Supabase-Clientschlüssel und die Anmeldedaten für den automatischen Login eintragen. Für Integrationstests ein separates Testkonto verwenden.
4. In `frontend/` mit `flutter run --dart-define-from-file=dart_defines.json` starten.

Die App enthält die beim Build übergebenen Zugangsdaten. APKs mit Haushaltslogin nur privat verteilen. Lokale Konfiguration und Signaturschlüssel sind von Git ausgeschlossen.

## Lizenz

Der eigene Quellcode steht unter der [Apache License 2.0](LICENSE). Für Abhängigkeiten gelten deren eigene Lizenzen. Für den PDF-Import wird [Syncfusion Flutter PDF](https://pub.dev/packages/syncfusion_flutter_pdf) verwendet. Dafür ist eine passende Community- oder kommerzielle Lizenz erforderlich.