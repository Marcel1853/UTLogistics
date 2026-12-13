-- 0.0.33 stored "everything paused" for the whole map (storage.paused_all = true). Since 0.0.34 it is per team:
-- storage.paused_all = { [force_index] = true }. If everything was paused, it stays paused for every team.
if storage.paused_all == true then
  local per_team = {}
  for _, force in pairs(game.forces) do per_team[force.index] = true end
  storage.paused_all = per_team
elseif storage.paused_all ~= nil and type(storage.paused_all) ~= "table" then
  storage.paused_all = nil
end
