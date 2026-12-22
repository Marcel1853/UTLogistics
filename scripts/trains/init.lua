--- Train events: depot pool and delivery progress, purely event-driven.
local Events = require("scripts.core.events")
local Registry = require("scripts.stations.registry")
local Depot = require("scripts.trains.depot")
local DepotRoute = require("scripts.trains.depot-route")
local Deliveries = require("scripts.deliveries.deliveries")
local Balance = require("scripts.deliveries.wagon-balance")
local Dispatch = require("scripts.dispatcher.dispatch")
local Trim = require("scripts.dispatcher.trim")
local Replan = require("scripts.trains.wagon-replan")
local Pending = require("scripts.trains.pending")
local ServiceStops = require("scripts.trains.service-stops")
local Filters = require("scripts.trains.wagon-filters")
local Output = require("scripts.stations.output")
local Rekey = require("scripts.trains.rekey")
local Home = require("scripts.compat.se-home")
local Schedule = require("scripts.trains.schedule")
local Stuck = require("scripts.deliveries.stuck")
local Alerts = require("scripts.alerts.alerts")
local Heartbeat = require("scripts.core.heartbeat")
local Perf = require("scripts.core.perf")
local State = require("scripts.core.state")
local TrainChange = require("scripts.trains.train-change")
local TrainEvents = require("scripts.trains.train-events")
local PublicEvents = require("scripts.api.public-events")
local Jobs = require("scripts.trains.jobs")
local RefuelTarget = require("scripts.trains.refuel-target")
local RefuelLock = require("scripts.trains.refuel-lock")

local S = defines.train_state

local MANUAL = {
  [S.manual_control] = true,
  [S.manual_control_stop] = true,
}

local function on_state(event)
  local train = event.train
  local id = train.id
  local delivery = Deliveries.of_train(id)
  local state = train.state
  if delivery then Stuck.progress(delivery) end -- stuck detection: state change = progress

  if MANUAL[state] then
    -- SE briefly switches trains to manual mode while they go through the elevator: not an abort. Likewise
    -- if another mod holds or rebuilds the train (interface hold_train/begin_train_change).
    if Rekey.protected(id) then return end
    Depot.remove(id)
    storage.trains.service[id] = nil
    Pending.release(id)
    if delivery then Deliveries.cancel(delivery, "manual") end
    return
  end

  -- Delivery train finds no path (rail removed, wrong signal …): warn. Not right at departure:
  -- then book the departure first (otherwise the delivery would hang, e.g. if the depot is behind
  -- a space elevator and the elevator stop is only added at departure).
  if state == S.no_path and delivery and event.old_state ~= S.wait_station then
    local target = delivery.state == "to_provider" and delivery.from or delivery.to
    Alerts.raise("train", "no_path", train.front_stock, { "utl-alert.no-path", Alerts.train_name(train), target or "?" },
      "no-path:" .. id)
    return
  end

  if state == S.wait_station then
    local stop = train.station -- nil at the rail waypoint
    if not stop then return end
    if delivery then
      Pending.release(id, stop.unit_number) -- e.g. fuel stop on the way: now the vanilla train limit counts it
      local before = delivery.state
      Deliveries.on_arrive(delivery, stop)
      if before == "to_provider" and delivery.state == "loading" then
        Trim.on_arrival(delivery)
        Replan.check(delivery)
        Balance.on_arrival(delivery)
      end
    else
      local unit = storage.stations.by_stop[stop.unit_number]
      local station = unit and Registry.get(unit)
      if station and station.config.roles.depot then
        Filters.reset(id) -- safety net: in the depot the wagons are free again
        Depot.arrive(train, stop, station)
        Output.mark(unit) -- depot output: train is standing here
      else
        if station and (station.config.roles.fuel or station.config.roles.cleanup) then
          storage.trains.visiting[id] = stop -- for "straight to the next job" at departure
          Pending.release(id, stop.unit_number) -- arrived: now the vanilla train limit counts it
        end
        Depot.stray(train, stop) -- train stop of the same name without a depot role?
      end
    end
  elseif event.old_state == S.wait_station then
    if delivery then
      Balance.on_depart(delivery)
      -- delivery finished, train empty and fuelled: straight to the next job instead of the depot
      if Deliveries.on_depart(delivery) then
        local requester = Registry.get(delivery.requester)
        -- no follow-up job: steer it to a depot with room ("max. trains" at the depot)
        if not Dispatch.chain(train, delivery.network or "default", requester and requester.stop, delivery.depot) then
          DepotRoute.send_home(train)
        end
      end
      -- after a delivery via the space elevator: back to the side of the depot
      if not Deliveries.of_train(id) then Home.ensure(train) end
    else
      -- departure from the depot: rewrite its output
      local home = storage.trains.home[id]
      local depot_unit = home and home.stop.valid and storage.stations.by_stop[home.stop.unit_number]
      if depot_unit then Output.mark(depot_unit) end
      Depot.remove(id)
      -- departure from a fuel station/cleanup after a service trip: also straight on
      local stop = storage.trains.visiting[id]
      storage.trains.visiting[id] = nil
      if stop and storage.trains.service[id] then
        local home = storage.trains.home[id]
        local depot_unit = home and home.stop.valid and storage.stations.by_stop[home.stop.unit_number]
        local depot = depot_unit and Registry.get(depot_unit)
        local network = depot and depot.config.network or "default"
        if Dispatch.chain(train, network, stop, home and home.depot) then
          storage.trains.service[id] = nil
        else
          DepotRoute.send_home(train) -- only if the next stop is the depot
          Home.ensure(train)
        end
      end
    end
  end
