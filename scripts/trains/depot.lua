--- Free trains in the depot. A train is free if it is waiting empty at a depot station and
--- has no delivery. The dispatcher only knows these trains; trains on the road are tracked
--- through their delivery.
local Log = require("scripts.lib.log")
local Fuel = require("scripts.trains.fuel")
local Schedule = require("scripts.trains.schedule")
local CargoReuse = require("scripts.trains.cargo-reuse")
local CleanupRoute = require("scripts.trains.cleanup-route")
local Alerts = require("scripts.alerts.alerts")
local Networks = require("scripts.stations.networks")
local Pending = require("scripts.trains.pending")
local DepotRoute = require("scripts.trains.depot-route")
local Held = require("scripts.trains.held")
local PublicEvents = require("scripts.api.public-events")
local Addons = require("scripts.api.addons")

local Depot = {}

local CARGO = defines.inventory.cargo_wagon

local function length_ok(cfg, length)
  return (cfg.min_train_length <= 0 or length >= cfg.min_train_length)
    and (cfg.max_train_length <= 0 or length <= cfg.max_train_length)
end

--- Cargo space of a train (only changes with a new train ID, so once when parking).
local function measure(train)
  local slots, wagons, fluid = 0, 0, 0
  for _, wagon in pairs(train.cargo_wagons) do
    local inventory = wagon.get_inventory(CARGO)
    if inventory then
      slots = slots + #inventory
      wagons = wagons + 1
    end
  end
  for _, wagon in pairs(train.fluid_wagons) do
    -- Quality counts: a legendary fluid wagon holds 2.5 times as much (prototype.fluid_capacity is only for
    -- normal quality – with it, 2 legendary fluid wagons only got 100k instead of 250k)
    fluid = fluid + wagon.prototype.get_fluid_capacity(wagon.quality)
  end
  return slots, wagons, fluid
end

Depot.measure = measure

function Depot.get(train_id)
  return storage.trains.by_id[train_id]
end

--- Take a train out of the pool (left, sent, invalid).
function Depot.remove(train_id)
  local trains = storage.trains
  trains.addon_idle[train_id] = nil -- free in the depot of an add-on
  local record = trains.by_id[train_id]
  if not record then return end
  trains.by_id[train_id] = nil
  trains.count = trains.count - 1
  -- remove it from all pools it is in (older entries knew several networks)
  for _, name in ipairs(record.networks or { record.network }) do
    local key = (record.place or 0) .. "|" .. name
    local pool = trains.idle[key]
    if pool then
      pool[train_id] = nil
      if next(pool) == nil then trains.idle[key] = nil end
    end
  end
end

