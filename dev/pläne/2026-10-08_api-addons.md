# Plan: Offenere Schnittstelle für Add-ons (Branch `feature/api`)

## Context

Marcel will ein eigenes Add-on (eigener Mod) für Rangieren und Kuppeln bauen. Gedacht ist
es für schöne Bahnhöfe und Rollenspiel, nicht für Leistung:
- Züge lassen Wagen in Ladebuchten stehen und fahren weiter.
- Rangierloks holen und bringen Wagen, stellen sie auf Abstellgleisen ab und so weiter.

**Aufteilung:** Alles Rechnerische macht das Add-on. UTL liefert nur Fahrpläne und die nötigen
Zugänge, und es darf dabei nicht langsamer werden.

**Neuer Wunsch:** Das Add-on darf **eigene Rollen** für Bahnhöfe anlegen, so wie Anbieter, Depot
oder Tankstelle.

**Heute gibt es dafür Hürden** (`trains/init.lua:119-144`, `trains/schedule.lua:214-226`,
`api/remote.lua:202`):
- Beim Ab- oder Ankuppeln bricht UTL die Lieferung als „rebuilt“ ab und löscht alle temporären Halte.
- `train_transfer_*` kennt nur **eine** alte Zug-ID (`trains/rekey.lua:41-68`).
- Man kann einen Zug nicht von UTL fernhalten, ohne ihn auf manuell zu stellen. Das bricht die
  Lieferung ab.
- Zusätzliche Halte lassen sich nicht in eine Lieferung einfügen.
- Ein- und Ausfahrten werden nicht als Ereignis gemeldet.
- `configure_station` nimmt keine fremden Schlüssel an.
- Die Rollen sind fest eingebaut.

**Für alle Mod-Autoren, nicht nur für Marcel:** Das Rangier-Add-on ist nur der Anlass. Die
Schnittstelle wird allgemein gebaut, damit jeder Mod sie nutzen kann. Beispiele:
- Rangieren und Kuppeln,
- eigene Bahnhofsarten,
- Zug-Bau-Mods,
- Statistik- und Anzeige-Mods,
- Teleporter und Aufzüge.

Keine Funktion bekommt einen Namen oder eine Bedeutung, die nur für das Rangieren passt.

Für die Leistung ihres eigenen Mods sind die Add-ons selbst verantwortlich. UTL sorgt nur dafür, dass
die Schnittstelle selbst billig bleibt, und schreibt im Wiki dazu, welche Aufrufe wie oft kommen.

## Grundsätze

- **Alles läuft über das Remote-Interface `utl`:** Neue Funktionen kommen in eine neue Datei
  `scripts/api/remote-addons.lua`, eingebunden wie `remote-more.lua`. Rückgaben sind Kopien.
- **Rückrufe an das Add-on:** Das Add-on meldet `{interface, function}` an. UTL ruft per
  `remote.call` zurück, aber nur an den Stellen unten, nie pro Tick. Ist kein Add-on angemeldet,
  kostet das nichts.
- **Mehrere Add-ons gleichzeitig:**
  - Rollen, Daten und Abschnitte sind nach Mod-Namen getrennt.
  - Zug-Filter laufen nacheinander.
  - Ein festgehaltener Zug gehört genau einem Mod. Andere Mods bekommen beim Festhalten `false`
    zurück.
- **Fehler im Add-on:** Rückrufe laufen in `pcall`. Bei einem Fehler meldet UTL ihn einmal im Log
  und macht ohne das Add-on weiter, statt abzustürzen.
- **Versionsabfrage:** `api_version()`, damit Add-ons prüfen können, was es gibt.
- **Anmeldungen liegen in `storage.addons`:** Das Add-on meldet sich in `on_init` und
  `on_configuration_changed` erneut an. Verschwindet ein Mod (`script.active_mods`), räumt UTL in
  `on_configuration_changed` auf.

## Meilenstein 1 – Züge umbauen und festhalten

**UTL kuppelt selbst nie.** Es gibt in UTL kein An- oder Abkuppeln, keine Rangierlogik und keine
Wagen-Verwaltung. Das alles macht das Add-on. UTL bekommt nur Bescheid, dass ein anderer Mod gerade
umbaut, damit es die Lieferung nicht abbricht.

