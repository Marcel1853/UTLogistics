# Architecture

How UTL works inside, for people who want to change it. The code is the reference; this page tells you where to look
and which decisions are deliberate. Comments in the code are still mostly German and are being translated.

## Principles

- **One mod, one `storage`.** Every Factorio mod has its own `storage`, so a split mod could not share stations, trains
  and deliveries directly. UTL is divided into modules instead. Only if the package gets too big for the mod portal
  would parts move into separate mods, connected through the remote interface.
- **Few trains, full loads, short trips.**
- **The player's schedule stays intact.** UTL only adds temporary stops. Train groups and interrupts keep working.
- **No `on_tick`.** One heartbeat with fixed work budgets, everything else is event driven.

## Folders

```
control.lua            wires the modules together, no logic
prototypes/            entities, items, recipes, signals, technologies, tips & tricks scenes
settings/              startup, map and player settings
scripts/
  core/                storage layout, events, heartbeat, settings, rights, teams, research
  stations/            registry, signal reader, roles, station values, outputs, blueprints, networks
  dispatcher/          provider index, requests, train selection, path cache, top-up
  deliveries/          deliveries, reservations, statistics, stuck detection
  trains/              depots, schedules, refuelling, cleanup, wagon filters, train ids
  alerts/              warnings
  readout/             network combinator
  parameter/           parameter planner
  compat/              Cargo Ships, Space Exploration
  api/                 remote interface, events and add-ons
  commands/            one file per chat command, and commands only here
  gui/                 one folder per window, and windows only here; shared parts in gui/common/
  lib/                 helpers and logging; also helpers that the scenarios load
locale/<language>/     en, de, pt-BR, ru, zh-CN, fr, es-ES, pl
migrations/            <version>-<topic>.lua
scenarios/             playable examples and the load test map
tools/                 tests, packaging, graphics scripts (not in the released zip)
dev/                   this documentation (not in the released zip)
```

`explain-panel.lua`, `signs.lua` and `sandbox.lua` in `scripts/lib/` are used by the scenarios only. Do not move them:
saved games of a scenario contain a copy of its script, which loads these paths.

## Events and heartbeat

Modules register handlers with `Events.on` (`scripts/core/events.lua`); everything is bound to `script` once, at the end
of `control.lua`. Filters of all handlers for the same event are merged, so a handler must still check which entity it got.

The heartbeat (`scripts/core/heartbeat.lua`) is the only periodic handler. It runs every 10 ticks by default and only
while there are stations, deliveries or network combinators. A module adds a task with
`Heartbeat.add_task(name, every, fn, offset)`. `every` counts heartbeats, `offset` keeps tasks from piling up in the same tick.

| Task | Runs every | Limit per run |
|---|---|---|
| Read station signals | heartbeat | 20 stations (map setting) |
| Dispatcher | 3 heartbeats | 2 new deliveries (map setting), 20 requesters |
| Stuck trains | 30 heartbeats | 50 deliveries |
| Low fuel or leftover cargo in depots | 60 heartbeats | 3 trains sent off |

## Storage

`scripts/core/state.lua` describes the whole layout, with a comment for each table. It only adds missing tables and may run
any number of times. The most important ones:

| Table | Content |
|---|---|
| `storage.stations` | stations by unit number, plus the set of changed ones (`dirty`) |
| `storage.trains` | free trains per network (`idle`), home depots, service trips |
| `storage.deliveries` | running deliveries, reservations, trains on the way |
| `storage.dispatch` | provider index per item, waiting requests |
| `storage.network_links` | connected networks |

An item is identified by a key `type|name|quality`; use `Util.signal_key` and `Util.split_key`.

Never keep state that affects the game in plain Lua locals. It is lost on load and causes desyncs in multiplayer. A
local cache is fine only if it can be rebuilt without changing any result.

## Stations

There are two ways to build a station, and they use the same logic: the UTL train stop, or a normal train stop wired to
a station combinator. `stations/input.lua` picks the right connector.

