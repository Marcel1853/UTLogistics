# Plan: UTL settings through blueprint parameters (branch `feature/parameter`)

## Context

When placing a blueprint, Marcel wants to be asked for parameters as in the base game: which **good/amount** a station requests and which
**role/values** it has. Experiment on 4 Oct (tools/paramtest.sh):

- Parameters in an ordinary constant combinator at the station: **works** (good + amount, UTL requests e.g. 10 000 iron ore).
- Parameters in UTL settings (tags of the train stop or the UTL station combinator, e.g. request slot `parameter-1`): **doesn't work** – Factorio
  doesn't show them in the parameter menu at all.
- Found headless: Factorio recognises parameters in **all sections of constant combinators, even in a section that is switched off** (`active = false`,
  puts nothing on the wire), also in a hidden UTL combinator.

The job/depot output isn't suitable: `Output.write` clears section 1, and the output only exists with the switch + map setting + technology; it's
swapped when changing depot ↔ station (Marcel's wish: think of the depot output). So: a **hidden settings combinator of its own per station**, always
present, not wired.

The Apache 2.0 licence + README badges are already done in the same branch (commit c2e354e).

## The idea in one sentence

UTL mirrors a station's requests, role and values into switched-off sections of a hidden combinator. Factorio asks for parameters in there when
placing; after building, UTL reads the sections back and takes over the chosen values.

## Milestone 1 – Prototype + graphical test

1. **Prototype** `utl-station-settings` in `prototypes/entities/station-output.lua` (same pattern as the output, lines 9–61): a copy of
   `constant-combinator`, `hidden`, hidden item with `placeable_by` (otherwise it's missing in blueprints), no wire connections needed,
   `operable = false` at runtime. Graphics: invisible or very small; collision so that it fits beside the train stop (pattern `place_for` in
   `scripts/stations/output.lua:35-44`).
2. **New file** `scripts/stations/settings-combinator.lua`:
   - `ensure(station)`: like `Output.ensure` (output.lua:49-97) – find an existing one, otherwise revive a ghost (`revive{ raise_revive = false }`),
     otherwise build. **If a ghost was revived, `read` first** (the parameter values are in there), only then write.
   - `write(station)`: section 1 (off) = request slots 1–20 (`cfg.requests`), section 2 (off) = role (`utl-role`) and the numbers from
     `Fields.by_key` through their `signal`. With a signature like `output_sig`, so it's only written on changes.
   - `read(station)`: sections → `Requests.set` per slot, role → mode/provide/request/active, values → `Fields.clamp`; then `Roles.derive`,
     `Reader.read`, `Registry.config_changed`.
   - `destroy(station)` in `Registry.on_lost`.
3. **New signal** `utl-role` (`prototypes/signals/virtual-signals.lua`, classic + flat, locale DE/EN): 1 provider, 2 active provider, 3 requester, 4
   provider + requester, 5 depot, 6 fuel station, 7 cleanup, 8 storage.
4. **Hook in** `scripts/stations/init.lua`: in `on_built` (after `Blueprint.apply_tags`), `Registry.on_config_changed` (write), `on_lost` (remove),
   `on_configuration_changed` (all existing stations get their combinator – no new save needed).
5. **Side bug**: skip `parameter-0…9` items in the reader (`scripts/stations/reader.lua` `collect`; `prototypes.item[name].parameter`), otherwise
   there is demand/an alert for placeholders.
6. **Graphical test** with Marcel (`tools/paramtest.sh`, adjusted scenario, Creative Mod on so ghosts are built at once): blueprint with a UTL train
   stop, request `parameter-0`/amount as a number parameter, role as a number parameter → place it → the new station's window shows the chosen good,
   amount and role.

## Milestone 2 – only after approval

- Self-test round R39 (headless): blueprint by script, replace `parameter-0` by iron in the settings combinator (`set_blueprint_entities`), build +
  revive → the station requests iron, the role is right.
- Clarify: include the storage limits (minimum/maximum per good) and cleanup filters? The network name (text) stays out.
- GUI: a short note in the station window/tooltip that blueprint parameters work; GUI_VERSION only if the window is restructured.
- Wiki/README DE+EN, scenario note, update test (`tools/updatetest.sh`) with saves from 0.0.12.

## Risks / open points (check in milestone 1)

- Room beside the train stop: a second hidden combinator beside the output – check the collision.
- Order when building: the tags of the train stop come first, the combinator ghost is revived afterwards – it must win (otherwise `parameter-1` from
  the tags stays).
- Station from a UTL station combinator (without a UTL train stop): combinator beside the train stop, only after connecting (`Registry.relink`).

## Verification

- Lint + `tools/test-all.sh` after milestone 1 (nothing may break).
- Graphical test with Marcel.
