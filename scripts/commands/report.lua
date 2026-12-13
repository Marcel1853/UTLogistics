--- /utl-report: Fenster „Fehler melden“ öffnen bzw. schließen.
local Report = require("scripts.gui.report.window")

commands.add_command("utl-report", { "utl-command.report-help" }, function(command)
  local player = command.player_index and game.get_player(command.player_index)
  if not player then return end
  if Report.get(player.index) then Report.close(player.index) else Report.open(player) end
end)
