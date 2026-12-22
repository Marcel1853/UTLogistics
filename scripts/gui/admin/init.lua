--- Wires the admin window to the GUI events (command: scripts/commands/admin.lua).
local Events = require("scripts.core.events")
local Admin = require("scripts.gui.admin.window")

local function context(event)
  local element = event.element
  if not (element and element.valid) then return nil end
  local tags = element.tags
  local action = tags and tags.utl_admin
  local player = action and game.get_player(event.player_index)
  if not player then return nil end
  return action, tags, player, element
end

local function handle(event)
  local action, tags, player, element = context(event)
  if not (action and player) then return end
  -- Clicks only on buttons: otherwise a click into a text field or a drop-down would take over the
  -- displayed (inherited) value as an own team value. Values come through their own events.
  if event.name == defines.events.on_gui_click and element
    and element.type ~= "button" and element.type ~= "sprite-button" then return end
  -- text fields: take over the value, but do not rewrite the field while typing
  local typing = event.name == defines.events.on_gui_text_changed
  if Admin.handle(player, action, tags, element) and not typing then Admin.refresh(player.index) end
end

Events.on(defines.events.on_gui_click, handle)
Events.on(defines.events.on_gui_selection_state_changed, handle)
Events.on(defines.events.on_gui_checked_state_changed, handle)
Events.on(defines.events.on_gui_text_changed, handle)
Events.on(defines.events.on_gui_confirmed, function(event)
  local action, _, player = context(event)
  if action and player then Admin.refresh(player.index) end
end)
Events.on(defines.events.on_gui_closed, function(event)
  if Admin.is_window(event.element) then Admin.close(event.player_index) end
end)
Events.on_configuration_changed(Admin.close_all)