--- Train is at `stop`. If that is a depot, it goes into the pool.
--- Other team: the schedule only knows names, so a train can also end up at a train stop of the same
--- name of another team. It does not become free there but moves to a depot of its own team.
function Depot.arrive(train, stop, station)
  if not (station and station.config.roles.depot and station.stop_unit == stop.unit_number) then return end
  local id = train.id
  if Held.is(id) then return end -- another mod is holding it: not into the pool
  Pending.release(id) -- arrived: no reserved trip open any more
  -- Depot of an add-on with its own trains: the train belongs to the add-on, UTL's dispatcher never
  -- takes it. No refuelling/cleanup by UTL; the add-on sends it with send_job.
  local role = Addons.role(station.config.addon_role)
  if role and role.own_trains then
    if storage.deliveries.by_train[id] then return end
    storage.trains.home[id] = { train = train, depot = stop.backer_name, stop = stop }
    storage.trains.addon_idle[id] = { train = train, station = station.unit, stop = stop, role = role.key }
    Log.debug("Train " .. id .. " is free in the depot " .. Log.stop_name(stop) .. ' of the add-on "' .. role.mod .. '".')
    PublicEvents.raise_data("on_train_idle", { train = train, train_id = id, station = station.unit, stop = stop,
      network = station.config.network, role = role.key })
    return
  end
  local front = train.front_stock
  if front and stop.force_index ~= front.force_index then
    if not Depot.relocate(train, stop, nil) then Depot.no_free_depot(train, stop) end
    return
  end
  if storage.trains.by_id[id] or storage.deliveries.by_train[id] then return end
  storage.trains.home[id] = { train = train, depot = stop.backer_name, stop = stop }
  local removed = Schedule.depot_only(train, stop.backer_name)
  if removed > 0 then
    Log.info("Train " .. id .. ": " .. removed .. " stop(s) other than the depot removed from the schedule.")
  end
  local network = station.config.network
  -- Service trip needed (low on fuel and/or leftover cargo)? After that the train comes back to the
  -- depot by itself. If it has just come from a service trip, do not go back and forth forever.
  local serviced = storage.trains.service[id]
  storage.trains.service[id] = nil
  -- After a relocation ("relocate") it may refuel/clean up, after a service trip
  -- (also "relocate-serviced") not again right away.
  local missing = nil
  -- leftover cargo that someone needs right now: keep it and deliver it (cargo-reuse.lua, GitHub #13)
  local reuse = CargoReuse.applies(train)
  if not serviced or serviced == "relocate" then
    local sent
    sent, missing = Depot.send_service(train, network, reuse ~= nil)
    if sent then return end
  end
  if Depot.has_cargo(train) and not reuse then
    if missing then
      -- no suitable free cleanup: try again later (Depot.retry_cargo)
      Log.info("Train " .. id .. " has leftover cargo " .. missing.name .. ", but no matching cleanup is free/reachable.")
      Alerts.raise("cargo", "cargo", stop, { "utl-alert.no-cleanup", Alerts.train_name(train), CleanupRoute.rich(missing) },
        "no-cleanup:" .. id)
      storage.trains.cargo_waiting[id] = { train = train, stop = stop, network = network }
    else
      Log.info("Train " .. id .. " still has leftover cargo after the cleanup, in the depot " .. stop.backer_name .. ".")
      Alerts.raise("cargo", "cargo", stop, { "utl-alert.depot-cargo", Alerts.train_name(train), stop.backer_name },
        "depot-cargo:" .. id)
    end
    return
  end
  if serviced and serviced ~= "relocate" and serviced ~= "relocate-serviced" and Fuel.is_low(train) then
    Log.info("Train " .. id .. " could not refuel fully (fuel station empty?).")
    Alerts.raise("train", "fuel", train.front_stock or stop, { "utl-alert.fuel-failed", Alerts.train_name(train) },
      "fuel:" .. id)
  end
  -- Below the minimum fuel and no fuel station reachable/free: it stays in the depot and
  -- gets no jobs (select.lua) until someone refuels it or a fuel station becomes free.
  if Fuel.is_empty(train) then Depot.warn_no_fuel(train, stop) end
  -- The train length does not match the depot: move it to a matching free depot of the same name.
  -- If there is none (or it has just been relocated), it stays here and is free.
  if serviced ~= "relocate" and serviced ~= "relocate-serviced" and not length_ok(station.config, #train.carriages)
    and Depot.relocate(train, stop, network) then
    return
  end
  local slots, wagons, fluid = measure(train)
  local trains = storage.trains
  trains.by_id[id] = {
    train = train,
    id = id,
    network = network,
    surface_index = stop.surface_index,
    force_index = stop.force_index, -- team: only jobs of the same team
    place = Networks.place_of(stop), -- surface + team, key of the train pools
    stop = stop,
    stop_unit = stop.unit_number,
    position = stop.position, -- parked: the position does not change (dispatcher without API calls)
    length = #train.carriages,
    slots = slots,
    wagons = wagons,
    fluid = fluid,
    cargo_key = reuse, -- only deliveries of this item (leftover cargo, GitHub #13)
  }
  trains.count = trains.count + 1
  -- Pool of the home network at this place (surface + team); the dispatcher reads linked networks (star)
  -- as well. Without the place in the key, other planets/teams use up the search budget.
  local key = Networks.place_of(stop) .. "|" .. network
  local pool = trains.idle[key]
  if not pool then
    pool = {}
    trains.idle[key] = pool
  end
  pool[id] = true
  PublicEvents.raise_data("on_train_idle", { train = train, train_id = id, station = station.unit,
    stop = stop, network = network })
  Log.debug("Train " .. id .. " is free in the depot " .. Log.stop_name(stop) .. ', network "' .. network .. '".')
end

--- Is the train really still waiting at its depot? (Lazy check in the dispatcher.)
function Depot.is_ready(record)
  local train = record.train
  if not (train.valid and record.stop.valid) then return false end
  local station = train.station
  return train.state == defines.train_state.wait_station
    and station ~= nil and station.unit_number == record.stop_unit
    -- loaded by hand while it was waiting: empty it first, then do jobs again – unless the leftover cargo is
    -- still exactly the item for which it became free (GitHub #13)
    and (record.cargo_key and CargoReuse.still(train, record.cargo_key) or not Depot.has_cargo(train))
end

--- (Re-)register a train at a depot stop, e.g. after its leftover cargo was removed by hand.
function Depot.scan_stop(stop)
  local unit = storage.stations.by_stop[stop.unit_number]
  local station = unit and storage.stations.by_unit[unit]
  if station then Depot.scan(station) end
end

--- Register an already parked train at a station (that has just become a depot).
function Depot.scan(station)
  local stop = station.stop
  if not (station.config.roles.depot and stop and stop.valid) then return end
  local train = stop.get_stopped_train()
  if train and train.state == defines.train_state.wait_station then Depot.arrive(train, stop, station) end
end

function Depot.has_cargo(train)
  return train.get_item_count() > 0 or train.get_fluid_count() > 0
end

--- Service trip: refuel if low; leftover cargo via the cleanup route. Returns true if the
--- train was sent, otherwise false and possibly the item without a suitable cleanup. The train
--- then continues with its schedule (to the depot).
function Depot.send_service(train, network, keep_cargo)
  if Held.is(train.id) then return false, nil end
  local fuel_stop = Fuel.stop_if_low(train, network)
  local route, missing = nil, nil
  if Depot.has_cargo(train) and not keep_cargo then route, missing = CleanupRoute.plan(train, network) end
  if not (fuel_stop or route) then return false, missing end -- nothing to do (kept leftover cargo, full of fuel)
  -- leftover cargo without a suitable cleanup: do not send it just for refuelling (it would go back and forth)
  if missing then return false, missing end
  if not Schedule.send_service(train, fuel_stop, route) then return false, nil end
  -- reserve the trips: until arrival the train limit of the stop does not count them
  local stops = { fuel_stop }
  for _, leg in ipairs(route or {}) do stops[#stops + 1] = leg.stop end
  Pending.reserve(train.id, stops)
  storage.trains.service[train.id] = (fuel_stop and route and "both") or (fuel_stop and "fuel") or "cleanup"
  return true, nil
end

--- Warning "Out of fuel": train below the minimum fuel, no reachable free
--- fuel station – it stays in the depot.
function Depot.warn_no_fuel(train, stop)
  Alerts.raise("train", "fuel", train.front_stock or stop, { "utl-alert.no-fuel", Alerts.train_name(train),
    stop and stop.valid and stop.backer_name or "?" }, "no-fuel:" .. train.id)
end

--- Move to a free real depot of the same name (depot-route.lua).
Depot.relocate = DepotRoute.relocate

--- Send free trains that are low on fuel to refuel (e.g. after building
--- a fuel station or changing the limit).
--- `limit` (optional): at most this many fuel station searches (one path search each) – for the
--- regular pass, so that many low trains at once do not cause stutter.
--- Round-robin from the stored pointer: otherwise later low trains would never get a turn if there is
--- no fuel station free for the first ones.
function Depot.refuel_idle(limit)
  local trains = storage.trains
  local by_id = trains.by_id
  local tries = 0
  local id = trains.refuel_cursor
  if id ~= nil and by_id[id] == nil then id = nil end
  for _ = 1, table_size(by_id) do
    id = next(by_id, id)
    if id == nil then break end
    local record = by_id[id]
    local train = record.train
    if train.valid and Fuel.is_low(train) then
      if limit and tries >= limit then break end
      tries = tries + 1
      if Depot.send_service(train, record.network) then
        Depot.remove(id)
      elseif Fuel.is_empty(train) then
        Depot.warn_no_fuel(train, record.stop)
      end
    end
  end
  trains.refuel_cursor = id
end

--- Free trains that someone has loaded something into by hand: send them to the cleanup. Otherwise UTL only
--- notices the cargo the next time the train does something (there is no event for it).
--- Asking for the cargo costs API calls, so only `scan` trains per pass, round-robin
--- (with many trains it takes a while until it is noticed – in return the interval stays cheap).
function Depot.cleanup_idle(limit, scan)
  local by_id = storage.trains.by_id
  -- pick at most `scan` trains round-robin (asking for the cargo costs API calls)
  local ids = {}
  -- pointer in storage: a local variable would desync in multiplayer after someone joins
  local cursor = storage.trains.cleanup_cursor
  if cursor ~= nil and by_id[cursor] == nil then cursor = nil end
  for _ = 1, scan or 20 do
    local id = next(by_id, cursor)
    if id == nil then id = next(by_id) end -- start from the front again at the end
    if id == nil then break end
    ids[#ids + 1] = id
    cursor = id
  end
  storage.trains.cleanup_cursor = cursor

  local tries = 0
  for _, id in ipairs(ids) do
    local record = by_id[id]
    local train = record and record.train
    -- only clean up kept leftover cargo (GitHub #13) if nobody needs the item any more
    if train and train.valid and Depot.has_cargo(train)
      and not (record.cargo_key and CargoReuse.still(train, record.cargo_key) and CargoReuse.wanted(record.cargo_key)) then
      if limit and tries >= limit then return end
      tries = tries + 1
      local sent, missing = Depot.send_service(train, record.network)
      if sent then
        Depot.remove(id)
      elseif record.stop and record.stop.valid then
        -- No suitable/free cleanup: take it out of the pool, warn and try again later
        -- (Depot.retry_cargo) – otherwise UTL would calculate this again every 10 seconds.
        Depot.remove(id)
        if missing then
          Alerts.raise("cargo", "cargo", record.stop,
            { "utl-alert.no-cleanup", Alerts.train_name(train), CleanupRoute.rich(missing) }, "no-cleanup:" .. id)
        end
        storage.trains.cargo_waiting[id] = { train = train, stop = record.stop, network = record.network }
      end
    end
  end
end

--- Send trains with leftover cargo for which no cleanup was free again (at most
--- `limit` attempts). Trains that are no longer waiting in the depot drop out.
function Depot.retry_cargo(limit)
  local waiting = storage.trains.cargo_waiting
  local tries = 0
  for id, entry in pairs(waiting) do
    local train = entry.train
    if not (train.valid and entry.stop.valid and train.station == entry.stop
      and train.state == defines.train_state.wait_station) then
      waiting[id] = nil
    elseif not Depot.has_cargo(train) then
      waiting[id] = nil
      Depot.scan_stop(entry.stop)
    elseif CargoReuse.applies(train) then
      waiting[id] = nil -- the item is needed by now: register it again, then it delivers the item (GitHub #13)
      Depot.scan_stop(entry.stop)
    else
      if tries >= limit then return end
      tries = tries + 1
      if Depot.send_service(train, entry.network) then waiting[id] = nil end
    end
  end
end

--- Check all depots again: waiting trains with leftover cargo/without fuel get a
--- service trip (e.g. after a cleanup or fuel station was built).
function Depot.rescan_all()
  for _, station in pairs(storage.stations.by_unit) do
    if station.config.roles.depot then Depot.scan(station) end
  end
end

--- Take all trains of a depot stop out of the pool (station gone or changed).
function Depot.forget(stop_unit)
  for id, record in pairs(storage.trains.by_id) do
    if record.stop_unit == stop_unit or not record.stop.valid then Depot.remove(id) end
  end
end

--- Settings changed (role, network): register the trains of this station again.
function Depot.refresh_station(station)
  Depot.invalidate_names()
  if station.stop_unit then Depot.forget(station.stop_unit) end
  if station.config.roles.depot then
    Depot.scan(station)
  elseif station.stop and station.stop.valid then
    -- Depot role removed: a train waiting there moves to a real depot of the same name.
    local train = station.stop.get_stopped_train()
    if train and train.state == defines.train_state.wait_station then Depot.stray(train, station.stop) end
  end
end

-- Names of all depots (Lua cache only, derived from storage; dropped on changes).
local depot_names = nil

function Depot.invalidate_names()
  depot_names = nil
end

local function names()
  if not depot_names then
    depot_names = {}
    for _, station in pairs(storage.stations.by_unit) do
      local stop = station.stop
      if station.config.roles.depot and stop and stop.valid then depot_names[stop.backer_name] = true end
    end
  end
  return depot_names
end

function Depot.no_free_depot(train, stop)
  Log.info("Train " .. train.id .. ' is at "' .. stop.backer_name .. '" without the depot role, no free depot found.')
  Alerts.raise("train", "no_path", stop, { "utl-alert.no-depot", Alerts.train_name(train), stop.backer_name },
    "no-depot:" .. train.id)
end

--- Train without a job is waiting at a train stop without a depot role. If it has the name of a depot
--- (the depot stop in the schedule chose it), move it to a free real depot of the same name.
function Depot.stray(train, stop)
  if Held.is(train.id) then return end
  if not names()[stop.backer_name] then return end
  local id = train.id
  local service = storage.trains.service[id]
  if service == "relocate" or service == "relocate-serviced" then
    storage.trains.service[id] = nil -- already tried once: do not go back and forth
    Depot.no_free_depot(train, stop)
    return
  end
  -- If it comes from a service trip, do not send it to refuel/clean up again right away in the depot.
  if not Depot.relocate(train, stop, nil, service ~= nil) then Depot.no_free_depot(train, stop) end
end

return Depot
