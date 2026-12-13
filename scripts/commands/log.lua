--- /utl-log: alle Züge mit Auftrag in eine Datei schreiben, zum Anhängen an ein GitHub-Issue.
local TrainLog = require("scripts.gui.report.train-log")

commands.add_command("utl-log", { "utl-command.log-help" }, function(command)
  local player = command.player_index and game.get_player(command.player_index)
  if player then TrainLog.write(player) end
end)
