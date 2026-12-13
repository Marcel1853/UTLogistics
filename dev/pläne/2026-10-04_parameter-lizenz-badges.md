# Plan: Blaupausen-Parameter (Idee + Machbarkeit) und README-Badges

## Context

Marcel möchte zwei Dinge:

1. **Blaupausen-Parameter für UTL** (Branch `feature/parameter`): Wie im Basisspiel Parameter in eine
   Blaupause setzen; beim Platzieren fragt das Spiel die Werte ab. Damit soll man pro Bahnhof wählen
   können, **welche Ware** geliefert/abgeholt wird und **welche Rolle** die Station hat (Depot,
   Anbieter, aktiver Anbieter, Abnehmer, Tankstelle …). Erst klären, ob das geht, dann als Idee
   aufschreiben.
2. **Badges oben in der README** (Factorio-Version, Mod-Version, Lizenz) – in einem eigenen Branch.
   Die Lizenz ist noch offen (Marcel möchte eine, bei der man ihn bzw. sein GitHub-Repo nennen muss).

**Reihenfolge (Wunsch Marcel): zuerst die Lizenz, dann die Parameter-Idee.**

## Schritt 0 – Lizenz Apache 2.0 + README-Badges (Branch `feature/lizenz`, zuerst)

Entscheidung Marcel 04.10.2026: **Apache 2.0** (Nennung von ihm/Repo Pflicht über `NOTICE`).

- Branch `feature/lizenz` von `main`.
- `LICENSE` = offizieller Text aus `/usr/share/common-licenses/Apache-2.0` (lokal, unverändert; kein
  Web nötig). Der Anhang „How to apply“ bleibt wie im Original.
- `NOTICE` (neu):
  ```
  Unified Train Logistics (UTLogistics)
  Copyright 2026 Marcel1853 (Mod-Portal: Marcel171297)
  https://github.com/Marcel1853/UTLogistics

  This product includes software developed as part of Unified Train Logistics.
  ```
  Apache 2.0 § 4d: wer UTL (oder Teile) weitergibt, muss die NOTICE mitgeben.
- Beide Dateien kommen ins Mod-Zip (`tools/package.sh` und `.github/workflows/release.yml` schließen
  sie nicht aus – prüfen, dass sie im Zip landen).
- README.md + README-de.md ganz oben (unter der Überschrift) Badges:
  ```
  [![Factorio](https://img.shields.io/badge/Factorio-2.1-green)](https://factorio.com)
  [![Version](https://img.shields.io/badge/version-0.0.12-orange)](https://mods.factorio.com/mod/UTLogistics)
  [![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://github.com/Marcel1853/UTLogistics/blob/main/LICENSE)
  ```
  Dazu am Ende ein kurzer Abschnitt „Lizenz“ / „License“: Apache 2.0, bei Weitergabe LICENSE und
  NOTICE mitgeben, Repo nennen. `wc -m README.md` ≤ 35 000.
- Version-Badge bei jedem Release mitziehen.
- Mod-Portal: Lizenz dort stellt **Marcel** auf „Apache License 2.0“ um (Einstellung der Mod-Seite).
- Wiki: Home DE/EN – ein Satz zur Lizenz mit Link.

## Stand der Prüfung (Code + offizielle API)

- UTL liest am Eingang **nur Waren-Signale**; virtuelle Signale werden übergangen
  (`scripts/stations/reader.lua` `collect`, `Util.signal_key` gibt für virtuelle Signale nil).
  Rolle, Schwellen, Netz stehen nur in `station.config` bzw. in Blaupausen-**Tags**
  (`scripts/stations/blueprint.lua`).
- API: `PrototypeBase.parameter` = „spezielle Prototypen, mit denen man Blaupausen parametrisiert“.
  `BlueprintEntity.tags` ist ein freies Feld der Mod. **Nirgends steht, dass Vanilla Parameter in
  Mod-Tags einsetzt** – sehr wahrscheinlich nicht. Ersetzt werden die Einstellungen, die das Spiel
  selbst kennt (z. B. Signale und Zahlen in Konstant-Kombinatoren).

**Einschätzung:**
- **Ware wählbar: ja, schon heute ohne Änderung** – Konstant-Kombinator mit Parameter-Ware an der
  Station (negativ = Bedarf; am Anbieter liest UTL ohnehin den Bestand). Muss im Spiel bestätigt werden.
- **Rolle/Werte wählbar: nur über einen Umweg** – UTL müsste **Steuersignale** am Eingang lesen
  (virtuelle UTL-Signale). Die stehen dann im Konstant-Kombinator der Blaupause und
  können als Parameter-Zahl abgefragt werden. Die Signale je Wert gibt es schon
  (`utl-provide-threshold`, `utl-request-priority`, … in `scripts/stations/fields.lua`); neu wäre
  ein Rollen-Signal (z. B. `utl-role`: 1 Anbieter, 2 aktiver Anbieter, 3 Abnehmer, 4 Anbieter+Abnehmer,
  5 Depot, 6 Tankstelle, 7 Cleanup, 8 Lager). Der Netzname ist Text → als Signal nicht möglich
  (höchstens Netz-Nummer, eher weglassen).

## Schritt 2 – Machbarkeit im Spiel prüfen 

Ein kleiner Versuch im Szenario-Ordner/Testmod (nichts im echten Mod-Ordner ändern):
1. UTL-Haltestelle + Konstant-Kombinator mit Parameter-Ware und Parameter-Zahl → Blaupause,
   parametrisieren, platzieren: kommt der Dialog, und bestellt/bietet UTL danach die gewählte Ware?
2. Prüfen, ob ein Parameter-Signal in den UTL-Tags (z. B. Anforderungs-Slot) beim Platzieren ersetzt
   wird (erwartet: nein).

## Schritt 3 – Nur nach Freigabe: Steuersignale umsetzen (eigener Plan)

Grobe Richtung, wird nach Schritt 2 als eigener Plan ausgearbeitet:
- `reader.lua`: virtuelle `utl-…`-Signale aus dem Eingang getrennt sammeln; Werte aus
  `Fields.by_key` über ihr `signal` übernehmen, solange das Signal anliegt (Vorrang vor dem Fenster).
- Neues Signal `utl-role` (Prototyp in `prototypes/signals/virtual-signals.lua`, klassisch + flach,
  Locale DE/EN); Rolle über `Roles.derive` setzen, nur bei Änderung (`Registry.config_changed`).
- Fenster zeigt „per Signal gesetzt“ (Feld gesperrt); GUI_VERSION erhöhen.
- Selbsttest-Runde, Wiki/README DE+EN.

## Verifikation

- Schritt 0: nur Text – `wc -m README.md` (≤ 35 000), README DE/EN gleich, Badges auf GitHub ansehen.
- Schritt 2: Versuch im Spiel mit Marcel.
- Schritt 3 (später): `tools/test-all.sh --tips`, `tools/updatetest.sh`, neue Selbsttest-Runde.
