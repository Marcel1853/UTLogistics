--- Deliveries and reservations.
--- Sequence: to_provider → loading → to_requester → unloading → finished.
--- Progress comes only from on_train_changed_state (no polling).
---
--- Reservations prevent double booking: at the provider the amount is reserved until departure
--- (outgoing), at the requester it is on the way until unloading (incoming).
local Registry = require("scripts.stations.registry")
local Reader = require("scripts.stations.reader")
local Heartbeat = require("scripts.core.heartbeat")
local Depot = require("scripts.trains.depot")
local Schedule = require("scripts.trains.schedule")
local Fuel = require("scripts.trains.fuel")
local Log = require("scripts.lib.log")
local Alerts = require("scripts.alerts.alerts")
local Util = require("scripts.lib.util")
local Filters = require("scripts.trains.wagon-filters")
local Unlocks = require("scripts.core.unlocks")
local TeamConfig = require("scripts.core.team-config")
local Pending = require("scripts.trains.pending")
local Output = require("scripts.stations.output")
local Statistics = require("scripts.deliveries.statistics")
local Home = require("scripts.compat.se-home")
local Reservations = require("scripts.deliveries.reservations")
local Trail = require("scripts.deliveries.trail")
local PublicEvents = require("scripts.api.public-events")

local Deliveries = {}

local HISTORY_SIZE = 100

local add = Reservations.add
Deliveries.outgoing = Reservations.outgoing
Deliveries.incoming = Reservations.incoming
Deliveries.trains_at = Reservations.trains_at
local release_provider = Reservations.release_provider

function Deliveries.of_train(train_id)
  local id = storage.deliveries.by_train[train_id]
  return id and storage.deliveries.active[id]
end

--- Create a new delivery and send the train. `record` = free train (from the depot or
--- right after its last delivery). `manifest` = { [key] = amount } – several items are
--- possible, with fluids exactly one.
--- `fuel_stop` (optional): refuel first on the way to the provider (invisible for the sequence,
--- the delivery stays in the state to_provider until the provider). The dispatcher picks it.
--- `via` (Space Exploration): { here, there } = elevator stops if the requester is behind a
--- space elevator (provider side = side of the train).
--- `second` (second provider): { station, manifest } – the train loads the rest there; `manifest` is
--- then the total amount of both stops.
function Deliveries.create(record, provider, requester, manifest, fuel_stop, via, second)
  local train = record.train
  -- the fuel station is also the provider: no separate fuel stop, the train refuels while loading
  if fuel_stop and fuel_stop == provider.stop then fuel_stop = nil end
  -- time limits of the team that owns the train (otherwise the map value)
  local force = train.front_stock and train.front_stock.force
  local timeouts = { load = TeamConfig.get(force, "load_timeout"), unload = TeamConfig.get(force, "unload_timeout"),
    mode = TeamConfig.get(force, "timeout_mode") }
  local pickup2 = nil
  if second then
    pickup2 = { stop = second.station.stop, first = Reservations.first_share({ manifest = manifest, second = second }) }
  end
  if not Schedule.send(train, provider.stop, requester.stop, manifest, fuel_stop, timeouts, via, pickup2) then
    Log.debug("Train " .. train.id .. ": the schedule could not be set, no delivery " .. Log.stop_name(provider.stop)
      .. " → " .. Log.stop_name(requester.stop) .. ".")
    return nil
  end
  -- reserve the fuel stop: until arrival the train limit of the fuel station does not count it otherwise
  if fuel_stop then Pending.reserve(train.id, { fuel_stop }) end
  Depot.remove(record.id)

  local deliveries = storage.deliveries
  local id = deliveries.next_id
  deliveries.next_id = id + 1
  local delivery = {
    id = id,
    train = train,
    train_id = train.id,
    network = record.network,
    provider = provider.unit,
    requester = requester.unit,
    manifest = manifest,
    state = "to_provider",
    started = game.tick,
    progress = game.tick, -- stuck detection (deliveries/stuck.lua)
    -- names for manager and history (train stops may be renamed/removed later)
    depot = record.depot_name or (record.stop and record.stop.valid and record.stop.backer_name) or "",
    from = provider.stop.backer_name .. (second and (" + " .. second.station.stop.backer_name) or ""),
    to = requester.stop.backer_name,
    via = via,
    second = second and { unit = second.station.unit, manifest = second.manifest,
      name = second.station.stop.backer_name } or nil,
    leg = 1,
  }
  deliveries.active[id] = delivery
  deliveries.by_train[train.id] = id
  local of_requester = deliveries.by_requester[requester.unit]
  if not of_requester then
    of_requester = {}
    deliveries.by_requester[requester.unit] = of_requester
  end
  of_requester[id] = true
  deliveries.count = deliveries.count + 1
  Reservations.book(delivery)
  -- Wagon filters: only the items of the job may go into the wagons (the provider can switch this off).
  if provider.config.filter_load and Unlocks.loading(Unlocks.force_of(provider)) then
    Filters.apply(delivery, provider.config.locked_slots)
  end
  Heartbeat.update_registration()
  Log.debug("Delivery " .. id .. " with train " .. train.id .. ": " .. serpent.line(manifest))
  PublicEvents.raise("on_delivery_created", delivery)
  return delivery
