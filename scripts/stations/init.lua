--- Wires the station area to events and heartbeat.
local C = require("scripts.core.constants")
local Events = require("scripts.core.events")
local Heartbeat = require("scripts.core.heartbeat")
local Registry = require("scripts.stations.registry")
local Reader = require("scripts.stations.reader")
local Paste = require("scripts.stations.settings-paste") -- register before the GUI handler
local Blueprint = require("scripts.stations.blueprint")
local Output = require("scripts.stations.output")
local Settings = require("scripts.stations.settings-combinator")
local Unlocks = require("scripts.core.unlocks")
local Config = require("scripts.core.config")
local PublicEvents = require("scripts.api.public-events")

-- The UTL train stop is of type train-stop too, the type filter covers it.
local build_filter = {
  { filter = "name", name = C.station_combinator },
  { filter = "type", type = "train-stop" },
  { filter = "name", name = C.station_settings },
}

--- Settings combinator has taken over values from a blueprint: read the station again.
local function settings_taken(station)
  Reader.read(station)
  Registry.config_changed(station)
end

-- Building (also from blueprints): take over the settings from the tags. After that the settings
-- combinator wins (blueprint parameters, scripts/stations/settings-combinator.lua).
local function on_built(event)
  local entity = event.entity
  if entity and entity.valid and entity.name == C.station_settings then
    -- built on its own (the train stop already existed): assign it to the station below
    local station = Settings.adopt(entity)
    if station then settings_taken(station) end
    return
  end
  local station = Registry.on_built(entity)
  if event.tags then Blueprint.apply_tags(station, event.tags) end
  if station then
    Output.refresh(station)
    if Settings.refresh(station) then settings_taken(station) end
    PublicEvents.raise_data("on_station_created", PublicEvents.station_info(station))
  end
end

Events.on(defines.events.on_built_entity, on_built, build_filter)
-- UTL new in the save or scenario: pick up what already exists and place the outputs.
Events.on_init(function()
  Registry.scan()
  for _, station in pairs(storage.stations.by_unit) do
    Output.refresh(station)
    if Settings.refresh(station) then settings_taken(station) end
  end
end)
Events.on_start(function() Registry.started = true end)
Events.on(defines.events.on_robot_built_entity, on_built, build_filter)
Events.on(defines.events.script_raised_built, on_built, build_filter)
Events.on(defines.events.script_raised_revive, on_built, build_filter)

-- Blueprint placed (ghosts): move the settings combinator of older blueprints next to the centre of the
-- train stop – if it was on top of it and built first, the train stop sometimes disappeared.
Events.on(defines.events.on_built_entity, function(event)
  local entity = event.entity
  if entity and entity.valid and entity.type == "entity-ghost" then Settings.move_ghost(entity) end
end, { { filter = "ghost_name", name = C.station_settings }, { filter = "ghost_type", type = "train-stop" } })
-- Cloned (editor, platforms …): take over the settings of the source.
Events.on(defines.events.on_entity_cloned, function(event)
  local station = Registry.on_built(event.destination)
  local source = event.source
  local original = source and source.valid and source.unit_number and Registry.get(source.unit_number)
  if station and original then Paste.apply(station, original.config) end
end, build_filter)

Events.on(defines.events.on_object_destroyed, function(event)
  if event.type == defines.target_type.entity and event.useful_id then
    Registry.on_destroyed(event.useful_id)
  end
end)

Heartbeat.add_task("stations-read", 1, Reader.step)
Heartbeat.add_task("station-output", 1, Output.step)

-- Coloured lamps of the train stops
local Lamps = require("scripts.stations.lamps")
Heartbeat.add_task("station-lamps", 3, Lamps.step, 2)
Registry.on_config_changed(Lamps.refresh)
Registry.on_lost(Lamps.destroy)
Events.on_configuration_changed(Lamps.on_configuration_changed)
Events.on(defines.events.on_train_changed_state, function(event) Lamps.on_train(event.train) end)
Config.listen(function(name)
  if name:find("^utl%-status%-color%-") then Lamps.colors_changed() end
end)

-- Job output: create it when a station gets a train stop, and remove it together with it.
Registry.on_config_changed(Output.refresh)
Registry.on_lost(Output.destroy)
-- Settings combinator: write changes into it (or take over values from a blueprint)
Registry.on_config_changed(function(station)
  if Settings.refresh(station) then settings_taken(station) end
end)
Registry.on_lost(Settings.destroy)

--- Create or remove outputs again – for one force (research) or all (setting).
local function refresh_outputs(force)
  for _, station in pairs(storage.stations.by_unit) do
    if not force or Unlocks.force_of(station) == force then Output.refresh(station) end
  end
end

-- Technology "Loading control" finished or reversed: adjust the outputs of this force.
local function on_research(event)
  local tech = event.research
  if tech and tech.name == Unlocks.LOADING_TECH then refresh_outputs(tech.force) end
end
Events.on(defines.events.on_research_finished, on_research)
Events.on(defines.events.on_research_reversed, on_research)

-- Map setting "UTL features need research" changed (menu or UTL Manager).
Config.listen(function(name)
  if name == "utl-research-required" or name == "utl-station-output" then refresh_outputs(nil) end
end)

-- After mod updates add missing station values (new fields get their default).
local Fields = require("scripts.stations.fields")
Events.on_configuration_changed(function()
  for _, station in pairs(storage.stations.by_unit) do
    if station.config then
      Fields.fill(station.config)
      Output.refresh(station) -- existing saves get their output
      Settings.refresh(station) -- … and their settings combinator
    end
  end
end)
