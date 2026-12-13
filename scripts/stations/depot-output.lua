--- Job output at the depot: there are no deliveries there, instead
---   * the train standing here: train number, length, locomotives, wagons, "low on fuel" and "out of
---     fuel" (below the minimum fuel, does not leave any more; 1/0 each) –
---     e.g. so that a coal inserter in the depot only runs when needed,
---   * "Free trains in the depot": free trains of all depots with this name (surface + team),
---   * "Trains on the way here": trains on their way to this train stop.
--- Rewritten on arrival/departure (trains/init.lua) and otherwise round-robin at most every EVERY
--- ticks (DepotOutput.scan, fixed budget per heartbeat).
local Fuel = require("scripts.trains.fuel")
local Pending = require("scripts.trains.pending")

local DepotOutput = {}

local SCAN = 50    -- stations to look through per heartbeat
local EVERY = 120  -- rewrite a depot at most this often

local function group_key(stop, name)
  return stop.surface_index .. "|" .. stop.force_index .. "|" .. name
end

--- Once per heartbeat for all depots: free trains per depot name and reserved trips per
--- train stop (UTL sends trains home via a rail waypoint – the game does not count those).
function DepotOutput.cache()
  local free = {}
  local trains = storage.trains
  for id in pairs(trains.by_id) do
    local home = trains.home[id]
    local stop = home and home.stop
    if stop and stop.valid then
      local key = group_key(stop, home.depot)
      free[key] = (free[key] or 0) + 1
    end
  end
  return { free = free, pending = Pending.counts() }
end

--- Set the signals of a depot via `put_signal(name, amount)`.
function DepotOutput.write(station, put_signal, cache)
  local stop = station.stop
  if not (stop and stop.valid) then return end
  cache = cache or DepotOutput.cache()
  local train = stop.get_stopped_train()
  if train then
    put_signal("utl-train-id", train.id)
    put_signal("utl-train-length", #train.carriages)
    put_signal("utl-train-locos", #train.locomotives.front_movers + #train.locomotives.back_movers)
    put_signal("utl-train-wagons", #train.cargo_wagons + #train.fluid_wagons)
    put_signal("utl-trains-low-fuel", Fuel.is_low(train) and 1 or 0)
    put_signal("utl-trains-no-fuel", Fuel.is_empty(train) and 1 or 0)
  end
  put_signal("utl-trains-free", cache.free[group_key(stop, stop.backer_name)] or 0)
  -- trains_count includes the train standing here
  local coming = stop.trains_count - (train and 1 or 0) + (cache.pending[stop.unit_number] or 0)
  put_signal("utl-trains-incoming", math.max(0, coming))
end

--- Mark depots for rewriting round-robin (`mark(unit)`), at most SCAN stations per call.
function DepotOutput.scan(mark)
  local stations = storage.stations
  local by_unit = stations.by_unit
  local deliveries = storage.deliveries
  local unit = deliveries.depot_cursor
  if unit and not by_unit[unit] then unit = nil end
  local now = game.tick
  local station
  for _ = 1, SCAN do
    unit, station = next(by_unit, unit)
    if not unit then break end
    if station.config.roles.depot and now >= (station.output_due or 0) then
      station.output_due = now + EVERY
      mark(unit)
    end
  end
  deliveries.depot_cursor = unit
end

return DepotOutput
