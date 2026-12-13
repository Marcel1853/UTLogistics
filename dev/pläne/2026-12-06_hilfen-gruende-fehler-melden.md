# Plan: UTL leichter benutzen – kurze Hilfen beim Bauen, klare Gründe, einfaches Melden

## Context

Marcel möchte UTL benutzerfreundlicher machen, ohne die Oberfläche vollzustopfen: wenige, einfache Funktionen, die
beim normalen Benutzen helfen, erklären, was los ist, und das Melden von Fehlern (auch nach einem Absturz)
vereinfachen. Anlass u. a. GitHub #7: „kein Zug“, obwohl zu wenig Ware bzw. ein unerreichbarer Bahnhof schuld war,
und mehrere Rückfragen (Version, Mods, Log, Spielstand).

Grundsatz: keine neuen Reiter, keine neuen Einstellungen, keine Popups beim Bauen. Jede Hilfe steht genau dort, wo
man ohnehin hinschaut, und verschwindet, sobald alles passt.

**API-Grenze (geprüft in der lokalen API-Doku 2.1.26):** Ein Mod kann keinen Browser/Link öffnen und nichts in die
normale Zwischenablage schreiben. Möglich: ein Textfeld mit schon markiertem Inhalt → Spieler drückt Strg + C.

Alles kommt auf main **ohne Versionswechsel** (Marcel sammelt fürs nächste Release).

## A. Beim normalen Benutzen

**Ein- und ausschaltbar:** neue Spieler-Einstellung „UTL: Hilfen anzeigen“ (`runtime-per-user`, Standard an) in
`settings/runtime-per-user.lua`. Sie schaltet A1 und A2 – wer selbst knobeln will, schaltet sie ab. A3/A4 sind reine
Bedienhilfen ohne Text und bleiben immer an. B1 („Warum kommt kein Zug?“) bleibt immer an, weil es keine Hilfe zum
Bauen ist, sondern den Zustand erklärt (wie die Alarme). Texte der Einstellung in 8 Sprachen, Wiki-Einstellungsseite.

### A1. „Nächster Schritt“ im Stationsfenster
Unter der vorhandenen Zustandszeile (`scripts/gui/station/panel-main.lua`, `Builder.set_status`) höchstens **eine**
Zeile, nur solange etwas Grundlegendes fehlt – sonst nichts:
- Anbieter/Abnehmer ohne Kabel am Eingang: „Kiste per rotem oder grünem Kabel an die Haltestelle anschließen.“
  (`entity.get_circuit_network` mit den Anschlüssen aus `scripts/stations/input.lua`)
- Abnehmer ohne Anforderung: „Ware in ein Anforderungs-Feld setzen.“
- Station ohne Rolle: „Rolle wählen (Anbieter, Abnehmer, Depot …).“
- Im Netz dieser Station gibt es kein Depot: „Im Netz „X“ fehlt ein Depot – eine Haltestelle mit Rolle Depot bauen.“
- Depot ohne Zug: „Einen leeren Zug auf Automatik hierher schicken.“

### A2. Netzwerk-Check im Manager (Reiter Netzwerke)
In der Netzliste links hinter jedem Netz ein kleines Warnzeichen mit Tooltip, wenn etwas fehlt: kein Depot, keine
Züge, Abnehmer ohne passenden Anbieter, keine Tankstelle (nur Hinweis), kein Cleanup (nur Hinweis). Daten sind
schon da (`storage.stations`, `storage.trains.idle`, Netzwerk-Zuordnung in `scripts/gui/manager/tab-networks.lua`).

### A3. Ware anklicken = filtern
Ein Klick auf ein Waren-Symbol im Manager (Stationen, Depots, Verlauf, Statistik) setzt den Waren-Filter auf diese
Ware; Rechtsklick auf den Filter-Knopf leert ihn wie bisher. Tags am Slot in `Widgets.add_slot`
(`scripts/gui/common/widgets.lua`), Auswertung in `scripts/gui/manager/init.lua` (wie Aktion „ware“ im Inventar).

