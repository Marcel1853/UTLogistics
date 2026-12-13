--- Zug-Events: Depot-Pool und Lieferfortschritt, rein ereignisgetrieben.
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
  if delivery then Stuck.progress(delivery) end -- Hänger-Erkennung: Zustandswechsel = Fortschritt

  if MANUAL[state] then
    -- SE schaltet Züge beim Durchfahren des Aufzugs kurz auf Handbetrieb: kein Abbruch. Ebenso,
    -- wenn ein anderer Mod den Zug festhält oder umbaut (Schnittstelle hold_train/begin_train_change).
    if Rekey.protected(id) then return end
    Depot.remove(id)
    storage.trains.service[id] = nil
    Pending.release(id)
    if delivery then Deliveries.cancel(delivery, "manual") end
    return
  end

  -- Lieferzug findet keinen Weg (Gleis abgerissen, Signal falsch …): warnen. Nicht direkt bei der
  -- Abfahrt: dann erst die Abfahrt verbuchen (sonst hinge die Lieferung, z. B. wenn das Depot hinter
  -- einem Weltraumaufzug liegt und der Aufzug-Halt erst bei der Abfahrt dazukommt).
  if state == S.no_path and delivery and event.old_state ~= S.wait_station then
    local target = delivery.state == "to_provider" and delivery.from or delivery.to
    Alerts.raise("train", "no_path", train.front_stock, { "utl-alert.no-path", Alerts.train_name(train), target or "?" },
      "no-path:" .. id)
    return
  end

  if state == S.wait_station then
    local stop = train.station -- nil am Schienen-Wegpunkt
    if not stop then return end
    if delivery then
      Pending.release(id, stop.unit_number) -- z. B. Tankhalt auf dem Weg: zählt jetzt das Vanilla-Zuglimit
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
        Filters.reset(id) -- Sicherheitsnetz: im Depot sind die Wagen wieder frei
        Depot.arrive(train, stop, station)
        Output.mark(unit) -- Depot-Ausgabe: Zug steht hier
      else
        if station and (station.config.roles.fuel or station.config.roles.cleanup) then
          storage.trains.visiting[id] = stop -- für „direkt der nächste Auftrag“ bei der Abfahrt
          Pending.release(id, stop.unit_number) -- angekommen: zählt jetzt das Vanilla-Zuglimit
        end
        Depot.stray(train, stop) -- gleichnamige Haltestelle ohne Depot-Rolle?
      end
    end
  elseif event.old_state == S.wait_station then
    if delivery then
      Balance.on_depart(delivery)
      -- Lieferung fertig, Zug leer und betankt: direkt der nächste Auftrag statt ins Depot
      if Deliveries.on_depart(delivery) then
        local requester = Registry.get(delivery.requester)
        -- kein Anschlussauftrag: zu einem Depot mit Platz lenken („max. Züge“ am Depot)
        if not Dispatch.chain(train, delivery.network or "default", requester and requester.stop, delivery.depot) then
          DepotRoute.send_home(train)
        end
      end
      -- nach einer Lieferung über den Weltraumaufzug: zurück auf die Seite des Depots
      if not Deliveries.of_train(id) then Home.ensure(train) end
    else
      -- Abfahrt aus dem Depot: dessen Ausgabe neu schreiben
      local home = storage.trains.home[id]
      local depot_unit = home and home.stop.valid and storage.stations.by_stop[home.stop.unit_number]
      if depot_unit then Output.mark(depot_unit) end
      Depot.remove(id)
      -- Abfahrt von Tankstelle/Cleanup nach einer Dienstfahrt: ebenfalls direkt weiter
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
          DepotRoute.send_home(train) -- nur, wenn der nächste Halt das Depot ist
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
  RefuelLock.clear(id) -- Tanken vorbei: vor on_state, der Anschlussauftrag setzt dort schon neue Ladefilter
  on_state(event)
  -- Ereignisse an andere Mods: Ein Empfänger darf den Zug dabei umbauen (an-/abkuppeln) – danach ist
  -- `train` ungültig, also vor jedem weiteren Zugriff prüfen.
  if train.valid then RefuelTarget.state_changed(train) end -- „Tanken bis (%)“
  if train.valid then TrainEvents.state_changed(event, delivery) end -- Ankunft/Abfahrt für andere Mods
  if train.valid and storage.jobs.by_train[id] then Jobs.state_changed(train) end -- Auftrag eines Add-ons
end

Events.on(defines.events.on_train_changed_state, function(event)
  State.ensure() -- Züge eines Szenario-Scripts können vor UTLs on_init entstehen
  Perf.measure("zug-event", on_state_and_events, event)
end)

