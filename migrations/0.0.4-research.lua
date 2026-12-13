--- 0.0.4: loading control and extra networks now need research. Players who already researched UTL
--- should not lose anything with the update: for every force with "Unified Train Logistics" the
--- new technologies are unlocked as well. New saves research them normally.
--- Runs once per save (before on_configuration_changed).
local NEW = { "utl-loading-control", "utl-networks-1", "utl-networks-2", "utl-networks-3" }

for _, force in pairs(game.forces) do
  local base = force.technologies["utl-train-logistics"]
  if base and base.researched then
    for _, name in ipairs(NEW) do
      local tech = force.technologies[name]
      if tech and not tech.researched then tech.researched = true end
    end
  end
end
