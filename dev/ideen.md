# Offene Ideen

Was noch nicht entschieden oder geplant ist. Ein Eintrag hier ist kein Versprechen. Eigene Ideen gern als
[Issue](https://github.com/Marcel1853/UTLogistics/issues/new/choose).

| Idee | Worum es geht | Offen |
|---|---|---|
| Überzählige Züge abbauen (#2) | Züge erkennen, die ein Netz auf Dauer nicht braucht | Wie UTL das sicher erkennt und was dann mit dem Zug passiert |
| Puffer je Wagen | Ein Anbieter ruft erst dann einen Zug, wenn jeder Wagen voll wird | Als Option, Standard aus |
| Regeln je Station | Eigene Bedingungen, wann eine Station anbietet oder anfordert | Darf nicht beim Lesen der Signale laufen (Leistung) |
| Schild „Schnellschiene“ | Ein Schild kennzeichnet Gleise für die Durchfahrt, UTL lenkt lange Fahrten per Wegpunkt darüber | Die Streckenkosten gehören dem Spiel. Jeder zusätzliche Halt kostet eine Pfadsuche |
| Kopfbahnhof und Zugrichtung | Unsymmetrische Züge stehen je nach Einfahrt verschoben, Greifarme treffen daneben | Nur ein Tipp, eine Warnung oder ein Stationsfeld „erlaubter Zugaufbau“ |
| Depots automatisch mit Zügen füllen | Zusammen mit der Train Construction Site: neue Züge nur bauen, wenn wirklich welche fehlen | UTL muss rechnen, ob ein Zug fehlt. Obergrenze sind die freien Depot-Plätze |
| Forschung für den Stations-Kombinator | Eigene Forschung vor der UTL-Haltestelle, Rezept überarbeiten | Vorhandene Spielstände müssen sie dazubekommen (Migration) |
| Stationen ohne neue Signale überspringen | `LuaEntity::get_signals_changed` (seit Factorio 2.1.21) beim Lesen nutzen | Geänderte Schwellen müssen trotzdem ein Neulesen auslösen, beide Kabelfarben zählen |
| Selbsttest auf GitHub | Die Spieltests bei jedem Pull-Request laufen lassen | Braucht Factorio ohne Grafik und flib auf GitHub |
| Tests beenden sich selbst | `LuaBootstrap::finish_test()` (seit Factorio 2.1.24) statt fester Laufzeit | – |
| In mehrere Mods aufteilen | Grafiken und, wo nötig, Logik auslagern | Erst wenn das Paket über 200 MB wächst |

## Verworfen

| Idee | Grund |
|---|---|
| Netzwerke als Bitmaske | Netze mit Namen sind verständlicher |
| Zusatznetze je Station | Durch verbundene Netze (Stern) ersetzt |
| Wende-Greifarm | War gebaut und wurde entfernt: Die Signale `utl-loading` und `utl-unloading` reichen, um Greifarme selbst zu schalten |
