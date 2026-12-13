# Plan: make UTL easier to use – short hints while building, clear reasons, simple reporting

## Context

Marcel wants to make UTL more user-friendly without cluttering the interface: a few simple functions that help in normal use, explain what is going on, and make
reporting bugs (also after a crash) easier. One reason was GitHub #7: "no train", although too little of the good or an unreachable station was to blame, and several
follow-up questions (version, mods, log, save).

Principle: no new tabs, no new settings, no popups while building. Every hint is exactly where you look anyway, and disappears as soon as everything is fine.

**API limit (checked in the local API docs 2.1.26):** a mod can't open a browser/link and can't write to the normal clipboard. Possible: a text field with its content
already selected → the player presses Ctrl + C.

Everything goes to main **without a version change** (Marcel collects for the next release).

## A. In normal use

**Can be turned on and off:** new player setting "UTL: Show hints" (`runtime-per-user`, on by default) in `settings/runtime-per-user.lua`. It switches A1 and A2 – players
who want to work it out themselves turn it off. A3/A4 are pure conveniences without text and always stay on. B1 ("Why is no train coming?") always stays on because it
isn't a building hint but explains the state (like the alerts). Texts of the setting in 8 languages, wiki settings page.

### A1. "Next step" in the station window
Below the existing status line (`scripts/gui/station/panel-main.lua`, `Builder.set_status`) at most **one** line, only while something basic is missing – otherwise
nothing:
- Provider/requester without a wire at the input: "Connect the chest to the train stop with a red or green wire." (`entity.get_circuit_network` with the connectors from
  `scripts/stations/input.lua`)
- Requester without a request: "Put a good into a request slot."
- Station without a role: "Choose a role (provider, requester, depot …)."
- There is no depot in this station's network: "Network "X" has no depot – build a train stop with the role depot."
- Depot without a train: "Send an empty train here in automatic mode."

### A2. Network check in the manager (tab Networks)
A small warning icon with a tooltip after each network in the list on the left if something is missing: no depot, no trains, requesters without a matching provider, no
fuel station (only a note), no cleanup (only a note). The data already exists (`storage.stations`, `storage.trains.idle`, network assignment in
`scripts/gui/manager/tab-networks.lua`).

### A3. Click a good = filter
A click on a goods icon in the manager (stations, depots, history, statistics) sets the goods filter to this good; right-click on the filter button clears it as before.
Tags on the slot in `Widgets.add_slot` (`scripts/gui/common/widgets.lua`), handled in `scripts/gui/manager/init.lua` (like the action "ware" in the inventory).

### A4. The manager remembers tab and filter
When closing, remember the tab, goods filter and search per player, and restore them when opening (`scripts/gui/manager/window.lua`, today fixed
`selected_tab_index = 1`).

## B. When something doesn't work

### B1. "Why is no train coming?" in the station window
Only if a request is waiting, at most 3 lines below A1, e.g.:
- `[item=iron-ore,quality=rare]` provider "Mine" only has 1198, request threshold 10000
- `[item=iron-gear-wheel]` no path to "Home.WN In" – check tracks/signals
- further reasons: no provider in the network, no free train, trains don't fit (length/cargo space), minimum load not reached, "max. trains" already on the way.

The dispatcher remembers the last reason per station and good: `storage.dispatch.why[unit][key] = { reason, tick, a, b }`, set in `scripts/dispatcher/dispatch.lua` at the
existing places (no pools, no providers, `reason` from `Select.train`, `Select.full_enough`, `Select.has_room` of the requester), deleted where
`Warn.waiting_since(unit, key, true)` is called. Older than 2 minutes isn't shown. Only one table assignment per attempt. `scripts/core/state.lua` creates `dispatch.why`.

### B2. Window "Report a problem"
Opened by a button in the manager tab **Alerts** and by `/utl-report`. Three steps from top to bottom:

1. **Check first – maybe it isn't a bug.** The window itself collects what are typically the player's own settings and shows it as a short list with "Show" (jumps to the
   station): stations without a wire, demand below the threshold (from B1), stations without a path, networks without a depot/trains (from A2), trains with leftover cargo
   without a matching cleanup, current UTL alerts. Plus a pointer to the FAQ in the wiki. If the list is empty: "No known setting problems found." – This check runs
   **regardless** of the switch "Show hints".
