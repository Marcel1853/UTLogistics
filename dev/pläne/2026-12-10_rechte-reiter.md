# Plan: Reiter „Rechte“ im UTL-Manager (freigegeben 10.12.2026)

Anlass: Marcel, 10.12.: Pausieren soll nicht jeder Mitspieler dürfen. Admin und Team-Leiter sollen Mitspielern Rechte
zuteilen können, auch für bestimmte Netze, in einem eigenen Reiter, den nur Admin und Leiter sehen. Aufbauen auf dem
vorhandenen Team-System (`scripts/core/teams.lua`: Leiter, Admins dürfen immer, /utl-admin).

**Schritt 1 ist schon auf main (8be33c2):** „Alles pausieren“ gilt je Team; Netz und alles pausieren nur Admins und
Team-Leiter (`Pause.may`).

## Wer zählt als „Verwalter“
- **Admin** (Factorio-Admin) – immer, für jedes Team (wie heute).
- **Team-Leiter** – wenn es Teams gibt (`Teams.active()`), für das eigene Team.
- Ohne Teams (alle in einer Force) gibt es keine Leiter: dann verwaltet nur der Admin. Im Einzelspieler ist man Admin.

## Der Reiter „Rechte“
- Nur sichtbar für Verwalter (bei allen anderen fehlt der Reiter ganz).
- Oben: Team-Auswahl (nur für Admins, sonst das eigene Team).
- Liste der Mitspieler des Teams: Name, online/offline, Leiter ja/nein.
- Je Spieler Häkchen für die Rechte (siehe unten). Für netzbezogene Rechte eine Auswahl „alle Netze“ oder bestimmte Netze.
- Die Leiter-Verwaltung (Leiter ernennen/entfernen) zieht aus dem Reiter Einstellungen hierher um – dort bleiben nur die Werte.

## Zuteilbare Rechte (Vorschlag)
| Recht | Heute | Mit Plan |
|---|---|---|
| Netz pausieren/fortsetzen | Verwalter (seit Schritt 1) | Verwalter + wem zugeteilt (alle oder bestimmte Netze) |
| „Alles pausieren“ (Shortcut) | Verwalter (seit Schritt 1) | Verwalter + wem zugeteilt |
| Netze verbinden/trennen | **jeder** | Verwalter + wem zugeteilt (alle oder bestimmte Netze) – **Entscheidung Marcel** |
| Team-Werte ändern (Reiter Einstellungen) | Leiter/Admin | Leiter/Admin + wem zugeteilt |

Nicht in diesem Plan: Stationseinstellungen. Wer ein Stationsfenster öffnen darf, regelt Factorio selbst
(Berechtigungsgruppen im Admin-Menü); UTL legt keine zweite Sperre darüber.

## Grundsatz
Rechte **erlauben zusätzlich** – ohne Zuteilung dürfen nur Verwalter. Kein „Netz schützen“ gegen Verwalter.

## Technik
- `storage.rights[force_index][player_index] = { pause = true | { [netz] = true }, pause_all = true, links = true | { [netz] = true }, team_values = true }`
- Eine Stelle für alle Prüfungen: `Rights.may(player, right, place, network)` in `scripts/core/rights.lua`
  (Verwalter → true; sonst Zuteilung nachsehen). `Pause.may` und die Verbinden-/Einstellungs-Knöpfe fragen dort.
- Spieler verlässt das Team / Force gelöscht: seine Rechte verfallen (wie bei den Leitern, `TeamConfig.forget`).
- Knöpfe ohne Recht: ausgegraut mit Tooltip „Nur Admins, Team-Leiter und Berechtigte“.
- Remote-Schnittstelle: `get_rights(force, player)` / `set_rights(...)` (nur lesen für andere Mods? – offen).
- Texte 8 Sprachen, `GUI_VERSION` Manager erhöhen, Wiki „UTL-Manager“ + „Teams und Oberflächen“.

## Prüfung
- Selbsttest: Rechte setzen/prüfen über Remote (Verwalter, Zuteilung alle Netze, Zuteilung ein Netz, ohne Recht).
- Grafisch: Reiter nur beim Admin sichtbar; Knopf ausgegraut ohne Recht. Mehrspieler-Test mit zwei
  Spielern braucht einen zweiten Client – evtl. headless Server + grafischer Client.

## Offen für Marcel
1. Sollen **Netze verbinden/trennen** künftig auch nur Verwalter + Berechtigte dürfen (heute jeder)?
2. Reichen die vier Rechte oben, oder fehlt etwas?
3. Leiter-Verwaltung in den Reiter „Rechte“ umziehen – ja?

## Entscheidungen Marcel (10.12.2026)
„Ja zu allen drei“: Verbinden/Trennen nur noch Verwalter + Berechtigte; die vier Rechte reichen; Leiter-Verwaltung zieht in den Reiter „Rechte“.
