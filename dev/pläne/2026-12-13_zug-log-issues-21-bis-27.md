# Plan: Zug-Log und Issues #21–#27 für 0.1.0

Freigegeben am 13.12.2026, Branch `feature/0.1.0`.

## Die Grundidee bleibt

Jeder Schritt wird daran gemessen:

- Wenige Züge, volle Ladungen, kurze Wege
- Ein Mod, der alles kann; Zusätze sind abschaltbar
- Der Fahrplan des Spielers wird nicht überschrieben
- UPS und FPS brechen nicht ein: nichts je Tick, feste Arbeitsmenge
- Wer nichts umstellt, merkt keinen Unterschied: neue Schalter stehen auf dem bisherigen Verhalten

## Übersicht

| Issue | Worum es geht | Stand |
|---|---|---|
| – | Befehl für ein Zug-Log zum Anhängen | fertig (Schritt 1) |
| #25 | Anbieter soll Erz liefern, das er nicht hat | behoben (Schritt 2) |
| #26 | Stationen-Reiter: Pause zeigen, nach Rolle filtern | fertig (Schritt 3) |
| #27 | Inventar: Pause bei den Stationen zeigen | fertig (Schritt 3) |
| #22 | Tankstelle auch als Anbieter | fertig (Schritt 4) |
| #23 | Position der Auftrags-Ausgabe wählen | fertig (Schritt 5) |
| #21 | Warnung bei ungleich beladenen Wagen | fertig (Schritt 6) |
| #24 | Entwicklung dokumentieren | Ordner `dev/` (Schritt 7) |

## Schritt 1 – Zug-Log

`/utl-log` schreibt eine Textdatei nach `script-output/utl-log-<Tick>.txt`, die der Spieler an ein Issue hängt.

- Inhalt (Englisch, nur das eigene Team): Kopf wie im UTL-Bericht, dann jeder Zug mit Auftrag: von, nach, Zustand,
  seit wann, Zugstatus, Fahrplan-Halt; je Ware und Qualität bestellt, im Zug, beim Anbieter vorhanden und reserviert.
- Einschätzung je Zug in einem Satz; hängende Züge stehen oben.
- Kurzer Verlauf je Lieferung, höchstens 12 Einträge direkt an der Lieferung (`scripts/deliveries/trail.lua`).
- Alles andere wird erst beim Befehl gelesen. Keine Spielernamen, keine Pfade.
- Dasselbe live im Spiel: Fenster „Debug-Log“ (`/utl-debug`, nur Admins).
- Befehle liegen seitdem nur in `scripts/commands/`, ein Befehl je Datei.

## Schritt 2 – Bestellung über dem Bestand (#25)

- Ursache: Die Auftrags-Ausgabe (oder der Zuginhalt über die Haltestelle) hing am Kabel der Kisten und zählte als
  Bestand. Behoben in `scripts/stations/own-signals.lua`, Selbsttest R52.
- Dieselbe Kiste an Rot **und** Grün zählt weiter doppelt, weil Factorio beide Kabel zusammenzählt (R54).

## Schritt 3 – Manager: Pause und Filter (#26, #27)

- Reiter Stationen und Inventar zeigen „(pausiert)“; Knöpfe je Rolle zum Filtern (`scripts/gui/manager/role-filter.lua`),
  keiner gedrückt = alle zeigen, Auswahl je Spieler gemerkt.

## Schritt 4 – Tankstelle als Anbieter (#22)

- Schalter „Treibstoff anbieten“, Standard aus. Wagen eines tankenden Zugs sind dort gesperrt
  (`scripts/trains/refuel-lock.lua`), „max. Züge“ zählt beide Arten. Selbsttest R53.

## Schritt 5 – Position der Auftrags-Ausgabe (#23)

- Drei Plätze, 1 = wie bisher. Beim Umstellen wird das Bauteil versetzt, die Kabel bleiben; ist der Platz belegt,
  bleibt es stehen und der Spieler bekommt einen Hinweis. Gilt auch für Depot-Ausgabe, Blaupausen und Geister.
  `scripts/stations/output-place.lua`, Selbsttest R55.
- Neuer Reiter „Optionen“ im Stationsfenster.

## Schritt 6 – Warnung „Ungleich beladen“ (#21)

- Karteneinstellung `utl-uneven-alert`, Standard aus. Beim Abfahren vom Anbieter werden gleich große Güterwagen
  verglichen; gewarnt wird nur, wenn der leerere Wagen noch Platz hatte (Ladefilter und Sperre zählen mit).
- Höchstens eine Warnung je Station, bis wieder ein Zug gleichmäßig beladen abfährt.
  `scripts/deliveries/wagon-balance.lua`, Selbsttest R56.

## Schritt 7 – Doku (#24)

- Aufbau, Tests, offene Ideen und Pläne liegen in `dev/`, die Regeln zum Mitmachen in `CONTRIBUTING.md` und `AGENTS.md`.
  Nichts davon kommt in die Mod-Zip.

## Verifikation

- Nach jedem Schritt `tools/test-all.sh --tips`; neue Runden in `tools/selftest/`, bei Fehlern mit Gegenprobe am alten Code.
- Gleiche Schlüsselzahl in allen 8 Sprachen, Dateien unter 400 Zeilen, Fenster einmal im Spiel angesehen.