--- Kennt UTL diese Zug-ID (Lieferung, Depot, Heimat, Dienstfahrt, festgehalten, Umzug)?
local function known(id)
  local trains = storage.trains
  return storage.deliveries.by_train[id] or trains.by_id[id] or trains.home[id] or trains.service[id]
    or trains.held[id] or trains.filtered[id] or trains.pending[id] or trains.visiting[id] or trains.cargo_waiting[id]
    or Rekey.in_transfer(id)
end

-- Zug umgebaut (Wagen an-/abgekoppelt): alte Zug-IDs sind ungültig.
Events.on(defines.events.on_train_created, function(event)
  State.ensure()
  local old_ids, canceled, changing = {}, {}, false
  local function retire(old)
    if not old then return end
    if not known(old) then return end
    old_ids[#old_ids + 1] = old
    -- fährt durch einen Weltraumaufzug (SE) oder ein Add-on baut ihn um bzw. hält ihn fest: die
    -- Einträge ziehen am Ende um (rekey.lua, train-change.lua)
    if Rekey.protected(old) then
      changing = true
      return
    end
    local done, delivery_id = TrainChange.retire(old)
    if done then canceled[#canceled + 1] = delivery_id end
  end
  retire(event.old_train_id_1)
  retire(event.old_train_id_2)
  -- Der alte Zug ist schon ungültig (cancel konnte seine Halte nicht löschen): der neue Zug erbt
  -- sonst die temporären UTL-Halte und führe die Tour ohne Lieferung weiter.
  local train = event.train
  if canceled[1] and train.valid then Schedule.clear(train) end
  if old_ids[1] and train.valid then
    PublicEvents.raise_data("on_train_rebuilt", { train = train, train_id = train.id, old_train_ids = old_ids,
      canceled = canceled, changing = changing })
  end
end)

-- Umbenannte Haltestelle: Depot-Namen neu ermitteln.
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
  -- Neue Tank-/Cleanup-Station: wartende Züge, die sie brauchen, gleich hinschicken.
  if #ServiceStops.update_station(station) > 0 then
    Depot.refuel_idle()
    Depot.rescan_all()
  end
end)

-- Wiederholsperren der Warnungen gelegentlich aufräumen (alle 60 Heartbeats).
Heartbeat.add_task("alerts-cleanup", 60, Alerts.cleanup)

-- Hänger-Erkennung und Aufräumen verschwundener Lieferzüge: alle 30 Heartbeats (Standard 5 s)
Heartbeat.add_task("stuck", 30, Stuck.check, 7)

-- Freie Züge, die knapp an Treibstoff sind, alle 60 Heartbeats (Standard 10 s) zum Tanken
-- schicken – z. B. wenn beim Einparken gerade keine Tankstelle frei war.
Heartbeat.add_task("refuel-idle", 60, function() Depot.refuel_idle(3) end, 23)
-- „Tanken bis (%)“: Züge an Tankstellen losschicken, sobald das Ziel erreicht ist (nur wartende Züge)
Heartbeat.add_task("refuel-target", 1, RefuelTarget.check)

-- Vorgemerkte Fahrten aufräumen, die nie angekommen sind (Ziel abgerissen, Zug zerstört, kein
-- Weg): alle 600 Heartbeats (Standard 100 s), Vormerkungen älter als 10 Minuten fallen weg.
Heartbeat.add_task("pending-sweep", 600, function()
  Pending.sweep(10 * 60 * 60)
  Rekey.sweep(10 * 60 * 60) -- Aufzug-Fahrten, deren Ende nie gemeldet wurde
  Jobs.sweep() -- Aufträge von Add-ons, deren Zug verschwunden ist
  -- Einträge zerstörter Züge (jeder Umbau erzeugt eine neue ID)
  local manager = game.train_manager
  for _, tbl in pairs({ storage.trains.home, storage.statistics and storage.statistics.trains, storage.trains.held,
    storage.trains.waiting_at, storage.trains.addon_idle, storage.trains.own_records }) do
    for id in pairs(tbl) do
      if not (manager.get_train_by_id(id) or Rekey.in_transfer(id)) then tbl[id] = nil end
    end
  end
end)

-- Freie Züge, die jemand von Hand beladen hat: alle 60 Heartbeats einen Blick darauf.
Heartbeat.add_task("cleanup-idle", 60, function() Depot.cleanup_idle(3, 20) end, 35)

-- Züge mit Restladung, für die kein Cleanup frei war: alle 60 Heartbeats erneut versuchen.
Heartbeat.add_task("cleanup-retry", 60, function() Depot.retry_cargo(3) end, 47)