2. **Confirm:** checkbox "I have checked the notes above and the FAQ". Only then are the report and the link unlocked – so fewer self-inflicted errors end up as issues.
3. **Report and link:**
   - Checkboxes for what may go into the report (nothing without a checkbox, no player names, no paths): UTL/Factorio versions (always), mod list, map settings that differ
     from the default, counters like `/utl-status`, last 10 alerts.
   - Report as text in a read-only field, already selected (`select_all()` + `focus()`) → Ctrl + C.
   - Link to a new GitHub issue (bug template) in a field of its own for copying.
   - **Clearly below it what should be attached**, with paths per system (Windows `%APPDATA%\Factorio`, Linux `~/.factorio`, macOS
     `~/Library/Application Support/factorio`):
     - `factorio-current.log` – or after a crash and restart **`factorio-previous.log`**,
     - the **save** (folder `saves`, the .zip file; without it the bug often can't be reproduced),
     - optionally a screenshot.
   - Alternative: the discussion on the mod portal.

### B3. After a crash
UTL can't do anything itself during a crash. The way to handle it:
- Factorio shows its error dialog with the error text → **copy this text** (note in window B2, in the wiki and in the issue template).
- After the restart the file with the crash is called **`factorio-previous.log`** (not `factorio-current.log`) – this is in B2, in the template and in the wiki, with the
  paths per system (Windows `%APPDATA%\Factorio`, Linux `~/.factorio`, macOS `~/Library/Application Support/factorio`).
- Window B2 also works after the restart in the (older) save: versions/mods are included anyway.
- A separate issue template "Crash" with a field "Error text from the Factorio dialog".

### B4. GitHub issue templates
`.github/ISSUE_TEMPLATE/bug_report.yml` (required checkbox "FAQ and UTL notes checked", what happened, steps, "Paste the UTL report here", required note: attach the log and
save), `crash_report.yml` (error text from the Factorio dialog, `factorio-previous.log`, save), `feature_request.yml`, plus `config.yml` with a link to the FAQ in the wiki and
to the mod portal discussion. `.github/` doesn't go into the mod zip (`tools/package.sh`).

## Implementation (files)

- Station window: `scripts/gui/station/panel-main.lua` (+ possibly a new `scripts/gui/station/hints.lua` for A1/B1), raise `GUI_VERSION` in
  `scripts/gui/station/window.lua`.
- Dispatcher: `scripts/dispatcher/dispatch.lua`, `scripts/dispatcher/select.lua` (reasons), `scripts/core/state.lua`.
- Manager: `scripts/gui/manager/tab-networks.lua` (A2), `scripts/gui/common/widgets.lua` + `scripts/gui/manager/init.lua` (A3), `scripts/gui/manager/window.lua` (A4, raise
  `GUI_VERSION`), `scripts/gui/manager/tab-alerts.lua` (button B2).
- New: `scripts/gui/report/window.lua` + `init.lua` (B2), command in `scripts/commands/`.
- Texts in all 8 languages (compared with `locale/en`, same number of keys).
- Keep files below 400 lines (`tab-networks.lua` is at 282).

## Docs

Wiki DE/EN ("FAQ and troubleshooting": hints in the station window, reporting a problem, after a crash; "UTL Manager": network check, clicking a good), README EN/DE one
sentence each – wiki/README only for the release.

## Later (not in this plan)

Rework tips & tricks – Marcel, 6 Dec: "we don't have to do that now".

## Order

1. B1 + A1 (station window, same place) · 2. A3 + A4 (small) · 3. A2 · 4. B2 + B3 + B4.
After every step tests, commit to main (without a version change), a short report.

## Verification

- `tools/test-all.sh --tips` after every step.
- Self-test: new remote function `get_waiting_reasons(unit)`; check in round R37 that the reason "minimum load" is set and gone after the delivery.
- Cross-check with the save from GitHub #7 (mods through `--sync-mods`): "Smelter.Iron In" shows "only 1198, threshold 10000", "Home.WN In" shows "no path".
- Switch "Show hints" off: A1/A2 disappear, B1 and the checklist in B2 stay.
- Graphically (its own test folder): station window with hints, network check, clicking a good, reopening the manager (tab/filter stay), window "Report a problem"
  (checklist, the confirmation checkbox unlocks the report, selected text, Ctrl + C, notes on log and save).
