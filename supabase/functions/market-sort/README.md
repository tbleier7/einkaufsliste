# Marktsortierung bereitstellen

Zuerst die Migration `20261227160000_save_market_item_order.sql` anwenden.
Die Edge Function `market-sort` nutzt Cloudflare Workers AI im kostenlosen
Tarif. Die drei Werte in Doppler unter `einkaufsliste/prd` pflegen.
`MARKET_SORT_AI_URL` bezeichnet den Cloudflare-Endpunkt für Chat Completions,
`MARKET_SORT_AI_KEY` den Workers-AI-Token und `MARKET_SORT_AI_MODEL` das Modell.
Die lokale Verteilung ist im [Projekt](../../../README.md#secret-verteilung) beschrieben.
Der Abgleich vergleicht die Prüfsummen und überträgt nur geänderte Edge-Werte.
Die Funktion prüft den Aufrufer bei Supabase Auth und liest Markt und Liste
mit dessen Zugriffsrechten. Eindeutige Übereinstimmungen mit Kategorienamen
oder Katalogbeispielen werden direkt verwendet. Der KI-Endpunkt erhält die
übrigen Artikelnamen und die Kategorienamen, Beschreibungen und Beispiele
sowie temporäre Kategorieindizes.
Pro Sortierung sind bis zu 160 verschiedene Artikelnamen, 40 Kategorien und
24.000 Byte für die Anfrage an Supabase sowie jede Eingabe an Cloudflare
vorgesehen. Die Funktion verarbeitet Gruppen von höchstens 20 Artikeln und bis
zu vier Gruppen gleichzeitig. Das serverseitige Zeitlimit beträgt insgesamt
35 Sekunden. Nur vollständige Antworten mit `finish_reason=stop` und gültigen
Kategorieindizes werden ausgewertet. Wenn eine Gruppe fehlschlägt, meldet die
App die Ursache und behält die bisherige Reihenfolge. Eine erfolgreiche
Antwort kann null für Artikel ohne passende Kategorie enthalten.
Bei der Diagnose weder Header noch Anfrage- oder Antwortinhalte protokollieren.

Zuerst `market-sort` mit aktiver JWT-Prüfung bereitstellen, anschließend
`20261228120000_retire_market_sort_quota.sql` anwenden. Die alten Zähler
bleiben gesperrt. Es gilt nur noch das Cloudflare-Kontingent.

Der lokale Adaptertest läuft ohne Netzberechtigung ab Repository-Wurzel
mit `deno test --allow-env supabase/functions/market-sort/index_test.ts`.
Er prüft auch die 11. und 51. Anfrage sowie simulierte Ausfälle.
Für die Abnahme von #3 mit Testkonto und echtem Anbieter unter `frontend/`
ausführen (verbraucht Cloudflare-Kontingent)

```powershell
flutter test integration_test/markets/market_sort_test.dart --concurrency=1 -d <device-id> --dart-define-from-file=dart_defines.json --dart-define=LIVE_MARKET_AI=true
```

Erwartet werden Apfel, Salami, Mineralwasser und zuletzt Batterien mit Hinweis
zur manuellen Zuordnung. Ohne das zusätzliche Define arbeitet die Suite mit
dem Testadapter.