### A4. Manager merkt sich Reiter und Filter
Beim Schließen Reiter, Waren-Filter und Suche je Spieler merken, beim Öffnen wiederherstellen
(`scripts/gui/manager/window.lua`, heute fest `selected_tab_index = 1`).

## B. Wenn etwas nicht klappt

### B1. „Warum kommt kein Zug?“ im Stationsfenster
Nur wenn ein Bedarf wartet, höchstens 3 Zeilen unter A1, z. B.:
- `[item=iron-ore,quality=rare]` Anbieter „Mine“ hat nur 1198, Bedarfs-Schwelle 10000
- `[item=iron-gear-wheel]` Kein Weg zu „Home.WN In“ – Gleise/Signale prüfen
- weitere Gründe: kein Anbieter im Netz, kein freier Zug, Züge passen nicht (Länge/Laderaum), Mindestladung nicht
  erreicht, „max. Züge“ schon unterwegs.

Der Dispatcher merkt sich je Station und Ware den letzten Grund: `storage.dispatch.why[unit][key] = { reason, tick,
a, b }`, gesetzt in `scripts/dispatcher/dispatch.lua` an den vorhandenen Stellen (keine Pools, keine Anbieter,
`reason` aus `Select.train`, `Select.full_enough`, `Select.has_room` des Abnehmers), gelöscht wo
`Warn.waiting_since(unit, key, true)` aufgerufen wird. Älter als 2 Minuten wird nicht gezeigt. Nur eine
Tabellenzuweisung je Versuch. `scripts/core/state.lua` legt `dispatch.why` an.

### B2. Fenster „Fehler melden“
Geöffnet über einen Knopf im Manager-Reiter **Alarme** und über `/utl-report`. Drei Schritte von oben nach unten:

1. **Erst prüfen – vielleicht ist es gar kein Fehler.** Das Fenster sammelt selbst, was typischerweise eigene
   Einstellungen sind, und zeigt es als kurze Liste mit „Zeigen“ (springt zur Station):
   Stationen ohne Kabel, Bedarf unter der Schwelle (aus B1), Stationen ohne Weg, Netze ohne Depot/Züge (aus A2),
   Züge mit Restladung ohne passendes Cleanup, aktuelle UTL-Warnungen. Dazu ein Hinweis auf das FAQ im Wiki.
   Ist die Liste leer: „Keine bekannten Einstellungsprobleme gefunden.“ – Diese Prüfung läuft **unabhängig** vom
   Schalter „Hilfen anzeigen“.
2. **Bestätigen:** Häkchen „Ich habe die Hinweise oben und das FAQ geprüft“. Erst dann werden Bericht und Link
   freigeschaltet – so landen weniger selbstverschuldete Fehler als Issue.
3. **Bericht und Link:**
   - Häkchen, was in den Bericht darf (ohne Häkchen nichts, keine Spielernamen, keine Pfade): Versionen
     UTL/Factorio (immer), Mod-Liste, vom Standard abweichende Karteneinstellungen, Zähler wie `/utl-status`,
     letzte 10 Warnungen.
   - Bericht als Text in einem nur lesbaren Feld, schon markiert (`select_all()` + `focus()`) → Strg + C.
   - Link zum neuen GitHub-Issue (Bug-Vorlage) in eigenem Feld zum Kopieren.
   - **Deutlich darunter, was angehängt werden soll**, mit Pfaden je System (Windows `%APPDATA%\Factorio`, Linux
     `~/.factorio`, macOS `~/Library/Application Support/factorio`):
     - `factorio-current.log` – oder nach einem Absturz und Neustart **`factorio-previous.log`**,
     - der **Spielstand** (Ordner `saves`, die .zip-Datei; ohne ihn lässt sich der Fehler oft nicht nachstellen),
     - optional ein Bildschirmfoto.
   - Alternative: Diskussion auf dem Mod-Portal.

### B3. Nach einem Absturz
UTL kann bei einem Absturz selbst nichts mehr tun. Der Weg dafür:
- Factorio zeigt seinen Fehlerdialog mit dem Fehlertext → **diesen Text kopieren** (Hinweis im Fenster B2, im Wiki
  und in der Issue-Vorlage).
