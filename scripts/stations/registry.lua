--- Manages stations. Two kinds with the same logic behind them:
---   kind = "stop":       UTL train stop, reads its own circuit network.
---   kind = "combinator": UTL combinator, connected by wire (output) to a normal train stop.
--- The key is the unit_number of the signal source (`entity`).
--- Removal is always detected via on_object_destroyed (player, robots,
--- script, surface deleted …).
local C = require("scripts.core.constants")
local Heartbeat = require("scripts.core.heartbeat")
local Util = require("scripts.lib.util")
local Log = require("scripts.lib.log")
local Roles = require("scripts.stations.roles")
local Fields = require("scripts.stations.fields")
local State = require("scripts.core.state")
local PublicEvents = require("scripts.api.public-events")

local Registry = {}

-- Other areas (deliveries, depots) hook in here without the registry knowing them.
local lost_listeners = {}    -- fn(station): station removed or without a train stop
local changed_listeners = {} -- fn(station): settings changed in the window/via the API

function Registry.on_lost(fn) lost_listeners[#lost_listeners + 1] = fn end
function Registry.on_config_changed(fn) changed_listeners[#changed_listeners + 1] = fn end

local function notify(listeners, station)
  for i = 1, #listeners do listeners[i](station) end
end

function Registry.config_changed(station)
  notify(changed_listeners, station)
  PublicEvents.raise_data("on_station_changed", PublicEvents.station_info(station))
end

local function new_config()
  local cfg = {
    mode = "station",
    provide = true,
    request = true,
    network = "default",
  }
  Fields.fill(cfg)
  Roles.derive(cfg)
  return cfg
end

local function link(station, stop)
  station.stop = stop
  station.stop_unit = stop.unit_number
  storage.stations.by_stop[stop.unit_number] = station.unit
  script.register_on_object_destroyed(stop)
end

local function insert(entity, kind)
  local stations = storage.stations
  local unit = entity.unit_number
  local station = {
    unit = unit,
    kind = kind,
    entity = entity, -- signal source
    stop = nil,
    stop_unit = nil,
    config = new_config(),
    provide = {}, provide_count = 0, -- [key] = amount above the threshold
    request = {}, request_count = 0, -- [key] = demand above the threshold
    version = 0,
    last_read = 0,
  }
  stations.by_unit[unit] = station
  stations.count = stations.count + 1
  script.register_on_object_destroyed(entity)
  Log.debug("Station created: " .. kind .. " " .. unit)
  return station
end

-- The combinator belongs to the normal train stop that is connected by wire (red or green) to its
-- OUTPUT. The output, so that signals of the train stop do not get into the stock (input).
local OUTPUTS = { defines.wire_connector_id.combinator_output_red, defines.wire_connector_id.combinator_output_green }

--- Normal train stop at the output of the combinator (first one found) or nil.
local function wired_stop(combinator)
  for _, id in ipairs(OUTPUTS) do
    local connector = combinator.get_wire_connector(id, false)
    if connector then
      for _, connection in pairs(connector.connections) do
        local owner = connection.target.owner
        if owner and owner.valid and owner.type == "train-stop" and not C.utl_stops[owner.name] then return owner end
      end
    end
  end
  return nil
end

function Registry.get(unit)
  return storage.stations.by_unit[unit]
end

--- Station for a clicked entity (combinator or UTL train stop).
function Registry.get_or_add(entity)
  return Registry.get(entity.unit_number) or Registry.on_built(entity)
end

function Registry.add_utl_stop(stop)
  local existing = Registry.get(stop.unit_number)
  if existing then return existing end
  local station = insert(stop, "stop")
  link(station, stop)
  Heartbeat.update_registration()
  return station
end

function Registry.add_combinator(entity)
  local existing = Registry.get(entity.unit_number)
  if existing then return existing end
  local station = insert(entity, "combinator")
  Registry.relink(station)
  Heartbeat.update_registration()
  return station
end

--- Update the assignment combinator ↔ train stop according to the wire at the output (when building and
--- during the regular reading – wires do not raise an event). A train stop belongs to at most one station.
function Registry.relink(station)
  if station.kind ~= "combinator" or not station.entity.valid then return end
  local stop = wired_stop(station.entity)
  local by_stop = storage.stations.by_stop
  if stop then
    if stop.unit_number == station.stop_unit then return end
    local owner = by_stop[stop.unit_number]
    if owner and owner ~= station.unit and storage.stations.by_unit[owner] then stop = nil end -- already taken
  end
  if not stop and not station.stop_unit then return end
  if station.stop_unit then
    notify(lost_listeners, station)
    by_stop[station.stop_unit] = nil
    station.stop, station.stop_unit = nil, nil
  end
  if stop then
    link(station, stop)
    notify(changed_listeners, station) -- e.g. depot: pick up trains waiting there
  end
end

--- Returns the new station (if one was created).
function Registry.on_built(entity)
  State.ensure() -- build events can come before UTL's on_init (scenario script)
  if not (entity and entity.valid) then return nil end
  local name = entity.name
  if C.utl_stops[name] then
    return Registry.add_utl_stop(entity)
  elseif name == C.station_combinator then
    return Registry.add_combinator(entity)
  end
  return nil
end

--- Pick up UTL train stops and combinators that are already built and that UTL does not know. A scenario
--- script runs before UTL's on_init; build events it raises at that point do not reach UTL yet.
function Registry.scan()
  State.ensure()
  local names = { C.station_combinator }
  for name in pairs(C.utl_stops) do
    if prototypes.entity[name] then names[#names + 1] = name end -- utl-port only with Cargo Ships
  end
  for _, surface in pairs(game.surfaces) do
    for _, entity in pairs(surface.find_entities_filtered({ name = names })) do
      if not Registry.get(entity.unit_number) then Registry.on_built(entity) end
    end
  end
end

--- false as long as UTL's on_init/on_load has not run yet (the scenario script starts first).
Registry.started = false

--- A registered object is gone. `unit` is the unit_number (useful_id).
function Registry.on_destroyed(unit)
  local stations = storage.stations
  local station = stations.by_unit[unit]
  if station then
    notify(lost_listeners, station)
    if station.stop_unit then stations.by_stop[station.stop_unit] = nil end
    stations.by_unit[unit] = nil
    stations.dirty[unit] = nil
    if stations.cursor == unit then stations.cursor = nil end
    stations.count = stations.count - 1
    Log.debug("Station removed: " .. unit)
    PublicEvents.raise_data("on_station_removed", { station = unit, kind = station.kind })
    Heartbeat.update_registration()
    return
  end

  -- The normal train stop of a combinator is gone.
  local owner_unit = stations.by_stop[unit]
  if owner_unit then
    stations.by_stop[unit] = nil
    local owner = stations.by_unit[owner_unit]
    if owner then
      notify(lost_listeners, owner)
      owner.stop, owner.stop_unit = nil, nil
      Registry.relink(owner) -- maybe another train stop is still on the wire
    end
  end
end

return Registry
