# Plan: train log and issues #21–#27 for 0.1.0

Approved on 13 Dec 2026, branch `feature/0.1.0`.

## The basic idea stays

Every step is measured against this:

- Few trains, full loads, short trips
- One mod that does everything; extras can be switched off
- The player's schedule is not overwritten
- UPS and FPS stay stable: nothing per tick, a fixed amount of work
- If you change nothing, you notice no difference: new switches default to the previous behaviour

## Overview

| Issue | What it is about | Status |
|---|---|---|
| – | Command for a train log to attach | done (step 1) |
| #25 | Provider is asked for ore it doesn't have | fixed (step 2) |
| #26 | Stations tab: show paused stations, filter by role | done (step 3) |
| #27 | Inventory: show paused stations | done (step 3) |
| #22 | Fuel station also as a provider | done (step 4) |
| #23 | Choose the position of the job output | done (step 5) |
| #21 | Alert for unevenly loaded wagons | done (step 6) |
| #24 | Document the development | folder `dev/` (step 7) |

## Step 1 – Train log

`/utl-log` writes a text file to `script-output/utl-log-<tick>.txt` that the player attaches to an issue.

- Content (English, own team only): header as in the UTL report, then every train with a job: from, to, state, since when, train status, schedule stop; per good and quality the amount
  ordered, in the train, available and reserved at the provider.
- An assessment per train in one sentence; stuck trains come first.
- A short history per delivery, at most 12 entries, kept on the delivery itself (`scripts/deliveries/trail.lua`).
- Everything else is only read when the command runs. No player names, no paths.
- The same live in the game: window "Debug log" (`/utl-debug`, admins only).
- Since then commands are only in `scripts/commands/`, one command per file.

## Step 2 – Order above the stock (#25)

- Cause: the job output (or the train contents through the train stop) was on the chest wire and counted as stock. Fixed in `scripts/stations/own-signals.lua`, self-test R52.
- Factorio puts the train contents on both wires of the stop. In the tick of departure they still counted as stock; fixed too, self-test R57.
- The same chest on red **and** green still counts twice, because Factorio adds both wires together (R54).

## Step 3 – Manager: pause and filter (#26, #27)

- The tabs Stations and Inventory show "(paused)"; buttons per role to filter (`scripts/gui/manager/role-filter.lua`), none pressed = show all, choice remembered per player.

## Step 4 – Fuel station as a provider (#22)

- Switch "Offer fuel", off by default. Wagons of a refuelling train are locked there (`scripts/trains/refuel-lock.lua`), "max. trains" counts both kinds. Self-test R53.

## Step 5 – Position of the job output (#23)

- Three places, 1 = as before. Changing it moves the entity and the wires stay; if the place is taken, it stays where it is and the player gets a message. Also applies to the depot output,
  blueprints and ghosts. `scripts/stations/output-place.lua`, self-test R55.
- New tab "Options" in the station window.

## Step 6 – Alert "unevenly loaded" (#21)

- Map setting `utl-uneven-alert`, off by default. When a train leaves the provider, cargo wagons of the same size are compared; there is only an alert if the emptier wagon still had room
  (wagon filters and locked slots count).
- At most one alert per station until a train leaves evenly loaded again. `scripts/deliveries/wagon-balance.lua`, self-test R56.

## Step 7 – Docs (#24)

- Structure, tests, open ideas and plans are in `dev/`, the rules for contributing in `CONTRIBUTING.md` and `AGENTS.md`. None of it goes into the mod zip.

## Verification

- After every step `tools/test-all.sh --tips`; new rounds in `tools/selftest/`, for bugs with a cross-check on the old code.
- The same number of keys in all 8 languages, files below 400 lines, windows looked at once in the game.