end

--- Entry in the history (newest first, at most HISTORY_SIZE).
local function record_history(delivery, canceled)
  local history = storage.history
  local front = delivery.train and delivery.train.valid and delivery.train.front_stock
  table.insert(history, 1, {
    surface = front and front.surface_index or nil, -- for the planet selection in the manager
    force = front and front.force_index or nil, -- each team only sees its own history
    depot = delivery.depot,
    from = delivery.from,
    to = delivery.to,
    manifest = delivery.manifest,
    started = delivery.started,
    finished = game.tick,
    train_id = delivery.train_id,
    canceled = canceled,
  })
  history[HISTORY_SIZE + 1] = nil
end

local function remove(delivery, canceled)
  record_history(delivery, canceled)
  -- Statistics: what arrived at the requester? (What is still in the train does not count)
  local delivered = nil
  if not canceled and delivery.state == "unloading" then
    delivered = {}
    local train = delivery.train
    for key, amount in pairs(delivery.manifest) do
      local left = train.valid and Deliveries.loaded(train, key) or 0
      delivered[key] = math.max(0, amount - left)
    end
  end
  Statistics.record(delivery, canceled, delivered)
  Filters.clear(delivery)
  Pending.release(delivery.train_id) -- a reserved fuel stop of this trip is dropped
  -- Aborted while loading: take the train out of the output as well.
  local at = storage.deliveries.at_station
  for _, unit in ipairs({ delivery.provider, delivery.requester, delivery.second and delivery.second.unit }) do
    if unit and at[unit] and at[unit].id == delivery.train_id then
      at[unit] = nil
      Output.mark(unit)
    end
  end
  local deliveries = storage.deliveries
  release_provider(delivery)
  Reservations.release_second(delivery)
  Reservations.release_requester(delivery)
  deliveries.active[delivery.id] = nil
  if deliveries.by_train[delivery.train_id] == delivery.id then deliveries.by_train[delivery.train_id] = nil end
  local of_requester = deliveries.by_requester[delivery.requester]
  if of_requester then
    of_requester[delivery.id] = nil
    if next(of_requester) == nil then deliveries.by_requester[delivery.requester] = nil end
  end
  deliveries.count = deliveries.count - 1
  Heartbeat.update_registration()
end

--- Read the station again immediately so that the next dispatch run sees real stock. `train` = the departing train.
local function reread(unit, train)
  local station = Registry.get(unit)
  if station then Reader.read(station, train) end
end

local function stop_unit_of(unit)
  local station = Registry.get(unit)
  return station and station.stop_unit
end

--- Note a train at a station (for the job output) or clear it again.
--- `mode` = "load" | "unload": is it loading or unloading there (signals utl-loading/utl-unloading).
local function train_at(unit, train, mode)
  local at = storage.deliveries.at_station
  if train and train.valid then
    local wagons = #train.cargo_wagons + #train.fluid_wagons
    at[unit] = {
      id = train.id,
      length = #train.carriages,
      locos = #train.locomotives.front_movers + #train.locomotives.back_movers,
      wagons = wagons,
      mode = mode,
    }
  else
    at[unit] = nil
  end
  Output.mark(unit)
end

--- Train is waiting at a train stop.
function Deliveries.on_arrive(delivery, stop)
  local unit = stop.unit_number
  local pickup = Reservations.pickup_unit(delivery)
  if delivery.state == "to_provider" and unit == stop_unit_of(pickup) then
    delivery.state = "loading"
    Log.debug("Delivery " .. delivery.id .. ": train " .. delivery.train_id .. " loads at " .. Log.stop_name(stop) .. ".")
    Filters.repair(delivery) -- slots that were still occupied when it was sent
    train_at(pickup, delivery.train, "load")
    Trail.add(delivery, "arrived, loading")
    PublicEvents.raise("on_delivery_state_changed", delivery)
  elseif delivery.state == "to_requester" and unit == stop_unit_of(delivery.requester) then
    delivery.state = "unloading"
    Log.debug("Delivery " .. delivery.id .. ": train " .. delivery.train_id .. " unloads at " .. Log.stop_name(stop) .. ".")
    train_at(delivery.requester, delivery.train, "unload")
    Trail.add(delivery, "arrived, unloading")
    PublicEvents.raise("on_delivery_state_changed", delivery)
  end
