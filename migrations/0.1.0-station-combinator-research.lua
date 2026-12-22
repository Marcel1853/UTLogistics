--- 0.1.0: the station combinator has a technology of its own, before "Unified Train Logistics". Every force that has
--- already researched UTL gets it as well, so nobody loses the combinator.
--- Runs once per save (before on_configuration_changed).
for _, force in pairs(game.forces) do
  local base = force.technologies["utl-train-logistics"]
  local combinator = force.technologies["utl-station-combinator"]
  if base and base.researched and combinator and not combinator.researched then combinator.researched = true end
end
