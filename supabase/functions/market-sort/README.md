# Marktsortierung bereitstellen

Zuerst die Migration `20261227160000_save_market_item_order.sql` anwenden.
Die Edge Function `market-sort` nutzt Cloudflare Workers AI im kostenlosen
Tarif. In Doppler im Projekt `einkaufsliste` die Werte nur im Speicher lesen
und über die Supabase Management API als Edge Function Secrets setzen.

- `MARKET_SORT_AI_URL` ist `https://api.cloudflare.com/client/v4/accounts/<CLOUDFLARE_ACCOUNT_ID>/ai/v1/chat/completions`.
- `MARKET_SORT_AI_KEY` erhält den Wert von `CLOUDFLARE_WORKERS_AI_API_TOKEN`.
- `MARKET_SORT_AI_MODEL` ist `@cf/meta/llama-3.3-70b-instruct-fp8-fast`.

Die Zugangsdaten gehören ausschließlich in die Supabase-Funktionsumgebung.
Die Funktion prüft den Aufrufer bei Supabase Auth und liest Markt und Liste
mit dessen Zugriffsrechten. Der KI-Endpunkt erhält Artikelnamen und
Kategorienamen, Beschreibungen und Beispiele sowie temporäre Kategorieindizes.
Pro Aufruf sind bis zu 80 verschiedene Artikelnamen, 40 Kategorien, 24.000 Byte
Eingabe und 2.048 Ausgabetokens vorgesehen. Das serverseitige Zeitlimit beträgt
15 Sekunden. Pro Sortierung gibt es höchstens einen Aufruf im JSON-Modus.
Nur vollständige Antworten mit `finish_reason=stop` werden ausgewertet.
Bei HTTP 429 (Kontingent), 401/403 (Anbieteranmeldung), Zeitüberschreitung
oder ungültiger Antwort meldet die App die Ursache und speichert keine Änderung.
Keine Wiederholung, kein kostenpflichtiger Ersatzdienst. Bei der Diagnose
weder Header noch Anfrage- oder Antwortinhalte protokollieren.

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
