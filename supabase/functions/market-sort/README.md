# Marktsortierung bereitstellen

Zuerst die Migration `20261227160000_save_market_item_order.sql` anwenden.
Die Edge Function `market-sort` nutzt einen serverseitig konfigurierten
Chat-Completions-Endpunkt. Für die Funktionsumgebung werden diese Secrets gesetzt:

- `MARKET_SORT_AI_URL` ist die vollständige HTTPS-Adresse des Endpunkts.
- `MARKET_SORT_AI_KEY` authentifiziert die Edge Function am Endpunkt.
- `MARKET_SORT_AI_MODEL` bezeichnet ein Modell mit JSON-Modus und
  `max_completion_tokens`.

Die Zugangsdaten gehören ausschließlich in die Supabase-Funktionsumgebung.
Die Funktion prüft den Aufrufer bei Supabase Auth und liest Markt und Liste
mit dessen Zugriffsrechten. Der KI-Endpunkt erhält Artikelnamen und
Kategorienamen, Beschreibungen und Beispiele sowie temporäre Kategorieindizes.
Pro Aufruf sind bis zu 80 verschiedene Artikelnamen, 40 Kategorien, 24.000 Byte
Eingabe und 2.048 Ausgabetokens vorgesehen. Das serverseitige Zeitlimit beträgt
15 Sekunden. Die Supabase-Datenbank begrenzt Anbieteranfragen pro UTC-Tag auf
10 je Konto und 50 insgesamt.

Mit konfiguriertem Anbieter die Funktion bereitstellen und die manuelle
Abnahme aus Ticket #42 ausführen. Für einen gezielten Ausfalltest eine separate
Entwicklungsumgebung mit unerreichbarem Anbieter verwenden.