1. **Umbau ohne Abbruch:**
   - `begin_train_change(train_id)` und `end_train_change({old_ids}, new_train)`. Damit lassen sich
     mehrere alte IDs auf einen neuen Zug übertragen, und aus einem Zug können zwei werden. Die
     Lieferung geht auf den Zug, den das Add-on nennt. Für den anderen Teil gibt es
     `forget_train(id)`.
   - Umsetzung: `Rekey.start/move` erweitern (`trains/rekey.lua`). `train_transfer_*` bleibt als
     Alias erhalten, wegen des SE-Aufzugs.
   - Danach wird der Laderaum neu gemessen (`Depot.measure`, `trains/depot.lua:23`). Das Manifest
     bleibt, wie es ist.
2. **Zug festhalten:**
   - `hold_train(id, mod)`: UTL schickt den Zug nirgendwohin. Er kommt aus dem Depot-Pool
     (`Depot.remove`), wird nicht verkettet, nicht als festgefahren gemeldet und nicht abgebrochen,
     auch nicht im manuellen Modus.
   - `release_train(id)`: Der Zug läuft wieder normal. Er fährt ins Depot oder setzt eine laufende
     Lieferung fort.
   - `is_held(id)` liefert, ob der Zug festgehalten wird.
   - Die Prüfungen kommen in `trains/init.lua` (`on_state` und `on_train_created`),
     `deliveries/stuck.lua` und `Depot.arrive`.
   - Daten: `storage.trains.held[id] = mod`.
3. **Halte in eine Lieferung einfügen:**
   - `add_delivery_stop(delivery_id, {where = "before_provider" | "after_provider" |
     "after_requester", stop = unit | rail = …, wait = {Wartebedingungen}})`.
   - Umsetzung: neue Funktion `Schedule.insert` in `trains/schedule.lua` (Muster `add_stop`, Z. 53).
   - Die Halte gehören zur Lieferung (`delivery.extra_stops`). `Schedule.clear` und `update_loading`
     bleiben dadurch korrekt.
4. **Ereignisse** (neue IDs in `api/public-events.lua`, ausgegeben über `get_event_ids`):
   - `on_train_arrived` und `on_train_departed`, mit Zug, Station (unit), Rolle und Lieferung (falls
     vorhanden). Ausgelöst in `on_state` in `trains/init.lua:55-110`, nur an UTL-Stationen.
   - Kosten: Ein Ereignis entsteht nur, wenn ein Zug ohnehin den Zustand wechselt. Es gibt keine
     Dauerprüfung.
   - Neue Abfrage `get_trains_at_station(unit)`: Welche Züge stehen gerade dort, und welche sind
     dorthin unterwegs? Die Daten stehen schon in `at_station` und in den Lieferungen.
   - `on_train_idle`, wenn ein Zug frei im Depot steht (`Depot.arrive`).
   - `on_train_rebuilt`, mit alten IDs, neuem Zug und den Lieferungen, die vorher daran hingen. Damit
     kann das Add-on selbst entscheiden.
5. **Selbsttest:** neue Runde in `tools/selftest/utl-selftest_0.0.1/rounds-api.lua`, wobei der
   Selbsttest selbst als Add-on mit eigenem Interface auftritt. Geprüft wird:
   - Lieferung → `begin` → Wagen per Skript abkuppeln → `end` → Lieferung lebt weiter.
   - `hold` / `release` funktionieren.
   - Ein eingefügter Halt steht im Fahrplan.
   - Die Ereignisse kommen an.

## Meilenstein 2 – Eigene Rollen und Stationsdaten

1. **Eigene Rolle anmelden** mit `register_role{mod, name, caption, tooltip, icon, base, callback}`:
   - **`base` = nil:** Die Rolle schließt alle anderen aus (wie Depot). UTL vermittelt dort nichts
     und meldet nur Ereignisse (Beispiel: Abstellgleis, Rangierdepot).
   - **`base` = "provider" | "requester" | "depot" | …:** Die Station verhält sich für den
     Dispatcher wie diese Rolle, und das Add-on bekommt zusätzlich die Ereignisse und Rückrufe
     (Beispiel: Ladebucht als Anbieter).
   - **Speicherort:** `cfg.mode = "addon"` und `cfg.addon_role = "mod/name"`. `Roles.derive`
     (`stations/roles.lua`) übernimmt die Rollen aus `base`.
   - **Stationsfenster:** In `ROLE_COLUMNS` (`gui/station/panel-main.lua:10`) kommt eine dritte
     Spalte „Add-ons“ dazu, `Main.apply_role` lernt `addon:…`. Die Beschriftung kommt als
     LocalisedString aus dem Add-on.
   - Ist das Add-on weg, wird die Station zu einer Station ohne Aufgabe. Ihre Daten bleiben erhalten.
