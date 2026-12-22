-- 0.0.6: the "place" (surface + team) gets more room – force indexes keep growing with every force
-- that is created, the first version with a factor of 256 would have overflowed at some point.
-- The pools of free trains are now keyed by place **and** network as well, so that other
-- planets and teams do not use up the search budget of the dispatcher.
local OLD = 256
local NEW = 1048576

local player_force = game.forces["player"]
local player_index = player_force and player_force.index or 1

-- Re-key the network links: old versions were either the plain surface index
-- (before 0.0.6) or surface * 256 + team (early 0.0.6 development).
if storage.network_links then
  local moved = {}
  for key, links in pairs(storage.network_links) do
    local surface, force
    if key < 1024 then
      surface, force = key, player_index
    elseif key < NEW then
      surface, force = math.floor(key / OLD), key % OLD
    else
      surface, force = math.floor(key / NEW), key % NEW
    end
    moved[surface * NEW + force] = links
  end
  storage.network_links = moved
end

-- Rebuild the pools of free trains; the entries in by_id know where the train stands.
if storage.trains and storage.trains.by_id then
  local idle = {}
  for id, record in pairs(storage.trains.by_id) do
    local stop = record.stop
    local surface = record.surface_index or (stop and stop.valid and stop.surface_index)
    local force = record.force_index or (stop and stop.valid and stop.force_index) or player_index
    if surface then
      record.surface_index, record.force_index = surface, force
      record.place = surface * NEW + force
      for _, name in ipairs(record.networks or { record.network }) do
        local key = record.place .. "|" .. name
        idle[key] = idle[key] or {}
        idle[key][id] = true
      end
    end
  end
  storage.trains.idle = idle
end

-- Collective warnings "no free train" were keyed by the network name, now by place + network.
if storage.dispatch then storage.dispatch.starving = {} end