`stations/reader.lua` reads the circuit signals in turns. Positive amounts are supply, negative amounts are demand; the
request slots in the window count as demand too. Signals that UTL itself puts on the wire are subtracted first
(`own-signals.lua`). If nothing changed, no new tables are created.

Station values are defined once, in `stations/fields.lua`. Windows, blueprints, copy and paste, and the remote interface
all read that list, so a new value belongs there.

Roles are provider, requester, depot, fuel station, cleanup and storage. `stations/roles.lua` derives them from the settings.
Add-ons can register their own.

Networks have names. A station belongs to one network. Networks can be connected as a star: the centre helps its partners
and they help the centre, but partners do not help each other.

## Dispatcher

`dispatcher/dispatch.lua` runs the cycle, `select.lua` picks the candidates:

1. **Index:** only stations marked as changed are entered into the provider index again.
2. **Requests:** higher priority first, then the one that has waited longest. Demand is the request minus what is on the way.
3. **Providers:** at most 50 are looked at and 3 are tried. Order: rank (for example cleanup stations set to "reserve"),
   priority, available amount, distance.
4. **Train:** comes from the pools of the matching networks and must fit both stations in length. More cargo wins, then
   the shorter distance. Pre-selection uses stored values only; the game is asked for the best 3 candidates.
5. **Path:** `reach.lua` caches whether a stop can be reached from a depot. At most one new path search per run. The cache is
   dropped when rails or signals change, and after an hour at the latest.

After unloading, refuelling or cleanup a train can take its next job right away (`Dispatch.chain`). If no train comes,
`why.lua` stores the reason for the station window.

## Deliveries

A delivery goes through `to_provider` → `loading` → `to_requester` → `unloading`. Progress comes from
`on_train_changed_state`, never from polling. The amount is reserved at the provider until departure (`outgoing`) and at the
requester until it is unloaded (`incoming`).

Deliveries are cancelled if a station disappears, a player takes over the train or the train is rebuilt. Cancelling
removes UTL's stops, releases the reservations and adds an entry to the history.

## Schedules

UTL inserts temporary records behind the current stop (`trains/schedule.lua`). They vanish after departure and affect only
this train, even in a train group. Each stop gets two records: a rail waypoint directly in front of the station, then the
station itself. The waypoint makes the train go to exactly this stop if several share a name.

The vanilla train limit does not apply to waypoints, so UTL checks it itself, together with its own "max. trains" value.

`own-records.lua` remembers which temporary records UTL wrote, so records from other mods or interrupts are left alone.

Everything depends on `train.id`, and the id changes when wagons are coupled or a train passes a space elevator.
`trains/rekey.lua` moves all entries to the new id. A new table keyed by train id has to be added there.

## Windows

- Only open windows are refreshed, at most once per second, and only the visible tab.
- Lists update their existing rows (`gui/common/list.lua`), so the scroll position stays.
- If you change the structure of a window, raise its `GUI_VERSION`. Windows left open in older saves are then closed instead of
  being refreshed with the wrong layout.

## Performance rules

1. No `on_tick`, and no loop over all trains or stations in one tick.
2. Split work into budgets and continue in the next run.
3. React to events where possible, and use event filters.
4. Path searches are expensive: limit them, cache them, ask only for few candidates.
5. In code that runs often, create no new tables and join no strings.
6. Measure. `tools/loadtest.sh` builds 384 trains and 880 stations; UTL took about 0.24 ms per tick there in version 0.0.19.

## Migrations

- Prototype renamed: JSON migration.
- Existing `storage` data changed: Lua migration `migrations/<version>-<topic>.lua`. It runs once per save, **before**
  `on_configuration_changed`, so check that the tables exist.
- Only a new table: add it to `state.lua`, no migration needed.
- Never change the type of an entity silently. It gets a new `unit_number` and existing references break.

## Remote interface

Other mods use the interface `utl` (`scripts/api/`). It is documented in the wiki under
[For mod authors](https://github.com/Marcel1853/UTLogistics/wiki/For-mod-authors). Existing functions keep their names and
meaning.
