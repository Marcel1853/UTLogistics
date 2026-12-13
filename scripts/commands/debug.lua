--- /utl-debug: Fenster „Debug-Log“ öffnen bzw. schließen. Nur Admins, weil es laufend rechnet, solange es offen ist.
local Debug = require("scripts.gui.debug.window")

commands.add_command("utl-debug", { "utl-command.debug-help" }, function(command)
  local player = command.player_index and game.get_player(command.player_index)
  if not player then return end
  if not player.admin then
    player.print({ "utl-command.admin-only", "/utl-debug" })
    return
  end
  if Debug.get(player.index) then Debug.close(player.index) else Debug.open(player) end
end)
