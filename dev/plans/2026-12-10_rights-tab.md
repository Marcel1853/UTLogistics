# Plan: tab "Rights" in the UTL Manager (approved 10 Dec 2026)

Reason: Marcel, 10 Dec: not every player should be allowed to pause. Admins and team leaders should be able to give rights to other players, also for certain networks, in a
tab of its own that only admins and leaders see. Built on the existing team system (`scripts/core/teams.lua`: leaders, admins may always, /utl-admin).

**Step 1 is already on main (8be33c2):** "Pause everything" applies per team; pausing a network or everything is only for admins and team leaders (`Pause.may`).

## Who counts as a "manager"
- **Admin** (Factorio admin) – always, for every team (as today).
- **Team leader** – if there are teams (`Teams.active()`), for their own team.
- Without teams (everyone in one force) there are no leaders: then only the admin manages. In single player you are the admin.

## The tab "Rights"
- Only visible to managers (for everyone else the tab is missing completely).
- At the top: team choice (only for admins, otherwise the own team).
- List of the team's players: name, online/offline, leader yes/no.
- Checkboxes for the rights per player (see below). For rights on networks a choice "all networks" or certain networks.
- Managing leaders (appointing/removing) moves here from the Settings tab – only the values stay there.

## Rights that can be given (proposal)
| Right | Today | With the plan |
|---|---|---|
| Pause/resume a network | managers (since step 1) | managers + whoever got the right (all or certain networks) |
| "Pause everything" (shortcut) | managers (since step 1) | managers + whoever got the right |
| Link/unlink networks | **everyone** | managers + whoever got the right (all or certain networks) – **decision by Marcel** |
| Change team values (Settings tab) | leaders/admin | leaders/admin + whoever got the right |

Not in this plan: station settings. Factorio itself controls who may open a station window (permission groups in the admin menu); UTL doesn't add a second lock on top.

## Principle
Rights **allow something extra** – without them only managers may do it. No "protecting a network" against managers.

## Technical
- `storage.rights[force_index][player_index] = { pause = true | { [network] = true }, pause_all = true, links = true | { [network] = true }, team_values = true }`
- One place for all checks: `Rights.may(player, right, place, network)` in `scripts/core/rights.lua` (manager → true; otherwise look up the right). `Pause.may` and the buttons
  for linking/settings ask there.
- A player leaves the team / a force is deleted: the rights are lost (as for leaders, `TeamConfig.forget`).
- Buttons without the right: greyed out with the tooltip "Only admins, team leaders and players with the right".
- Remote interface: `get_rights(force, player)` / `set_rights(...)` (read-only for other mods? – open).
- Texts in 8 languages, raise the manager's `GUI_VERSION`, wiki "UTL Manager" + "Teams and surfaces".

## Checks
- Self-test: set/check rights through remote (manager, right for all networks, right for one network, without a right).
- Graphically: the tab is only visible to the admin; button greyed out without the right. A multiplayer test with two players needs a second client – possibly a headless server +
  graphical client.

## Open for Marcel
1. Should **linking/unlinking networks** also be limited to managers + players with the right (today everyone)?
2. Are the four rights above enough, or is something missing?
3. Move managing leaders to the "Rights" tab – yes?

## Decisions by Marcel (10 Dec 2026)
"Yes to all three": linking/unlinking only for managers + players with the right; the four rights are enough; managing leaders moves to the "Rights" tab.