end

--- Train leaves a train stop. Returns true if that finishes the delivery and the
--- train is empty and has enough fuel (then it can get the next job right away).
function Deliveries.on_depart(delivery)
  if delivery.state == "loading" and delivery.second and delivery.leg ~= 2 then
    -- first of two providers finished: on to the second
    delivery.state = "to_provider"
    delivery.leg = 2
    Trail.add(delivery, "left the first provider")
    train_at(delivery.provider, nil)
    release_provider(delivery)
    reread(delivery.provider, delivery.train)
    Output.mark(delivery.second.unit)
    -- Did the first one load less (time limit)? Then wait at the second only until "already loaded + its share"
    -- – otherwise the train waits there for cargo that is not reserved for it.
    local train = delivery.train
    if train.valid then
      local changed = false
      for key, amount in pairs(delivery.manifest) do
        local target = math.min(amount, Deliveries.loaded(train, key) + (delivery.second.manifest[key] or 0))
        if target < amount then
          add(storage.deliveries.incoming, delivery.requester, key, target - amount)
          delivery.manifest[key] = target > 0 and target or nil
          changed = true
        end
      end
      if changed then
        local force = train.front_stock and train.front_stock.force
        local stop = Registry.get(delivery.second.unit)
        if stop and stop.stop and stop.stop.valid then
          Schedule.update_loading(train, stop.stop, delivery.manifest, { load = TeamConfig.get(force, "load_timeout"),
            unload = TeamConfig.get(force, "unload_timeout"), mode = TeamConfig.get(force, "timeout_mode") })
        end
      end
    end
    PublicEvents.raise("on_delivery_state_changed", delivery) -- on to the second provider
  elseif delivery.state == "loading" then
    delivery.state = "to_requester"
    train_at(Reservations.pickup_unit(delivery), nil)
    Output.mark(delivery.requester) -- "Trains on the way here" at the requester
    release_provider(delivery)
    Reservations.release_second(delivery)
    reread(Reservations.pickup_unit(delivery), delivery.train)
    -- Loaded less than ordered (time limit, wait condition ended by hand/interrupt)?
    -- Then set the manifest and "on the way" at the requester to what was really loaded – otherwise
    -- the requester reorders too little until unloading.
    local train = delivery.train
    if train.valid then
      local total, short = 0, nil
      for key, amount in pairs(delivery.manifest) do
        local loaded = Deliveries.loaded(train, key)
        -- fluids: tiny remainders (999.999 instead of 1000) are not a shortage
        if loaded < amount and amount - loaded <= 1 and Util.split_key(key) == "fluid" then loaded = amount end
        if loaded ~= amount then
          -- Set "on the way" at the requester to what was really loaded (also when overloaded),
          -- otherwise it reorders too little or too much until unloading.
          if loaded < amount then short = short or { loaded = loaded, amount = amount } end
          add(storage.deliveries.incoming, delivery.requester, key, loaded - amount)
          delivery.manifest[key] = loaded > 0 and loaded or nil
        end
        total = total + math.min(loaded, amount)
      end
      if total == 0 then
        -- Nothing loaded (provider empty, time limit over): the trip to the requester is pointless.
        Deliveries.cancel(delivery, "provider-empty")
        return false
      end
      if short then
        local provider = Registry.get(delivery.provider)
        local stop = provider and provider.stop
        Alerts.raise("cargo", "missing", stop and stop.valid and stop or train.front_stock,
          { "utl-alert.provider-missing", Alerts.train_name(train), delivery.from or "?", short.loaded, short.amount },
          "missing:" .. delivery.id)
      end
    end
    Trail.add(delivery, "left the provider with", delivery.manifest)
    PublicEvents.raise("on_delivery_state_changed", delivery)
  elseif delivery.state == "unloading" then
    train_at(delivery.requester, nil)
    remove(delivery)
    reread(delivery.requester, delivery.train)
    Log.debug("Delivery " .. delivery.id .. " finished")
    PublicEvents.raise("on_delivery_completed", delivery)
    -- Could not get rid of everything (e.g. interrupt, wait condition changed): to the cleanup station.
    local train = delivery.train
    -- Low on fuel after unloading: refuel right away instead of going to the depot first.
    if train.valid and not Depot.has_cargo(train) and Fuel.is_low(train) then
      Depot.send_service(train, delivery.network or "default")
    end
    if train.valid and Depot.has_cargo(train) then
      -- Return lock: for now no cleanup delivers these items back to the requester
      local block = storage.dispatch.return_block[delivery.requester] or {}
      for _, stack in pairs(train.get_contents()) do
        block[Util.signal_key({ type = "item", name = stack.name, quality = stack.quality })] = game.tick
      end
      for name in pairs(train.get_fluid_contents()) do block[Util.signal_key({ type = "fluid", name = name })] = game.tick end
      storage.dispatch.return_block[delivery.requester] = block
      local requester = Registry.get(delivery.requester)
      local stop = requester and requester.stop
      Alerts.raise("cargo", "cargo", stop and stop.valid and stop or train.front_stock,
        { "utl-alert.requester-cargo", Alerts.train_name(train), delivery.to or "?" }, "leftover:" .. delivery.id)
      Depot.send_service(train, delivery.network or "default")
    end
    return train.valid and not storage.trains.service[train.id]
  end
  return false
