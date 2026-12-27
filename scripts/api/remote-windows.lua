--- Remote functions that open further windows (wiki pictures, tests). Own file: the windows load
--- remote-more.lua themselves, so these cannot live there (circular require).
local AdminWindow = require("scripts.gui.admin.window")
local ParamWindows = require("scripts.gui.parameter.window")
local Ask = require("scripts.parameter.fields")

local Windows = {}

--- Open the admin window. Only for admins, like /utl-admin.
function Windows.open_admin(player_index)
  local player = game.get_player(player_index)
  if not (player and player.admin) then return false end
  if not AdminWindow.get(player_index) then AdminWindow.open(player) end
  return true
end

--- Open the question window of the parameter planner with all points, as if a blueprint with parameters was
--- placed. `cfg` = station settings (role etc.), `tab` = 1 general, 2 goods, 3 values.
function Windows.open_parameter_window(player_index, cfg, tab)
  local player = game.get_player(player_index)
  if not player then return false end
  local keys = {}
  for _, entry in ipairs(Ask.list) do keys[#keys + 1] = entry.key end
  ParamWindows.ask(player, keys, cfg or {}, 1, nil, tab)
  return true
end

return Windows
