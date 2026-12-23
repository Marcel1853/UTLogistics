--- Events of the parts that only the window of the UTL train stop has: train stop (section-stop.lua), circuit connection
--- (panel-circuit.lua) and the button that opens Factorio's own window.
local Events = require("scripts.core.events")
local Registry = require("scripts.stations.registry")
local RenameStop = require("scripts.trains.rename-stop")
local Window = require("scripts.gui.station.window")
local StopSection = require("scripts.gui.station.section-stop")
local Layout = require("scripts.gui.station.layout")
local Circuit = require("scripts.gui.station.panel-circuit")
local RenamePopup = require("scripts.gui.station.rename-popup")

--- tags, gui, train stop, station – or nothing if the event does not belong to an open train stop window.
local function context(event)
  local element = event.element
  local tags = element and element.valid and element.tags
  if not (tags and tags.utl_action) then return nil end
  local gui = Window.get(event.player_index)
  local station = gui and gui.stop and Registry.get(gui.unit)
  if not (station and station.stop and station.stop.valid) then return nil end
  return tags, gui, station.stop, station
end

--- Build the window anew for everyone who has this station open.
local function reopen(station)
  for player_index, gui in pairs(storage.guis) do
    local player = gui.unit == station.unit and game.get_player(player_index)
    if player then Window.open(player, station, gui.standalone) end
  end
end

--- A new name rebuilds the train stop window (on_entity_renamed below), which also closes the rename window.
local function take_name(player_index, stop, name)
  local player = game.get_player(player_index)
  if not RenameStop.rename(stop, name) and player then RenamePopup.close(player) end
end

Events.on(defines.events.on_gui_click, function(event)
  local tags, gui, stop, station = context(event)
  if not (tags and gui and stop and station) then return end
  if tags.utl_action == "stop_name_edit" then
    local player = game.get_player(event.player_index)
    if player then gui.rename = RenamePopup.open(player, stop, gui.frame) end
  elseif tags.utl_action == "stop_name_ok" then
    if gui.rename and gui.rename.name.valid then take_name(event.player_index, stop, gui.rename.name.text) end
  elseif tags.utl_action == "stop_name_pick" then
    take_name(event.player_index, stop, tags.name) -- a name from the list, as in Factorio's window
  elseif tags.utl_action == "stop_name_close" then
    local player = game.get_player(event.player_index)
    if player then RenamePopup.close(player) end
  elseif tags.utl_action == "stop_color" then
    gui.stop.panel.visible = not gui.stop.panel.visible
  elseif tags.utl_action == "stop_color_preset" then
    StopSection.set_preset(gui.stop, stop, tags.index)
  else
    local player = game.get_player(event.player_index)
    if not player then return end
    if tags.utl_action == "factorio_window" then
      Window.open_factorio(player, stop)
    elseif tags.utl_action == "stop_panel" then
      Layout.toggle_panel(player.index, tags.panel)
      Window.open(player, station)
    elseif tags.utl_action == "stop_map" then
      Window.close(player.index)
      player.set_controller({ type = defines.controllers.remote, surface = stop.surface, position = stop.position })
    elseif tags.utl_action == "stop_train" then
      local stock = game.get_entity_by_unit_number(tags.unit)
      if stock and stock.valid then player.opened = stock end
    end
  end
end)

Events.on(defines.events.on_gui_confirmed, function(event)
  local tags, gui, stop, station = context(event)
  if not (tags and gui and stop and station) then return end
  local action = tags.utl_action
  if action == "stop_name" then
    take_name(event.player_index, stop, event.element.text)
  elseif action == "stop_limit" or action == "stop_priority" or action == "circuit_constant" then
    reopen(station) -- show the number that was taken over
  end
end)

Events.on(defines.events.on_gui_value_changed, function(event)
  local tags, gui, stop = context(event)
  if not (tags and gui and stop) then return end
  local action = tags.utl_action
  if action == "stop_color_value" then
    StopSection.set_channel(gui.stop, stop, tags.channel, event.element.slider_value, "slider")
  elseif action == "stop_limit" or action == "stop_priority" then
    StopSection.slide(stop, action, event.element)
  end
end)

Events.on(defines.events.on_gui_text_changed, function(event)
  local tags, gui, stop = context(event)
  if not (tags and gui and stop) then return end
  local action = tags.utl_action
  if action == "stop_name" then
    if gui.rename and gui.rename.names.valid then RenamePopup.fill(gui.rename, stop, event.element.text) end
  elseif action == "stop_limit" or action == "stop_priority" then
    StopSection.type(stop, action, event.element)
  elseif action == "stop_color_text" then
    StopSection.set_channel(gui.stop, stop, tags.channel, tonumber(event.element.text) or 0, "text")
  elseif action == "circuit_constant" then
    Circuit.set_constant(stop, tags.key, event.element.text)
  end
end)

Events.on(defines.events.on_gui_checked_state_changed, function(event)
  local tags, _, stop, station = context(event)
  if not (tags and stop and station) then return end
  local action, state = tags.utl_action, event.element.state
  if action == "stop_limit_on" then
    StopSection.set_limit_on(stop, state)
    reopen(station)
  elseif action == "circuit_colour" then
    -- do not read the station here: the old signals are still on the wires in this tick
    Circuit.set_colour(stop, tags.side, tags.color, state)
    reopen(station)
  elseif action == "circuit_switch" then
    Circuit.set_switch(stop, tags.key, state)
    reopen(station)
  end
end)

Events.on(defines.events.on_gui_elem_changed, function(event)
  local tags, _, stop, station = context(event)
  if not (tags and stop and station) then return end
  if tags.utl_action == "circuit_signal" then
    Circuit.set_signal(stop, tags.key, event.element.elem_value)
  elseif tags.utl_action == "circuit_condition_signal" then
    Circuit.set_condition(stop, tags.key, tags.part, event.element.elem_value)
    reopen(station) -- number field on/off
  end
end)

Events.on(defines.events.on_gui_selection_state_changed, function(event)
  local tags, _, stop = context(event)
  if tags and stop and tags.utl_action == "circuit_comparator" then
    Circuit.set_comparator(stop, tags.key, event.element.selected_index)
  end
end)

-- The tabs with the trains are only filled when they are visible.
Events.on(defines.events.on_gui_selected_tab_changed, function(event)
  local gui = Window.get(event.player_index)
  if gui and gui.trains and event.element == gui.tabs then Window.refresh(event.player_index) end
end)

-- Renamed (here, in Factorio's window or by a script): refresh open windows.
Events.on(defines.events.on_entity_renamed, function(event)
  local entity = event.entity
  local station = entity.valid and entity.unit_number and Registry.get(entity.unit_number)
  if station then reopen(station) end
end)
