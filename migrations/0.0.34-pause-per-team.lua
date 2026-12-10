-- 0.0.33 speicherte „alles pausiert“ für die ganze Karte (storage.paused_all = true). Seit 0.0.34 gilt es je Team:
-- storage.paused_all = { [force_index] = true }. War alles pausiert, bleibt es das für jedes Team.
if storage.paused_all == true then
  local per_team = {}
  for _, force in pairs(game.forces) do per_team[force.index] = true end
  storage.paused_all = per_team
elseif storage.paused_all ~= nil and type(storage.paused_all) ~= "table" then
  storage.paused_all = nil
end
