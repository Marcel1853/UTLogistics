--- Wires the "Debug log" window to GUI events and the heartbeat (command: scripts/commands/debug.lua).
local Events = require("scripts.core.events")
local Heartbeat = require("scripts.core.heartbeat")
local Debug = require("scripts.gui.debug.window")

local function handle(event)
  local element = event.element
  if not (element and element.valid) then return end
  local action = element.tags and element.tags.utl_debug
  local player = action and game.get_player(event.player_index)
  if not player then return end
  -- checkboxes come through their own event (otherwise twice)
  if event.name == defines.events.on_gui_click and element.type == "checkbox" then return end
  Debug.handle(player, action, element)
end

Events.on(defines.events.on_gui_click, handle)
Events.on(defines.events.on_gui_checked_state_changed, handle)
Events.on_configuration_changed(Debug.close_all)
Heartbeat.add_task("debug-log", 1, Debug.step)
