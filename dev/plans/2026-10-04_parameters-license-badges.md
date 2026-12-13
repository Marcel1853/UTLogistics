# Plan: blueprint parameters (idea + feasibility) and README badges

## Context

Marcel wants two things:

1. **Blueprint parameters for UTL** (branch `feature/parameter`): put parameters into a blueprint as in the base game; when placing it the game asks for
   the values. That way you can choose per station **which good** is delivered/picked up and **which role** the station has (depot, provider, active
   provider, requester, fuel station …). First find out whether it works, then write it down as an idea.
2. **Badges at the top of the README** (Factorio version, mod version, licence) – in a branch of its own. The licence is still open (Marcel wants one
   that requires naming the author or the GitHub repository).

**Order (Marcel's wish): the licence first, then the parameter idea.**

## Step 0 – Apache 2.0 licence + README badges (branch `feature/lizenz`, first)

Decision by Marcel, 4 Oct 2026: **Apache 2.0** (naming the author/repository is required through `NOTICE`).

- Branch `feature/lizenz` from `main`.
- `LICENSE` = the official text from `/usr/share/common-licenses/Apache-2.0` (local, unchanged; no web needed). The appendix "How to apply" stays as in
  the original.
- `NOTICE` (new):
  ```
  Unified Train Logistics (UTLogistics)
  Copyright 2026 Marcel1853 (Mod-Portal: Marcel171297)
  https://github.com/Marcel1853/UTLogistics

  This product includes software developed as part of Unified Train Logistics.
  ```
  Apache 2.0 § 4d: whoever passes on UTL (or parts of it) must include the NOTICE.
- Both files go into the mod zip (`tools/package.sh` and `.github/workflows/release.yml` don't exclude them – check that they end up in the zip).
- Badges at the very top of README.md + README-de.md (below the heading):
  ```
  [![Factorio](https://img.shields.io/badge/Factorio-2.1-green)](https://factorio.com)
  [![Version](https://img.shields.io/badge/version-0.0.12-orange)](https://mods.factorio.com/mod/UTLogistics)
  [![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://github.com/Marcel1853/UTLogistics/blob/main/LICENSE)
  ```
  Plus a short section "License" at the end: Apache 2.0, include LICENSE and NOTICE when passing it on, name the repository.
  `wc -m README.md` ≤ 35 000.
- Update the version badge with every release.
- Mod portal: **Marcel** changes the licence there to "Apache License 2.0" (a setting of the mod page).
- Wiki: Home DE/EN – one sentence on the licence with a link.

## What was checked (code + official API)

- At the input UTL reads **only signals of goods**; virtual signals are skipped (`scripts/stations/reader.lua` `collect`, `Util.signal_key` returns nil
  for virtual signals). Role, thresholds and network are only in `station.config` or in blueprint **tags** (`scripts/stations/blueprint.lua`).
- API: `PrototypeBase.parameter` = "special prototypes used to parametrise blueprints". `BlueprintEntity.tags` is a free field of the mod. **Nowhere does
  it say that vanilla puts parameters into mod tags** – very likely it doesn't. What is replaced are the settings the game itself knows (e.g. signals and
  numbers in constant combinators).

**Assessment:**
- **Choosing the good: yes, already today without a change** – a constant combinator with a parameter good at the station (negative = demand; at the
  provider UTL reads the stock anyway). Has to be confirmed in the game.
- **Choosing the role/values: only through a detour** – UTL would have to read **control signals** at the input (virtual UTL signals). They would be in the
  blueprint's constant combinator and could be asked for as a number parameter. The signals per value already exist (`utl-provide-threshold`,
  `utl-request-priority`, … in `scripts/stations/fields.lua`); new would be a role signal (e.g. `utl-role`: 1 provider, 2 active provider, 3 requester, 4
  provider+requester, 5 depot, 6 fuel station, 7 cleanup, 8 storage). The network name is text → not possible as a signal (at most a network number, better
  leave it out).

## Step 2 – Check feasibility in the game

A small experiment in the scenario folder/test mod (change nothing in the real mod folder):
1. UTL train stop + constant combinator with a parameter good and a parameter number → blueprint, parametrise, place: does the dialog appear, and does UTL
   then order/offer the chosen good?
2. Check whether a parameter signal in the UTL tags (e.g. request slot) is replaced when placing (expected: no).

## Step 3 – Only after approval: implement control signals (a plan of its own)

Rough direction, to be worked out as a plan of its own after step 2:
- `reader.lua`: collect virtual `utl-…` signals from the input separately; take values from `Fields.by_key` through their `signal` while the signal is
  present (takes precedence over the window).
- New signal `utl-role` (prototype in `prototypes/signals/virtual-signals.lua`, classic + flat, locale DE/EN); set the role through `Roles.derive`, only on
  changes (`Registry.config_changed`).
- The window shows "set by signal" (field locked); raise GUI_VERSION.
- Self-test round, wiki/README DE+EN.

## Verification

- Step 0: text only – `wc -m README.md` (≤ 35 000), README DE/EN the same, look at the badges on GitHub.
- Step 2: experiment in the game with Marcel.
- Step 3 (later): `tools/test-all.sh --tips`, `tools/updatetest.sh`, a new self-test round.
