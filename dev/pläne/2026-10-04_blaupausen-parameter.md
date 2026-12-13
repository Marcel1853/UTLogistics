# Plan: UTL-Einstellungen über Blaupausen-Parameter (Branch `feature/parameter`)

## Context

Marcel möchte beim Platzieren einer Blaupause wie im Basisspiel Parameter abfragen lassen: welche
**Ware/Menge** ein Bahnhof anfordert und welche **Rolle/Werte** er hat. Versuch 04.10. (tools/paramtest.sh):

- Parameter in einem gewöhnlichen Konstant-Kombinator an der Station: **geht** (Ware + Menge, UTL
  fordert z. B. 10 000 Eisenerz an).
- Parameter in UTL-Einstellungen (Tags von Haltestelle bzw. UTL-Station-Kombinator, z. B.
  Anforderungs-Slot `parameter-1`): **geht nicht** – Factorio zeigt sie gar nicht im Parameter-Menü.
- Headless gefunden: Factorio erkennt Parameter in **allen Abschnitten von Konstant-Kombinatoren, auch
  in einem ausgeschalteten Abschnitt** (`active = false`, gibt nichts aufs Kabel), auch in einem
  versteckten UTL-Kombinator.

Die Auftrags-/Depot-Ausgabe taugt dafür nicht: `Output.write` löscht Abschnitt 1, und die Ausgabe gibt
es nur mit Schalter + Map-Einstellung + Forschung; beim Wechsel Depot ↔ Station wird sie getauscht
(Wunsch Marcel: an die Depot-Ausgabe denken). Deshalb ein **eigener versteckter
Einstellungs-Kombinator je Station**, immer vorhanden, unverkabelt.

Lizenz Apache 2.0 + README-Badges sind im selben Branch schon erledigt (Commit c2e354e).

## Idee in einem Satz

UTL spiegelt Anforderungen, Rolle und Werte einer Station in ausgeschaltete Abschnitte eines
versteckten Kombinators. Factorio fragt Parameter darin beim Platzieren ab; nach dem Bau liest UTL die
Abschnitte zurück und übernimmt die gewählten Werte.

## Meilenstein 1 – Prototyp + grafischer Test

1. **Prototyp** `utl-station-settings` in `prototypes/entities/station-output.lua` (gleiches Muster wie
   die Ausgabe, Zeilen 9–61): Kopie von `constant-combinator`, `hidden`, verstecktes Item mit
   `placeable_by` (sonst fehlt es in Blaupausen), keine Kabelanschlüsse nötig, `operable = false`
   zur Laufzeit. Grafik: unsichtbar bzw. sehr klein; Kollision so, dass er neben der Haltestelle
   Platz findet (Muster `place_for` in `scripts/stations/output.lua:35-44`).
2. **Neue Datei** `scripts/stations/settings-combinator.lua`:
   - `ensure(station)`: wie `Output.ensure` (output.lua:49-97) – vorhandenen finden, sonst Geist
     wiederbeleben (`revive{ raise_revive = false }`), sonst bauen. **Wurde ein Geist belebt, zuerst
     `read`** (dort stehen die Parameter-Werte), dann erst schreiben.
   - `write(station)`: Abschnitt 1 (aus) = Anforderungs-Slots 1–20 (`cfg.requests`), Abschnitt 2 (aus)
     = Rolle (`utl-role`) und die Zahlenwerte aus `Fields.by_key` über ihr `signal`. Mit Signatur
     wie `output_sig`, damit nur bei Änderung geschrieben wird.
   - `read(station)`: Abschnitte → `Requests.set` je Slot, Rolle → mode/provide/request/active,
     Werte → `Fields.clamp`; danach `Roles.derive`, `Reader.read`, `Registry.config_changed`.
   - `destroy(station)` bei `Registry.on_lost`.
3. **Neues Signal** `utl-role` (`prototypes/signals/virtual-signals.lua`, klassisch + flach, Locale
   DE/EN): 1 Anbieter, 2 aktiver Anbieter, 3 Abnehmer, 4 Anbieter + Abnehmer, 5 Depot, 6 Tankstelle,
   7 Cleanup, 8 Lager.
4. **Einhängen** in `scripts/stations/init.lua`: bei `on_built` (nach `Blueprint.apply_tags`),
   `Registry.on_config_changed` (schreiben), `on_lost` (abreißen), `on_configuration_changed`
   (alle bestehenden Stationen bekommen ihren Kombinator – kein neuer Spielstand nötig).
5. **Nebenfehler**: `parameter-0…9`-Items im Leser überspringen (`scripts/stations/reader.lua`
   `collect`; `prototypes.item[name].parameter`), sonst Bedarf/Warnung für Platzhalter.
6. **Grafischer Test** mit Marcel (`tools/paramtest.sh`, Szenario angepasst, Creative Mod an, damit
   Geister sofort stehen): Blaupause mit UTL-Haltestelle, Anforderung `parameter-0`/Menge als Zahl-
   Parameter, Rolle als Zahl-Parameter → platzieren → Fenster der neuen Station zeigt die gewählte
   Ware, Menge und Rolle.

## Meilenstein 2 – nur nach Freigabe

- Selbsttest-Runde R39 (headless): Blaupause per Skript, im Einstellungs-Kombinator `parameter-0`
  durch Eisen ersetzen (`set_blueprint_entities`), bauen + wiederbeleben → Station fordert Eisen an,
  Rolle stimmt.
- Klären: Lager-Grenzen (Mindest/Höchst je Ware) und Cleanup-Filter mit aufnehmen? Netzname (Text)
  bleibt außen vor.
- GUI: kurzer Hinweis im Stationsfenster/Tooltip, dass Blaupausen-Parameter gehen; GUI_VERSION nur
  falls das Fenster umgebaut wird.
- Wiki/README DE+EN, Szenario-Hinweis, Update-Test (`tools/updatetest.sh`) mit Spielständen aus 0.0.12.

## Risiken / offene Punkte (im Meilenstein 1 prüfen)

- Platz neben der Haltestelle: zweiter versteckter Kombinator neben Ausgabe – Kollision prüfen.
- Reihenfolge beim Bau: Tags der Haltestelle kommen zuerst, der Kombinator-Geist wird danach belebt –
  er muss gewinnen (sonst bleibt `parameter-1` aus den Tags stehen).
- Station aus UTL-Station-Kombinator (ohne UTL-Haltestelle): Kombinator neben der Haltestelle, erst
  nach dem Verbinden (`Registry.relink`).

## Verifikation

- Lint + `tools/test-all.sh` nach Meilenstein 1 (nichts darf brechen).
- Grafischer Test mit Marcel.
