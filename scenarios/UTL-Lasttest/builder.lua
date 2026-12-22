--- Builds the test network on a surface of its own with lab tiles:
---   * Grid of "City Block 4" (without bridges) from an own blueprint book:
---     4-track corridors (2 per direction, right-hand traffic), junctions with chain signals,
---     grid size 224. Trains can turn at every junction and take the shortest way.
---   * Stations on sidings at the outer corridor track, one per side and
---     corridor section (between two junctions), with chain/block signals.
---   * Provider/requester/fuel station/cleanup with infinity chests, inserters and power.
---
--- Branch/merge pieces (Factorio 2.x) were determined by a search in the game.
--- Given relative to a straight rail (odd coordinates).
local CityBlock = require("__UTLogistics__/scenarios/UTL-Lasttest/cityblock")
local Places = require("__UTLogistics__/scenarios/UTL-Lasttest/places")
local Equipment = require("__UTLogistics__/scenarios/UTL-Lasttest/equipment")
local Blocks = require("__UTLogistics__/scenarios/UTL-Lasttest/blocks")

local Builder = {}

local Track = require("__UTLogistics__/scenarios/UTL-Lasttest/track-pieces")
local O, RIGHT, E_TO_SE, SE_TO_E, DIAGONAL_SE, DIVERGE, MERGE = Track.O, Track.RIGHT, Track.E_TO_SE, Track.SE_TO_E, Track.DIAGONAL_SE, Track.DIVERGE, Track.MERGE

local direction_of = Equipment.direction_of

local SPAN = 160     -- branch to merge: platform + 2 waiting positions (trains of up to 5 parts)
local GAP = 6        -- room for the chain signal in front of the branch
local BLOCK = 224    -- grid size of the city blocks
local YARD_TRACKS = 12 -- depot tracks per yard (fits inside the block)
local YARD_LENGTH = 48 -- length of a depot track (trains of up to 5 parts)

local stats = { rails = 0, failed = 0, signals = 0, signals_failed = 0, equipment = 0, wires_failed = 0, blocks = 0 }
local surface, force
-- What is built: `tracks` = rails and signals, `stations` = train stops, devices, trains, poles.
-- The scenario UTL-Lasttest already has the rail network in the map and only builds the stations.
local tracks, stations = true, true
-- Set a (vanilla) train limit at depots, fuel stations and cleanups? The load test handles that with
-- UTL's "max. trains" (cfg.vanilla_limits = false), the other scenarios keep the train limit.
local vanilla_limits = true

local function add(p, v, k) return { p[1] + v[1] * k, p[2] + v[2] * k } end
local function xy(position) return { position.x, position.y } end
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] end

local function rail(name, dir, pos)
  if not tracks then return nil end
  local e = surface.create_entity({ name = name, position = pos, direction = dir % 16, force = force })
  if e then stats.rails = stats.rails + 1 else stats.failed = stats.failed + 1 end
  return e
end

local function pieces(list, base)
  for _, p in ipairs(list) do rail(p[1], p[2], { base[1] + p[3], base[2] + p[4] }) end
end

--- Straight line from `from` in the direction `o` over `length` tiles (both ends included).
local function straight(o, from, length)
  for k = 0, length, 2 do rail("straight-rail", O[o].rail, add(from, O[o].f, k)) end
end

--- Signal to the right of the rail for the direction `o`, searched along the rail.
--- `chain` = chain signal (in front of branches: a train only goes if its way behind it is free).
local function signal(o, pos, count_failure, chain, only_back, only_forward)
  if not tracks then return true end
  local dir = (O[o].dir + 8) % 16
  local name = chain and "rail-chain-signal" or "rail-signal"
  local offsets = only_back and { 0, -1, -2, -3, -4 } or only_forward and { 0, 1, 2, 3, 4 }
    or { 0, 1, -1, 2, -2, 3, -3, 4, -4 }
  for _, d in ipairs(offsets) do
    local p = add(pos, O[o].f, d)
    if surface.can_place_entity({ name = name, position = p, direction = dir, force = force }) then
      surface.create_entity({ name = name, position = p, direction = dir, force = force })
      stats.signals = stats.signals + 1
      return true
    end
  end
  if count_failure ~= false then stats.signals_failed = stats.signals_failed + 1 end
  return false
end

