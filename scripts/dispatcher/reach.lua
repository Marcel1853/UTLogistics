--- Reachability cache: can a train from depot A reach train stop B?
--- The path search is the most expensive step when creating a delivery (several ms on large
--- maps). The key is the depot *name* + surface: depot stops with the same name are
--- practically always next to each other, so one search is enough for all trains of that depot.
--- Everything is dropped as soon as the rail network changes (rails, signals built/removed),
--- and every hour to be safe.
local Log = require("scripts.lib.log")

local Reach = {}

local MAX_AGE = 60 * 60 * 60
-- At most this many *new* path searches per dispatcher run (~1–4 ms each on large maps; load test: 1);
-- the rest follows in the next run. Prevents stutter when many requests arrive at once.
local SEARCHES_PER_RUN = 1
local searches_left = SEARCHES_PER_RUN
local PATH_STEPS = 20000

-- Rails and signals: building/removing changes what can be reached.
Reach.TOPOLOGY_TYPES = {
  "straight-rail", "curved-rail-a", "curved-rail-b", "half-diagonal-rail", "rail-ramp",
  "elevated-straight-rail", "elevated-curved-rail-a", "elevated-curved-rail-b",
  "elevated-half-diagonal-rail", "legacy-straight-rail", "legacy-curved-rail",
  "rail-signal", "rail-chain-signal",
}

local function cache()
  local reach = storage.dispatch.reach
  if not reach or game.tick - reach.created > MAX_AGE then
    reach = { created = game.tick, from = {} }
    storage.dispatch.reach = reach
  end
  return reach.from
end

--- At the start of every dispatcher run: refill the budget for new path searches.
function Reach.begin_run()
  searches_left = SEARCHES_PER_RUN
end

--- Budget for new path searches used up in this run?
function Reach.exhausted()
  return searches_left <= 0
end

--- Rail network changed: forget everything.
function Reach.invalidate()
  storage.dispatch.reach = nil
end

--- Can `train` (standing in the depot `depot_stop`) reach the train stop `stop`?
--- A real search only happens the first time per depot name. Returns nil when the
--- search budget of this run is used up (then try again in the next run).
function Reach.check(train, depot_stop, stop, ignore_budget)
  -- Train stop without a rail (e.g. blueprint: the stop is built before the rail): not a destination. Do not
  -- cache, the rail may follow any moment. request_train_path would abort with an error here.
  if not (stop and stop.valid and stop.connected_rail) then
    Log.debug_once("no-rail:" .. (stop and stop.valid and stop.unit_number or "?"),
      "Train stop " .. Log.stop_name(stop) .. " has no rail: no train is sent there until there is one.")
    return false
  end
  if not (depot_stop and depot_stop.valid) then return false end
  local from = cache()
  -- Key with team: two teams can have depots with the same name on the same surface.
  -- Only depots share the entry by name; other starting stops (follow-up trip from the
  -- requester, fuel/cleanup station) can have the same name on separate rail networks.
  local unit_of = storage.stations.by_stop[depot_stop.unit_number]
  local station = unit_of and storage.stations.by_unit[unit_of]
  local key = (station and station.config.roles.depot)
    and (depot_stop.surface_index .. ":" .. depot_stop.force_index .. "|" .. depot_stop.backer_name)
    or ("from|" .. depot_stop.unit_number)
  local by_stop = from[key]
  if not by_stop then
    by_stop = {}
    from[key] = by_stop
  end
  local unit = stop.unit_number
  local known = by_stop[unit]
  if known ~= nil then return known end
  if not ignore_budget then
    if searches_left <= 0 then return nil end
    searches_left = searches_left - 1
  end
  local result = game.train_manager.request_train_path({
    train = train,
    goals = { { train_stop = stop } },
    steps_limit = PATH_STEPS,
  })
  known = result.found_path == true
  by_stop[unit] = known
  if not known and Log.on() then
    Log.debug("Train " .. train.id .. " cannot reach " .. Log.stop_name(stop) .. " from " .. Log.stop_name(depot_stop)
      .. " (path search, remembered until the rails change).")
  end
  return known
end

--- Can `train` reach the train stop `to` from the train stop `from`? For trips with several
--- stops (second provider): the train leaves `from` in the direction of the stop, with locomotives at
--- both ends also backwards. Cached per starting stop like `check`, same search budget.
function Reach.between(train, from, to, ignore_budget)
  if not (from and from.valid and to and to.valid) then return false end
  local rail = from.connected_rail
  if not (rail and to.connected_rail) then
    Log.debug_once("no-rail:" .. (rail and to.unit_number or from.unit_number),
      "Train stop " .. Log.stop_name(rail and to or from) .. " has no rail: no train is sent there until there is one.")
    return false
  end
  local both = #train.locomotives.front_movers > 0 and #train.locomotives.back_movers > 0
  local cached = cache()
  local key = "stop|" .. from.unit_number .. (both and "|2" or "|1")
  local by_stop = cached[key]
  if not by_stop then
    by_stop = {}
    cached[key] = by_stop
  end
  local known = by_stop[to.unit_number]
  if known ~= nil then return known end
  if not ignore_budget then
    if searches_left <= 0 then return nil end
    searches_left = searches_left - 1
  end
  local forward = from.connected_rail_direction
  local starts = { { rail = rail, direction = forward, is_front = true } }
  if both then
    local backward = forward == defines.rail_direction.front and defines.rail_direction.back or defines.rail_direction.front
    starts[2] = { rail = rail, direction = backward, is_front = true }
  end
  local result = game.train_manager.request_train_path({
    train = train, starts = starts, goals = { { train_stop = to } }, steps_limit = PATH_STEPS,
  })
  known = result.found_path == true
  by_stop[to.unit_number] = known
  return known
end

return Reach