2. **Aufträge vom Add-on:** Das Add-on darf selbst Züge losschicken. UTL führt nur den Fahrplan
   aus, die Planung macht das Add-on.
   - **Depot-Rolle des Add-ons:** Eine Rolle mit `base = "depot"` und `own_trains = true`.
     - Die Züge dort gehören dem Add-on, und UTLs Dispatcher nimmt sie nie.
     - Das Add-on findet sie über `get_idle_trains{role = "mod/name"}` und das Ereignis
       `on_train_idle`.
   - **`send_job(train_id, mod, stops)`:**
     - `stops` ist eine Liste aus Station (unit) oder Gleis, jeweils mit Wartebedingungen.
     - UTL schreibt sie als temporäre Halte (`Schedule.insert`) und merkt sich den Auftrag in
       `storage.jobs`.
     - Der Zug ist in dieser Zeit festgehalten, wie bei `hold_train`.
     - UTL meldet Ankunft und Abfahrt je Halt.
     - Am Ende kommt `on_job_finished`, dann fährt der Zug zurück ins Depot.
     - Liefert eine Auftrags-ID oder `nil` mit Grund, etwa „Zug nicht frei“ oder „Haltestelle
       fehlt“.
   - **`cancel_job(id)` und `get_job(id)`.**
   - **`create_delivery{provider, requester, item, amount, train?}`:**
     - Für Add-ons, die eine **normale** UTL-Lieferung anstoßen wollen. Sie läuft dann wie jede
       andere, mit Reservierungen und Statistik.
     - Umsetzung: `Deliveries.create` (`deliveries/deliveries.lua:50`), aber erst nach den
       üblichen Prüfungen (Netz, Länge, Bestand).
   - Beispiel Rangieren:
     - Rangierloks parken im Rangierdepot des Add-ons.
     - Das Add-on schickt sie per `send_job` zur Ladebucht und zum Abstellgleis.
     - Das Kuppeln macht das Add-on selbst.
3. **Eigene Daten je Station:**
   - Aufrufe `set_station_data(unit, mod, key, value)` und `get_station_data(unit, mod)`.
   - Gespeichert wird in `cfg.ext[mod]`. Die Daten reisen dadurch in Blaupausen und beim
     Einstellungen-Kopieren mit (`stations/blueprint.lua:43`, `stations/settings-paste.lua:14`).
   - Prüfen: Der Einstellungs-Kombinator (`stations/settings-combinator.lua`) darf `ext` und
     `addon_role` nicht überschreiben.
   - Eigene Rollen werden **nicht** über Blaupausen-Parameter abgefragt, weil die Nummern nicht
     stabil wären. Sie reisen nur im Tag mit.
4. **Eigener Abschnitt im Stationsfenster:**
   - Die Anmeldung erfolgt mit `register_gui_section{mod, interface, build, on_change}`.
   - Beim Aufbau ruft UTL `build(flow, unit, player_index)` und übergibt dabei ein leeres
     LuaGuiElement. Klicks auf Elemente mit dem Tag `utl_addon = mod` leitet UTL weiter.
   - `GUI_VERSION` wird angehoben.
   - Ebenso ein **eigener Reiter im UTL-Manager**: `register_manager_tab{mod, interface, caption,
     build}`. UTL legt den Reiter an und ruft `build(flow, player_index)`, den Inhalt baut das
     Add-on selbst, mit seinen eigenen Daten.
5. **Selbsttest:**
   - `send_job` mit zwei Halten: Ereignisse kommen, am Ende fährt der Zug zurück ins Depot, und der
     Dispatcher nimmt Züge aus dem Add-on-Depot nicht.
   - Rolle mit und ohne `base` anlegen, Haken setzen und prüfen, ob der Dispatcher sie
     berücksichtigt bzw. ignoriert.
   - Prüfen, ob Daten eine Blaupause und Copy-Paste überstehen.
   - Prüfen, was nach dem Entfernen des Add-ons passiert.

## Meilenstein 3 – Mitreden bei der Zugwahl, Doku

1. **Zugwahl:**
   - Anmeldung mit `register_train_filter{mod, interface, function}`. Der Filter wird **einmal pro
     Vermittlung** mit der Kandidatenliste aufgerufen, nicht je Zug, und zwar nur, wenn eine
     beteiligte Station eine Add-on-Rolle hat.
   - Der Filter gibt die erlaubten IDs in Wunschreihenfolge zurück.
   - Eingehängt wird er in `find_train` (`dispatcher/select.lua:334`).