end

local function on_state_and_events(event)
  local train = event.train
  local id = train.id
  local delivery = storage.deliveries.by_train[id]
  RefuelLock.clear(id) -- refuelling over: before on_state, the follow-up job already sets new wagon filters there
  on_state(event)
  -- Events to other mods: a receiver may rebuild the train (couple/uncouple) – afterwards
  -- `train` is invalid, so check before every further access.
  if train.valid then RefuelTarget.state_changed(train) end -- "Refuel until (%)"
  if train.valid then TrainEvents.state_changed(event, delivery) end -- arrival/departure for other mods
  if train.valid and storage.jobs.by_train[id] then Jobs.state_changed(train) end -- job of an add-on
end

Events.on(defines.events.on_train_changed_state, function(event)
  State.ensure() -- trains of a scenario script can be created before UTL's on_init
  Perf.measure("zug-event", on_state_and_events, event)
end)

--- Does UTL know this train ID (delivery, depot, home, service trip, held, transfer)?
local function known(id)
  local trains = storage.trains
  return storage.deliveries.by_train[id] or trains.by_id[id] or trains.home[id] or trains.service[id]
    or trains.held[id] or trains.filtered[id] or trains.pending[id] or trains.visiting[id] or trains.cargo_waiting[id]
    or Rekey.in_transfer(id)
end

-- Train rebuilt (wagons coupled/uncoupled): old train IDs are invalid.
Events.on(defines.events.on_train_created, function(event)
  State.ensure()
  local old_ids, canceled, changing = {}, {}, false
  local function retire(old)
    if not old then return end
    if not known(old) then return end
    old_ids[#old_ids + 1] = old
    -- is going through a space elevator (SE) or an add-on is rebuilding or holding it: the
    -- entries move at the end (rekey.lua, train-change.lua)
    if Rekey.protected(old) then
      changing = true
      return
    end
    local done, delivery_id = TrainChange.retire(old)
    if done then canceled[#canceled + 1] = delivery_id end
  end
  retire(event.old_train_id_1)
  retire(event.old_train_id_2)
  -- The old train is already invalid (cancel could not delete its stops): otherwise the new train inherits
  -- the temporary UTL stops and would continue the tour without a delivery.
  local train = event.train
  if canceled[1] and train.valid then Schedule.clear(train) end
  if old_ids[1] and train.valid then
    PublicEvents.raise_data("on_train_rebuilt", { train = train, train_id = train.id, old_train_ids = old_ids,
      canceled = canceled, changing = changing })
  end
end)

-- Train stop renamed: determine the depot names again.
Events.on(defines.events.on_entity_renamed, function(event)
  if event.entity.valid and event.entity.type == "train-stop" then Depot.invalidate_names() end
end)

Registry.on_lost(function(station)
  Depot.invalidate_names()
  Deliveries.cancel_for_station(station.unit)
  ServiceStops.forget_station(station.unit)
  if station.stop_unit then Depot.forget(station.stop_unit) end
end)

Registry.on_config_changed(function(station)
  Depot.refresh_station(station)
  -- New fuel/cleanup station: send waiting trains that need it right away.
  if #ServiceStops.update_station(station) > 0 then
    Depot.refuel_idle()
    Depot.rescan_all()
  end
end)

-- Clean up the repeat locks of the warnings from time to time (every 60 heartbeats).
Heartbeat.add_task("alerts-cleanup", 60, Alerts.cleanup)

-- Stuck detection and cleaning up of vanished delivery trains: every 30 heartbeats (default 5 s)
Heartbeat.add_task("stuck", 30, Stuck.check, 7)

-- Send free trains that are low on fuel to refuel every 60 heartbeats (default 10 s)
-- – e.g. if no fuel station was free when they parked.
Heartbeat.add_task("refuel-idle", 60, function() Depot.refuel_idle(3) end, 23)
-- "Refuel until (%)": let trains at fuel stations go as soon as the target is reached (only waiting trains)
Heartbeat.add_task("refuel-target", 1, RefuelTarget.check)

-- Clean up reserved trips that never arrived (destination removed, train destroyed, no
-- path): every 600 heartbeats (default 100 s), reservations older than 10 minutes are dropped.
Heartbeat.add_task("pending-sweep", 600, function()
  Pending.sweep(10 * 60 * 60)
  Rekey.sweep(10 * 60 * 60) -- elevator trips whose end was never reported
  Jobs.sweep() -- jobs of add-ons whose train has disappeared
  -- entries of destroyed trains (every rebuild creates a new ID)
  local manager = game.train_manager
  for _, tbl in pairs({ storage.trains.home, storage.statistics and storage.statistics.trains, storage.trains.held,
    storage.trains.waiting_at, storage.trains.addon_idle, storage.trains.own_records }) do
    for id in pairs(tbl) do
      if not (manager.get_train_by_id(id) or Rekey.in_transfer(id)) then tbl[id] = nil end
    end
  end
end)

-- Free trains that someone has loaded by hand: look at them every 60 heartbeats.
Heartbeat.add_task("cleanup-idle", 60, function() Depot.cleanup_idle(3, 20) end, 35)

-- Trains with leftover cargo for which no cleanup was free: try again every 60 heartbeats.
Heartbeat.add_task("cleanup-retry", 60, function() Depot.retry_cargo(3) end, 47)
