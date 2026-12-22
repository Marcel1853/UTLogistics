--- Copy settings as in vanilla: Shift + right click on a UTL station,
--- Shift + left click on another one. Takes over role, network, all values and the
--- request slots. Works between UTL train stops and between combinators.
local Events = require("scripts.core.events")
local Registry = require("scripts.stations.registry")
local Reader = require("scripts.stations.reader")
local Roles = require("scripts.stations.roles")
local Fields = require("scripts.stations.fields")
local util = require("util")

local Paste = {}

--- Apply settings (copy of `config`) to `station` – for Shift click and blueprints.
function Paste.apply(station, config)
  local cfg = util.table.deepcopy(config)
  Fields.fill(cfg)
  Roles.derive(cfg)
  station.config = cfg
  Reader.read(station)
  Registry.config_changed(station)
end

--- Transfer the settings of station `source` to station `destination`.
function Paste.copy(source, destination)
  if source == destination then return false end
  Paste.apply(destination, source.config)
  return true
end

local function station_of(entity)
  if not (entity and entity.valid and entity.unit_number) then return nil end
  return Registry.get(entity.unit_number)
end

-- Only happens with player actions (cannot be triggered headless without a player).
Events.on(defines.events.on_entity_settings_pasted, function(event)
  local source = station_of(event.source)
  local destination = station_of(event.destination)
  if source and destination then Paste.copy(source, destination) end
end)

return Paste
