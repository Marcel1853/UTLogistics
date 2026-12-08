--- Wege ins Depot, die UTL selbst lenkt: freien Depot-Platz gleichen Namens finden (mit „max.
--- Züge“ und Zuglimit, siehe capacity.lua) und den Zug per Schienen-Wegpunkt davor schicken; sein
--- Depot-Halt im Fahrplan führt ihn dann genau dorthin.
---   * relocate: Zug steht an einer gleichnamigen Haltestelle ohne Depot-Rolle bzw. im falschen Team.
---   * send_home: Zug fährt nach einer Fahrt ohne Anschlussauftrag zurück. Ohne diese Lenkung wählt
---     das Spiel das Depot nach Namen – „max. Züge“ am Depot gälte dann nicht.
local Schedule = require("scripts.trains.schedule")
local Networks = require("scripts.stations.networks")
local Pending = require("scripts.trains.pending")
local Capacity = require("scripts.trains.capacity")
local Held = require("scripts.trains.held")
local Log = require("scripts.lib.log")

local DepotRoute = {}

local MAX_DEPOT_CANDIDATES = 20
local NO_LIMIT = 4294967295 -- trains_limit bei abgeschaltetem Zuglimit (höchster uint32)
local DEPOT_DEFAULT = 1 -- ohne „max. Züge“ und Zuglimit: ein Zug je Depot-Haltestelle (wie bisher)

local function length_ok(cfg, length)
  return (cfg.min_train_length <= 0 or length >= cfg.min_train_length)
    and (cfg.max_train_length <= 0 or length <= cfg.max_train_length)
end

--- Nächstes erreichbares Depot namens `name` mit Platz, oder nil. `network` = nil: Netz egal;
--- `exclude` = Haltestelle, an der der Zug gerade steht.
local function find_free(train, name, surface, network, exclude)
  local length = #train.carriages
  local front = train.front_stock
  if not front then return nil end
  -- Team des Zuges (nicht der Haltestelle: die kann einem anderen Team gehören)
  local force = front.force_index
  local place = Networks.place(surface, force)
  local goals, stops = {}, {}
  -- Züge, die schon per Wegpunkt zu einem Depot unterwegs sind, zählen mit: sonst schickt UTL
  -- mehrere zum selben freien Depot, und die übrigen stauen sich davor.
  local heading = Pending.counts()
  for _, station in pairs(storage.stations.by_unit) do
    local stop, cfg = station.stop, station.config
    if cfg.roles.depot and stop and stop.valid and not stop.connected_rail then
      Log.debug_once("no-rail:" .. stop.unit_number,
        "Depot " .. Log.stop_name(stop) .. " hat kein Gleis: wird nicht angefahren, bis eins anliegt.")
    elseif cfg.roles.depot and stop and stop.valid and stop ~= exclude and stop.backer_name == name
      and stop.surface_index == surface and stop.force_index == force
      and (network == nil or Networks.related(place, cfg.network, network))
      and length_ok(cfg, length)
      and Capacity.has_room(stop, cfg, heading, DEPOT_DEFAULT) then
      stops[#stops + 1] = stop
      goals[#goals + 1] = { train_stop = stop }
      if #goals >= MAX_DEPOT_CANDIDATES then break end
    end
  end
  if #goals == 0 then
    Log.debug("Zug " .. train.id .. ": kein freies Depot „" .. name .. "“ mit Platz und passender Länge.")
    return nil
  end
  local result = game.train_manager.request_train_path({ train = train, goals = goals, steps_limit = 20000 })
  if not result.found_path then
    Log.debug("Zug " .. train.id .. ": keins der " .. #goals .. " freien Depots „" .. name .. "“ ist erreichbar.")
  end
  return result.found_path and stops[result.goal_index] or nil
end

--- Zug steht an `current` (gleicher Name wie ein Depot, aber keins bzw. fremdes Team): in ein
--- freies echtes Depot umsetzen.
function DepotRoute.relocate(train, current, network, after_service)
  local target = find_free(train, current.backer_name, current.surface_index, network, current)
  if not target then return false end
  if not Schedule.send_waypoint(train, target) then return false end
  Pending.reserve(train.id, { target })
  storage.trains.service[train.id] = after_service and "relocate-serviced" or "relocate"
  return true
end

--- Hat eins der Depots namens `name` (gleiche Oberfläche, gleiches Team) ein Factorio-Zuglimit?
local function vanilla_limited(name, surface, force)
  for _, station in pairs(storage.stations.by_unit) do
    local stop = station.stop
    if station.config.roles.depot and stop and stop.valid and stop.backer_name == name
      and stop.surface_index == surface and stop.force_index == force
      and stop.trains_limit and stop.trains_limit < NO_LIMIT then
      return true
    end
  end
  return false
end

--- Zug ist gerade ohne Anschlussauftrag abgefahren: zu einem Depot seines Namens mit Platz lenken.
--- Haben die Depots ein Factorio-Zuglimit, fährt er nach Namen und das Spiel wählt das Depot (GitHub #9): Züge auf
--- einem UTL-Wegpunkt sieht das Zuglimit nicht; schickte UTL hier Züge per Wegpunkt und das Spiel andere nach Namen,
--- landeten zu viele an einem Depot, und der überzählige Zug blieb mit „Ziel voll“ auf der Strecke stehen. Nach Namen
--- zählt das Spiel alle mit und lässt einen Zug bei vollem Depot an seiner letzten Station warten.
--- Nur wenn sein nächster Halt wirklich dieses Depot ist (kein Interrupt, keine weitere
--- Dienststation dazwischen). Findet sich kein Platz, fährt er wie bisher nach Fahrplan.
function DepotRoute.send_home(train)
  if not train.valid or Held.is(train.id) then return false end
  local home = storage.trains.home[train.id]
  if not (home and home.stop and home.stop.valid) then return false end
  local schedule = train.get_schedule()
  local current = schedule and schedule.current
  local record = current and schedule.get_record({ schedule_index = current })
  if not (record and record.station == home.depot and not record.temporary) then return false end
  local front = train.front_stock
  if front and vanilla_limited(home.depot, home.stop.surface_index, front.force_index) then return false end
  local unit = storage.stations.by_stop[home.stop.unit_number]
  local station = unit and storage.stations.by_unit[unit]
  local network = station and station.config.network or nil
  local target = find_free(train, home.depot, home.stop.surface_index, network, nil)
  if not target then return false end
  if not Schedule.waypoint_before(train, target, current) then return false end
  Pending.reserve(train.id, { target })
  return true
end

return DepotRoute
