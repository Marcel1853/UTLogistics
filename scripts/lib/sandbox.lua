--- For the scenarios (not for the mod itself): everything researched and cheat mode – also after a
--- mod update. Every scenario researches everything at the start; if a later update brings a new
--- technology (e.g. "UTL: Storage" in 0.0.8), it would otherwise be locked in a running save.
--- Usage in the control.lua of a scenario:
---   script.on_configuration_changed(Sandbox.refresh)
local Sandbox = {}

--- All teams except the built-in enemies: research everything; all players into cheat mode.
function Sandbox.refresh()
  for _, force in pairs(game.forces) do
    if force.name ~= "enemy" and force.name ~= "neutral" then force.research_all_technologies() end
  end
  for _, player in pairs(game.players) do player.cheat_mode = true end
end

return Sandbox
