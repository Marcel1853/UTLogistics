--- Verdrahtet das Fenster „Fehler melden“ mit Befehl und GUI-Events.
local Events = require("scripts.core.events")
local Report = require("scripts.gui.report.window")

--- /utl-report: Fenster öffnen bzw. schließen.
commands.add_command("utl-report", { "utl-command.report-help" }, function(command)
  local player = command.player_index and game.get_player(command.player_index)
  if not player then return end
  if Report.get(player.index) then Report.close(player.index) else Report.open(player) end
end)

local function context(event)
  local element = event.element
  if not (element and element.valid) then return nil end
  local tags = element.tags
  local action = tags and tags.utl_report
  local player = action and game.get_player(event.player_index)
  if not player then return nil end
  return action, tags, player, element
end

Events.on(defines.events.on_gui_click, function(event)
  local action, tags, player, element = context(event)
  -- Häkchen kommen über ihr eigenes Ereignis (sonst doppelt)
  if not (action and player and element) or element.type == "checkbox" then return end
  if Report.handle(player, action, tags, element) then Report.refresh(player.index) end
end)

Events.on(defines.events.on_gui_checked_state_changed, function(event)
  local action, tags, player, element = context(event)
  if not (action and player and element) then return end
  if Report.handle(player, action, tags, element) then Report.refresh(player.index) end
end)

Events.on(defines.events.on_gui_closed, function(event)
  if Report.is_window(event.element) and not Report.jumping(event.player_index) then Report.close(event.player_index) end
end)

Events.on_configuration_changed(Report.close_all)

return Report