--- Siding with a train stop, branch at `pa` (main track) in the direction `o`.
local function siding(o, pa, spec)
  local f, r = O[o].f, O[o].r
  local pb = add(pa, f, SPAN)
  pieces(DIVERGE[o], pa)
  pieces(MERGE[o], pb)
  local from = add(add(pa, f, 20), r, 6)
  straight(o, from, SPAN - 40)
  -- Signals as in a tested blueprint: branch and merge
  -- are just before or after a roundabout. In front of the merge (main track and exit) and
  -- between merge and roundabout chain signals, so that no train stops in the merge
  -- and blocks the main track; behind the branch a block signal, so that a waiting train on the
  -- main track leaves the branch free.
  signal(o, add(add(pa, f, -(GAP / 2 + 0.5)), r, 1.5), true, true) -- chain signal in front of the branch
  signal(o, add(add(pa, f, 9.5), r, 1.5))                          -- main track behind the branch
  signal(o, add(add(pa, f, 18.5), r, 7.5))                         -- entrance to the siding
  signal(o, add(add(pa, f, SPAN / 2 + 0.5), r, 1.5))               -- main track between branch and merge
  signal(o, add(add(pb, f, -9.5), r, 1.5), true, true)             -- main track in front of the merge
  signal(o, add(add(pb, f, -21.5), r, 7.5), true, true)            -- exit in front of the merge
  signal(o, add(add(pb, f, 1.5), r, 1.5), true, true)              -- between merge and roundabout
  -- two waiting positions behind the platform (one train length each) so that up to 3 trains can queue
  signal(o, add(add(pb, f, -61.5), r, 7.5))
  signal(o, add(add(pb, f, -99.5), r, 7.5))
  if not stations then return nil end
  -- variant: UTL train stop or normal train stop + UTL station combinator next to it
  local stop = surface.create_entity({ name = spec.combinator and "train-stop" or "utl-train-stop",
    position = add(add(pb, f, -26), r, 8), direction = O[o].dir, force = force, raise_built = true })
  stop.backer_name = spec.combinator and spec.kind ~= "depot" and ("[item=utl-station-combinator] " .. spec.name)
    or spec.name
  -- (Vanilla) train limit only at depots (one train per track), fuel stations and cleanups (platform + 2
  -- waiting positions) and only if wanted. Provider, requester and storage are always handled by UTL's
  -- "max. trains" – the load test checks the mod, not vanilla.
  if vanilla_limits and spec.kind == "depot" then
    stop.trains_limit = 1
  elseif vanilla_limits and (spec.kind == "fuel" or spec.kind == "cleanup") then
    stop.trains_limit = 3
  end
  spec.stop = stop
  local signal_target
  if spec.combinator then
    -- Provider: behind the train stop (close to the chests); otherwise in front of it.
    -- (Fluids: the tanks are further out – behind the train stop the wire is long enough)
    local fluid = spec.item and prototypes.fluid[spec.item] ~= nil
    local along = (spec.kind == "provider" or fluid) and -2 or 2
    local combinator = surface.create_entity({ name = "utl-station-combinator",
      position = add(xy(stop.position), f, along), direction = O[o].dir, force = force })
    spec.combinator_entity = combinator
    if combinator then
      stats.combinators = (stats.combinators or 0) + 1
      -- output → train stop (that is how UTL knows which train stop belongs to the combinator)
      combinator.get_wire_connector(defines.wire_connector_id.combinator_output_green, true)
        .connect_to(stop.get_wire_connector(defines.wire_connector_id.circuit_green, true))
      -- only report it now: when it is built, UTL assigns the combinator to the train stop via this wire
      script.raise_script_built({ entity = combinator })
      signal_target = combinator.get_wire_connector(defines.wire_connector_id.combinator_input_green, true)
    end
  end
  if spec.kind ~= "depot" then
    spec.bay = Equipment.equip({ surface = surface, force = force, stats = stats }, stop, f, r, spec, signal_target)
  end
  -- train position: locomotive 3 tiles behind the train stop, wagons 7 tiles further each
  local head = add(add(xy(stop.position), r, -2), f, -3)
  return { head = head, back = { -f[1], -f[2] }, dir = O[o].dir }
end

