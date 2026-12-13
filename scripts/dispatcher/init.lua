--- Wires the dispatcher to the heartbeat.
local Events = require("scripts.core.events")
local Heartbeat = require("scripts.core.heartbeat")
local Dispatch = require("scripts.dispatcher.dispatch")
local Depot = require("scripts.trains.depot")
local Reach = require("scripts.dispatcher.reach")
local Registry = require("scripts.stations.registry")

-- Rail network changed (rails/signals built or removed): drop the reachability cache.
local topology_filter = {}
for _, type in ipairs(Reach.TOPOLOGY_TYPES) do topology_filter[#topology_filter + 1] = { filter = "type", type = type } end
-- The filters of all handlers of an event are merged (core/events.lua) – so train stops and
-- combinators arrive here too. Only real rail/signal changes count.
local topology_types = {}
for _, type in ipairs(Reach.TOPOLOGY_TYPES) do topology_types[type] = true end
local function topology_changed(event)
  local entity = event.entity
  if not (entity and entity.valid) or topology_types[entity.type] then Reach.invalidate() end
end
for _, event in ipairs({
  defines.events.on_built_entity, defines.events.on_robot_built_entity, defines.events.script_raised_built,
  defines.events.script_raised_revive, defines.events.on_player_mined_entity, defines.events.on_robot_mined_entity,
  defines.events.on_entity_died, defines.events.script_raised_destroy,
}) do
  Events.on(event, topology_changed, topology_filter)
end

-- Setting changed in the window (e.g. "Active provider"): index again, even if supply and
-- demand do not change.
Registry.on_config_changed(function(station) storage.stations.dirty[station.unit] = true end)

-- Every 3 heartbeats (default interval 10 → every 30 ticks).
Heartbeat.add_task("dispatch", 3, Dispatch.run)
-- Collective warning "no free train" per network (every 60 heartbeats, 10 s by default)
Heartbeat.add_task("starving-alerts", 60, Dispatch.starving_alerts, 11)

-- After a mod update: index all stations again and pick up depot trains that are already parked.
Events.on_configuration_changed(function()
  for unit, station in pairs(storage.stations.by_unit) do
    storage.stations.dirty[unit] = true
    Depot.scan(station)
  end
end)