2. **Neu messen:** `remeasure_train(id)`, für Züge, die das Add-on im Depot umgebaut hat.
3. **Doku und Texte:**
   - Wiki „Für Mod-Autoren“ DE und EN:
     - allgemeine Beispiele, darunter das Rangieren,
     - ein Abschnitt „Leistung“: wann welcher Rückruf kommt, was ihn teuer macht, Tipps für
       Add-on-Autoren.
   - Changelog, README-Abschnitt.
   - Zum Release dann die „Neu in UTL“-Texte.

## Verifikation

- Nach jedem Meilenstein Lint und `tools/test-all.sh` (Selbsttest mit neuen Runden, shiptest,
  setest).
- `tools/updatetest.sh` mit einem Spielstand aus 0.0.14. Neue `storage`-Tabellen ergänzt
  `scripts/core/state.lua`, eine Migration ist nur nötig, wenn bestehende Daten umgebaut werden.
- Kein Leistungseinbruch: Ohne angemeldetes Add-on laufen keine `remote.call`s. Das wird im
  Selbsttest mit `perf` verglichen.

## Idee Meilenstein 4 – eigene Ausgabe-Kombinatoren für Add-ons (Wunsch Marcel 09.10., noch nicht freigegeben)

Wie die Auftrags- und Depot-Ausgabe (`scripts/stations/output.lua`), aber vom Add-on befüllt:
- `create_output(unit, mod, name)`: UTL setzt einen Ausgabe-Kombinator neben die Haltestelle, verwaltet
  Geist/Wiederbeleben, Blaupause und Abriss mit der Station.
- `set_output(unit, mod, name, signals)`: Add-on schreibt Signale hinein; `remove_output`.

## Stand 09.10.2026 abends

- Meilenstein 2 (c74e2d2) und 3 (d210466) fertig; Doku auf 12 Wiki-Seiten je Sprache.
- Fixes: Absturz, wenn ein Add-on den Zug in einem UTL-Ereignis umbaut; Haltestelle aus Blaupausen fehlte
  manchmal (Einstellungs-Kombinator 0,75 neben die Mitte, Geister älterer Blaupausen werden verschoben).
- send_job beachtet Zuglimit/„max. Züge“ („station-full“, `ignore_limit`).
- Grafischer Test: `tools/addontest.sh` (Creative Mod), Szenarien `addontest` und
  `rangieren` (Marcels Blaupause mit neuer Kreuzung und Gegensignalen).

## Stand 10.10.2026

- Wegpunkte per Position, eigene temporäre Fahrplan-Einträge von Add-ons bleiben (own-records.lua).
- Mehrere Add-ons: Zug im Depot eines Add-ons gehört diesem („owned-by-other“); getrennte Gleisnetze
  werden per Pfadsuche abgelehnt („unreachable“, `skip_path_check`).
- Ereignisse on_station_created/_changed/_removed, on_alert, on_request_unserved.
- Signale für Netz-Kombinatoren: `set_network_signals` / `get_network_signals` (Weg 1; Weg 2 – eigener
  Modus mit Rückruf – nur bei Bedarf).
- Großer Test mit drei Test-Add-ons (`ADDONS=1 tools/loadtest.sh`, 384 Züge, 880 Stationen): Pfadsuchen für
  Wegpunkte gebündelt (Spitzen von 42 ms auf etwa 10 ms); UTL-Script 0,248 ms je Tick (ohne Add-ons 0,270).

## API-Beta 1 (10.10.2026)

GitHub-Pre-Release `api-beta-1` (Commit 81fded6), Zip mit Version 0.0.15, nicht im Mod-Portal. README DE+EN auf
main: Beta-Hinweis ganz oben (Fehler als GitHub-Issue), Kasten „Stand der Tests“ entfernt. `api_version` = 1.
Wunsch Marcel: länger testen, wird **nicht** automatisch eine bestimmte Version. Vor dem Merge nach main die
dortige Version prüfen. Inzwischen auf main: 0.0.16 (Kombinator-Fix), 0.0.17 (Blaupausen drehbar),
0.0.18 (keine fehlenden Items in Blaupausen) – alle in feature/api übernommen bis 0.0.17.

Offen: Test-Add-on yard.lua prüft Haltestellen nicht auf `valid`; main 0.0.18 noch in feature/api mergen.