--- Returns the depot stops (with the train position).
local function yard(X, Y, spec_of)
  local row = Y + 101             -- access (horizontal)
  local ya = row + 14             -- branch at the corridor track
  local K = YARD_TRACKS
  local row_exit = row + 20 + 6 * (K - 1)
  -- remove the block signals of the city block at entrance and exit
  for _, area in ipairs({
    { { X + 62, ya - 24 }, { X + 63, ya + 10 } },
    { { X + 257, row_exit - 4 }, { X + 258, row_exit + 24 } },
  }) do
    if not tracks then break end
    for _, sig in pairs(surface.find_entities_filtered({ area = area, type = { "rail-signal", "rail-chain-signal" } })) do sig.destroy() end
  end
  -- entrance
  signal("N", { X + 62.5, ya + 4.5 }, true, true, true)            -- chain signal in front of the branch
  pieces(RIGHT.N, { X + 61, ya })
  local xd = X + 77
  straight("E", { X + 75, row }, 2)
  signal("E", { X + 75.5, row + 1.5 }, true, true)                  -- in front of the ladder of switches
  pieces(E_TO_SE, { xd, row })
  local d0 = { xd + 11, row + 5 }
  for j = 0, 3 * (K - 1) do rail("straight-rail", DIAGONAL_SE, add(d0, { 1, 1 }, 2 * j)) end
  -- collecting track
  local c0 = { xd + 22 + YARD_LENGTH + 11, row + 15 }
  for j = 0, 3 * (K - 1) do rail("straight-rail", DIAGONAL_SE, add(c0, { 1, 1 }, 2 * j)) end
  local clast = add(c0, { 1, 1 }, 6 * (K - 1))
  pieces(SE_TO_E, clast)
  local x_exit = clast[1] + 11
  straight("E", { x_exit, row_exit }, X + 245 - x_exit)
  signal("E", { X + 243.5, row_exit + 1.5 }, true, true)            -- in front of the merge into the corridor
  pieces(RIGHT.E, { X + 245, row_exit })
  -- signal of the corridor in front of the merge of the exit: chain signal
  if tracks then
    local at = { X + BLOCK + 33.5, Y + 159.5 }
    for _, sig in pairs(surface.find_entities_filtered({ type = "rail-signal",
      area = { { at[1] - 0.6, at[2] - 0.6 }, { at[1] + 0.6, at[2] + 0.6 } } })) do
      sig.destroy()
      signal("S", at, true, true)
    end
  end
  -- depot tracks
  local stops = {}
  for k = 0, K - 1 do
    local dk = add(d0, { 1, 1 }, 6 * k)
    pieces(SE_TO_E, dk)
    local yk, xs = row + 10 + 6 * k, xd + 22 + 6 * k
    local xe = xs + YARD_LENGTH
    straight("E", { xs, yk }, YARD_LENGTH)
    pieces(E_TO_SE, { xe, yk })
    signal("E", { xs + 1.5, yk + 1.5 })                             -- entrance to the depot track
    signal("E", { xe - 0.5, yk + 1.5 }, true, true)                 -- exit of the depot track (in front of the collecting track)
    if stations then
      local spec = spec_of(k)
      local stop = surface.create_entity({ name = spec.combinator and "train-stop" or "utl-train-stop",
        position = { xe - 3, yk + 2 }, direction = O.E.dir, force = force, raise_built = true })
      stop.backer_name = spec.name
      if vanilla_limits then stop.trains_limit = 1 end
      spec.stop = stop
      if spec.combinator then
        spec.combinator_entity = surface.create_entity({ name = "utl-station-combinator",
          position = { xe - 5, yk + 2 }, direction = O.E.dir, force = force })
        if spec.combinator_entity then
          stats.combinators = (stats.combinators or 0) + 1
          spec.combinator_entity.get_wire_connector(defines.wire_connector_id.combinator_output_green, true)
            .connect_to(stop.get_wire_connector(defines.wire_connector_id.circuit_green, true))
          script.raise_script_built({ entity = spec.combinator_entity }) -- only report it once wired
        end
      end
      stops[#stops + 1] = { spec = spec, front = { head = { xe - 6, yk }, back = { -1, 0 }, dir = O.E.dir } }
    end
  end
  stats.yards = (stats.yards or 0) + 1
  return stops
end

local NAMES = { S = "straight-rail", A = "curved-rail-a", B = "curved-rail-b", H = "half-diagonal-rail",
  G = "rail-signal", K = "rail-chain-signal", P = "big-electric-pole", R = "radar" }
local EXTRAS = { P = true, R = true } -- poles/radars only after the stations (those have priority)

--- Place a city block with its corner at (x0, y0). Overlapping pieces of the neighbouring block (shared
--- corridors) already exist – create_entity then simply fails.
local function city_block(x0, y0, extras)
  if not extras then stats.blocks = stats.blocks + 1 end
  if (extras and not stations) or (not extras and not tracks) then return end
  for _, e in ipairs(CityBlock) do
    if (EXTRAS[e[1]] or false) == extras then
      local ok = surface.create_entity({ name = NAMES[e[1]], position = { x0 + e[2], y0 + e[3] }, direction = e[4], force = force })
      if extras and ok then stats[e[1] == "R" and "radars" or "poles"] = (stats[e[1] == "R" and "radars" or "poles"] or 0) + 1 end
    end
  end
  if extras then
    -- power for radars and poles: energy source with a medium pole next to a big pole in the middle of the block
    local eei = surface.create_entity({ name = "electric-energy-interface", position = { x0 + 48, y0 + 90 }, force = force })
    if eei then
      eei.power_production = 2000000
      eei.electric_buffer_size = 20000000
    end
    surface.create_entity({ name = "medium-electric-pole", position = { x0 + 48.5, y0 + 86.5 }, force = force })
  end
end

--- Remove the signals of the city block on the station side of the outer track (branch and
--- merge are there now; siding() places the station signals).
local function clear_signals(o, pa)
  if not tracks then return end
  local f, r = O[o].f, O[o].r
  local from = add(add(pa, f, -10), r, 1.5)
  local to = add(add(pa, f, SPAN + 6), r, 1.5)
  local area = { { math.min(from[1], to[1]) - 0.6, math.min(from[2], to[2]) - 0.6 },
    { math.max(from[1], to[1]) + 0.6, math.max(from[2], to[2]) + 0.6 } }
  for _, sig in pairs(surface.find_entities_filtered({ area = area, type = { "rail-signal", "rail-chain-signal" } })) do
    sig.destroy()
  end
end

--- Roundabout sides without a station (edge of the map, depot blocks): as at the other roundabouts, put the
--- exit signal behind the merge of the roundabout (otherwise it is in front of it) and the
--- entrance chain signal in front of the first branch. `used` = keys of the sidings that were built.
local function plain_crossings(n, ox, oy, used)
  local limit = BLOCK * n + 100
  local function inside(p) return p[1] >= ox and p[2] >= oy and p[1] <= ox + limit and p[2] <= oy + limit end
  local function fix(o, pa)
    if used[o .. ":" .. pa[1] .. ":" .. pa[2]] then return end
    local f, r = O[o].f, O[o].r
    local old = add(add(pa, f, -7.5), r, 1.5)
    if inside(old) then
      for _, sig in pairs(surface.find_entities_filtered({ type = "rail-signal",
        area = { { old[1] - 0.6, old[2] - 0.6 }, { old[1] + 0.6, old[2] + 0.6 } } })) do
        sig.destroy()
        signal(o, add(add(pa, f, -3.5), r, 1.5), false)
      end
    end
    -- entrance: the chain signal of the roundabout is behind its first branch → move it in front of it
    local entry = add(add(pa, f, SPAN + 5.5), r, 1.5)
    if inside(entry) then
      for _, sig in pairs(surface.find_entities_filtered({ type = "rail-chain-signal",
        area = { { entry[1] - 0.6, entry[2] - 0.6 }, { entry[1] + 0.6, entry[2] + 0.6 } } })) do
        sig.destroy()
        signal(o, add(add(pa, f, SPAN + 1.5), r, 1.5), false, true)
      end
    end
  end
  for k = 0, n do
    for l = -1, n do
      local x, y0 = BLOCK * k + ox, BLOCK * l + oy
      fix("S", { x + 35, y0 + 81 })
      fix("N", { x + 61, y0 + 239 })
      local y, x0 = BLOCK * k + oy, BLOCK * l + ox
      fix("W", { x0 + 239, y + 35 })
      fix("E", { x0 + 81, y + 61 })
    end
  end
end

--- Build everything. Returns surface, stations, trains and area.
--- Optional (other scenarios): `cfg.surface` = name of the surface; `cfg.assign(places, span)`
--- assigns the station places itself (list of specs per place, nil = place stays free); a spec
--- with kind = "depot" and `cars` becomes a depot on the siding with one train.
--- `cfg.mode`: "track" = only rails and signals, "stations" = only everything else (the rail network is
--- already in the map, built with "track" from the same `cfg`), otherwise everything.
function Builder.build(cfg)
  tracks, stations = cfg.mode ~= "stations", cfg.mode ~= "track"
  vanilla_limits = cfg.vanilla_limits ~= false
  local name = cfg.surface or "utl-lasttest"
  surface = game.surfaces[name] or game.create_surface(name)
  surface.generate_with_lab_tiles = true
  surface.always_day = true
  -- Team of the structure: `cfg.force` applies to everything, `depot.force`/`spec.force` per station
  -- (the scenario UTL-Teams uses this to build four teams on one map).
  local base = game.forces[cfg.force or "player"] or game.forces["player"]
  force = base
  local n = cfg.grid
  -- Offset on the surface: several grids side by side (that is how the scenario UTL-Teams builds four
  -- separate city block grids that do not touch).
  local ox, oy = (cfg.origin or {})[1] or 0, (cfg.origin or {})[2] or 0
  stats = { rails = 0, failed = 0, signals = 0, signals_failed = 0, equipment = 0, wires_failed = 0, blocks = 0 }
  local size = BLOCK * n + 320
  surface.request_to_generate_chunks({ ox + size / 2, oy + size / 2 }, math.ceil(size / 64) + 1)
  surface.force_generate_chunk_requests()

  for kx = 0, n - 1 do
    for ky = 0, n - 1 do city_block(BLOCK * kx + ox, BLOCK * ky + oy, false) end
  end

  -- Depot blocks are only depot blocks: there are no stations on any of their four
  -- sides (the sidings would be inside the block).
  local skip = {}
  for _, depot in ipairs(cfg.depots) do
    for _, b in ipairs(depot.blocks) do
      local X, Y = BLOCK * b[1] + ox, BLOCK * b[2] + oy
      skip["N:" .. (X + 61) .. ":" .. (Y + 239)] = true
      skip["S:" .. (X + BLOCK + 35) .. ":" .. (Y + 81)] = true
      skip["E:" .. (X + 81) .. ":" .. (Y + 61)] = true
      skip["W:" .. (X + 239) .. ":" .. (Y + BLOCK + 35)] = true
    end
  end

  local built = { surface = surface, stations = {}, trains = {} }
  local count = 0
  local function next_combinator()
    count = count + 1
    return count % 4 == 0 -- every fourth station: normal train stop + UTL combinator
  end

  -- depots in their blocks
  for d, depot in ipairs(cfg.depots) do
    force = game.forces[depot.force or ""] or base
    for _, b in ipairs(depot.blocks) do
      local stops = yard(BLOCK * b[1] + ox, BLOCK * b[2] + oy, function()
        return { kind = "depot", depot = d, name = depot.name, combinator = next_combinator() }
      end)
      for _, entry in ipairs(stops) do
        built.stations[#built.stations + 1] = entry.spec
        local t = Equipment.train({ surface = surface, force = force }, entry.front, depot.cars, depot.name, depot.wagon)
        if t then built.trains[#built.trains + 1] = t end
      end
    end
  end

  -- stations onto the station places (order of the places: row by row)
  local places = Places.slots(n, skip, ox, oy)
  local specs = cfg.assign and cfg.assign(places, BLOCK * n) or Places.assign(cfg, places, BLOCK * n)
  local used = {}
  for i, place in ipairs(places) do
    local spec = specs[i]
    if spec then
      used[place.o .. ":" .. place.pa[1] .. ":" .. place.pa[2]] = true
      force = game.forces[spec.force or ""] or base
      -- stations that accept and give away are controlled by the job output of the UTL train stop
      spec.combinator = next_combinator() and not (spec.kind == "storage" or spec.offer)
      clear_signals(place.o, place.pa)
      local front = siding(place.o, place.pa, spec)
      built.stations[#built.stations + 1] = spec
      if front and spec.kind == "depot" and spec.cars then
        local t = Equipment.train({ surface = surface, force = force }, front, spec.cars, spec.name, spec.wagon)
        if t then built.trains[#built.trains + 1] = t end
      end
    end
  end

  if tracks then
    plain_crossings(n, ox, oy, used)
    stats.signals_merged = Blocks.fit(surface, { { ox - 40, oy - 40 }, { ox + size + 40, oy + size + 40 } }, { ox, oy })
  end

  for kx = 0, n - 1 do
    for ky = 0, n - 1 do city_block(BLOCK * kx + ox, BLOCK * ky + oy, true) end
  end

  force = base
  force.bulk_inserter_capacity_bonus = 11
  built.stats = stats
  built.size = size
  built.blocks = n
  built.areas = { { { ox - 40, oy - 40 }, { ox + size + 40, oy + size + 40 } } }
  local first = built.stations[1] and built.stations[1].stop
  built.start = first and { x = first.position.x, y = first.position.y - 6 }
  return built
end

return Builder
