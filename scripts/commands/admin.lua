--- /utl-admin: Admin-Fenster öffnen bzw. schließen (nur Admins).
local Admin = require("scripts.gui.admin.window")

commands.add_command("utl-admin", { "utl-command.admin-help" }, function(command)
  local player = command.player_index and game.get_player(command.player_index)
  if not player then return end
  if not player.admin then
    player.print({ "utl-command.admin-only", "/utl-admin" })
    return
  end
  if Admin.get(player.index) then Admin.close(player.index) else Admin.open(player) end
end)