end

--- Top up: put an amount onto the manifest of a running delivery and update the
--- reservations (reserved at the provider, on the way at the requester). The schedule
--- is **not** touched here – the caller does that (`dispatcher/top-up.lua`), so that nothing
--- is booked if it fails.
function Deliveries.book_top_up(delivery, key, amount)
  if amount <= 0 then return end
  delivery.manifest[key] = (delivery.manifest[key] or 0) + amount
  add(storage.deliveries.outgoing, delivery.provider, key, amount)
  add(storage.deliveries.incoming, delivery.requester, key, amount)
  delivery.topped_up = (delivery.topped_up or 0) + 1
end

--- Undo a top up (the schedule could not be changed).
function Deliveries.undo_top_up(delivery, key, amount)
  if amount <= 0 then return end
  local left = (delivery.manifest[key] or 0) - amount
  delivery.manifest[key] = left > 0 and left or nil
  add(storage.deliveries.outgoing, delivery.provider, key, -amount)
  add(storage.deliveries.incoming, delivery.requester, key, -amount)
  delivery.topped_up = (delivery.topped_up or 1) - 1
end

--- Deliveries to this requester (index for topping up).
function Deliveries.to_requester(unit)
  return storage.deliveries.by_requester[unit]
end

--- Amount of an item (key) in the train.
function Deliveries.loaded(train, key)
  local kind, name, quality = Util.split_key(key)
  if kind == "fluid" then return math.floor(train.get_fluid_count(name)) end
  local count = 0
  for _, stack in pairs(train.get_contents()) do
    if stack.name == name and (stack.quality or "normal") == quality then count = count + stack.count end
  end
  return count
end

--- Abort a delivery (station gone, train in manual mode/taken apart). Removes the UTL stops, the train
--- continues with its own schedule (usually to the depot).
--- `reason` = "station-lost" | "manual" | "rebuilt" (locale utl-alert.reason-…).
function Deliveries.cancel(delivery, reason)
  local train = delivery.train
  if train.valid then Schedule.clear(train) end
  local text = { "utl-alert.reason-" .. reason }
  remove(delivery, text)
  Log.info("Delivery " .. delivery.id .. " canceled: " .. reason)
  PublicEvents.raise("on_delivery_canceled", delivery, { reason = reason })
  if train.valid and reason ~= "manual" then
    Alerts.raise("train", "canceled", train.front_stock,
      { "utl-alert.canceled", Alerts.train_name(train), delivery.from or "?", delivery.to or "?", text },
      "canceled:" .. delivery.id)
  end
  -- With cargo (or low on fuel) straight to the cleanup/fuel station instead of the depot.
  if train.valid and not train.manual_mode then Depot.send_service(train, delivery.network or "default") end
  -- via the elevator and already on the other side: back through the elevator (its depot is there)
  if delivery.via then Home.ensure(train) end
end

--- Station removed or without a train stop: abort all deliveries from/to it.
function Deliveries.cancel_for_station(unit)
  for _, delivery in pairs(storage.deliveries.active) do
    -- the provider does not matter after departure, the cargo is already in the train.
    local second = delivery.second
    if delivery.requester == unit or (delivery.provider == unit and not delivery.provider_released)
      or (second and second.unit == unit and not second.released) then
      Deliveries.cancel(delivery, "station-lost")
    end
  end
end

return Deliveries