- Nach dem Neustart heißt die Datei mit dem Absturz **`factorio-previous.log`** (nicht `factorio-current.log`) –
  das steht in B2, in der Vorlage und im Wiki, mit den Pfaden je System (Windows `%APPDATA%\Factorio`, Linux
  `~/.factorio`, macOS `~/Library/Application Support/factorio`).
- Das Fenster B2 funktioniert auch nach dem Neustart im (älteren) Spielstand: Versionen/Mods kommen trotzdem mit.
- Eigene Issue-Vorlage „Absturz“ mit Feld „Fehlertext aus dem Factorio-Dialog“.

### B4. GitHub-Issue-Vorlagen
`.github/ISSUE_TEMPLATE/bug_report.yml` (Pflicht-Häkchen „FAQ und UTL-Hinweise geprüft“, Was ist passiert,
Schritte, „UTL-Bericht hier einfügen“, Pflicht-Hinweis: Log und Spielstand anhängen), `crash_report.yml`
(Fehlertext aus dem Factorio-Dialog, `factorio-previous.log`, Spielstand), `feature_request.yml`, dazu `config.yml`
mit Link zum FAQ im Wiki und zur Mod-Portal-Diskussion. `.github/` kommt nicht in die Mod-Zip (`tools/package.sh`).

## Umsetzung (Dateien)

- Stationsfenster: `scripts/gui/station/panel-main.lua` (+ evtl. neues `scripts/gui/station/hints.lua` für A1/B1),
  `GUI_VERSION` in `scripts/gui/station/window.lua` erhöhen.
- Dispatcher: `scripts/dispatcher/dispatch.lua`, `scripts/dispatcher/select.lua` (Gründe), `scripts/core/state.lua`.
- Manager: `scripts/gui/manager/tab-networks.lua` (A2), `scripts/gui/common/widgets.lua` + `scripts/gui/manager/init.lua`
  (A3), `scripts/gui/manager/window.lua` (A4, `GUI_VERSION` erhöhen), `scripts/gui/manager/tab-alerts.lua` (Knopf B2).
- Neu: `scripts/gui/report/window.lua` + `init.lua` (B2), Befehl in `scripts/commands/`.
- Texte in allen 8 Sprachen (Abgleich gegen `locale/en`, gleiche Schlüsselzahl).
- Dateien unter 400 Zeilen halten (`tab-networks.lua` ist bei 282).

## Doku

Wiki DE/EN („Häufige Fragen und Fehlersuche“: Hinweise im Stationsfenster, Fehler melden, nach einem Absturz;
„UTL-Manager“: Netz-Check, Ware anklicken), README EN/DE je ein Satz – Wiki/README erst zum Release.

## Später (nicht in diesem Plan)

Tipps & Tricks überarbeiten – Marcel, 06.12.: „müssen wir jetzt nicht“.

## Reihenfolge

1. B1 + A1 (Stationsfenster, gleicher Platz) · 2. A3 + A4 (klein) · 3. A2 · 4. B2 + B3 + B4.
Nach jedem Schritt Tests, Commit auf main (ohne Versionswechsel), kurz melden.

## Verifikation

- `tools/test-all.sh --tips` nach jedem Schritt.
- Selbsttest: neue Remote-Funktion `get_waiting_reasons(unit)`; Prüfung in Runde R37, dass der Grund
  „Mindestladung“ gesetzt und nach der Lieferung weg ist.
- Gegenprobe mit dem Spielstand aus GitHub #7 (Mods per `--sync-mods`): „Smelter.Iron In“ zeigt „nur
  1198, Schwelle 10000“, „Home.WN In“ zeigt „kein Weg“.
- Schalter „Hilfen anzeigen“ aus: A1/A2 verschwinden, B1 und die Prüfliste in B2 bleiben.
- Grafisch (eigener Test-Ordner): Stationsfenster mit Hinweisen, Netz-Check, Ware anklicken, Manager
  wieder öffnen (Reiter/Filter bleiben), Fenster „Fehler melden“ (Prüfliste, Bestätigungs-Häkchen schaltet Bericht
  frei, markierter Text, Strg + C, Hinweise zu Log und Spielstand).
