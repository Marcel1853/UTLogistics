--- Teams and team leaders for the team values (team-config.lua).
---
---   * "There are teams" as soon as players are spread over at least two forces or a player is in
---     a force of their own (not "player"). Otherwise there are no team values (the map values
---     apply, which an admin changes).
---   * Whoever joins a team first becomes its leader. Leaders may change the team values, make
---     other members leaders or remove leaders – one always remains.
---   * If the last leader leaves the team, the member who has been there longest becomes leader.
---   * Admins are always allowed (also via /utl-admin for any team).
---   * Leaders who were offline for longer than "utl-leader-inactive-days" lose their rights.
---
--- Storage: storage.teams = {
---   order = { [force_index] = { player_index, … } },   -- order of joining
---   leaders = { [force_index] = { [player_index] = true } },
---   active = bool,                                       -- there are teams (see above)
--- }
local Teams = {}

local function data()
  storage.teams = storage.teams or { order = {}, leaders = {}, active = false }
  return storage.teams
end

local function count(set)
  local n = 0
  for _ in pairs(set or {}) do n = n + 1 end
  return n
end

--- Check whether there are teams: players on several forces or in a force of their own.
local function update_active()
  local forces, own = {}, false
  for _, player in pairs(game.players) do
    forces[player.force_index] = true
    own = own or player.force.name ~= "player"
  end
  data().active = own or count(forces) > 1
end

local function remove_from(list, player_index)
  for i = #list, 1, -1 do
    if list[i] == player_index then table.remove(list, i) end
  end
end

--- Player joins a team (added at the end of the order; without a leader they become leader).
local function join(player_index, force_index)
  local d = data()
  local order = d.order[force_index] or {}
  d.order[force_index] = order
  remove_from(order, player_index)
  order[#order + 1] = player_index
  local leaders = d.leaders[force_index] or {}
  d.leaders[force_index] = leaders
  if next(leaders) == nil then leaders[player_index] = true end
end

--- Player leaves a team; if they were the last leader, the longest-serving member takes over.
local function leave(player_index, force_index)
  local d = data()
  local order = d.order[force_index]
  if order then remove_from(order, player_index) end
  local leaders = d.leaders[force_index]
  if leaders then
    leaders[player_index] = nil
    if next(leaders) == nil and order and order[1] then leaders[order[1]] = true end
    if next(leaders) == nil then d.leaders[force_index] = nil end
  end
  if order and #order == 0 then d.order[force_index] = nil end
end

--- Rebuild everything from the current players (save without data, after a mod update).
--- The existing order and leaders are kept as far as the players are still in the team.
function Teams.rebuild()
  local d = data()
  for force_index, order in pairs(d.order) do
    for i = #order, 1, -1 do
      local player = game.get_player(order[i])
      if not (player and player.force_index == force_index) then leave(order[i], force_index) end
    end
  end
  local players = {}
  for _, player in pairs(game.players) do players[#players + 1] = player end
  table.sort(players, function(a, b) return a.index < b.index end)
  for _, player in ipairs(players) do
    local order = d.order[player.force_index]
    local known = false
    for _, index in ipairs(order or {}) do known = known or index == player.index end
    if not known then join(player.index, player.force_index) end
  end
  update_active()
end

--- Are there teams (players on several forces or in a force of their own)?
function Teams.active()
  return data().active == true
end

function Teams.is_leader(player)
  local leaders = data().leaders[player.force_index]
  return leaders ~= nil and leaders[player.index] == true
end

--- May the player change the values of their team?
function Teams.can_edit(player)
  return player.admin or Teams.is_leader(player)
end

--- Leaders and other members of a team (player objects, sorted by joining).
function Teams.members(force_index)
  local d = data()
  local leaders, others = {}, {}
  for _, index in ipairs(d.order[force_index] or {}) do
    local player = game.get_player(index)
    if player then
      local list = (d.leaders[force_index] or {})[index] and leaders or others
      list[#list + 1] = player
    end
  end
  return leaders, others
end

--- Make `target` (player index) a leader; only a leader or admin of the same team.
function Teams.add_leader(by, target_index)
  local target = game.get_player(target_index)
  if not (target and target.force_index == by.force_index and Teams.can_edit(by)) then return false end
  local d = data()
  d.leaders[by.force_index] = d.leaders[by.force_index] or {}
  d.leaders[by.force_index][target_index] = true
  return true
end

--- Take away leader rights (also one's own); the last leader stays.
function Teams.remove_leader(by, target_index)
  local leaders = data().leaders[by.force_index]
  if not (leaders and leaders[target_index] and Teams.can_edit(by)) then return false end
  if count(leaders) <= 1 then return false end
  leaders[target_index] = nil
  return true
end

--- All teams with members: { { index, name }, … } by name (for the admin window).
function Teams.list()
  local list = {}
  for force_index, order in pairs(data().order) do
    local force = game.forces[force_index]
    if force and #order > 0 then list[#list + 1] = { index = force_index, name = force.name } end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  return list
end

--- Admin: make a player in the team `force_index` a leader or take the rights away. If that removes
--- the last leader, the longest-serving other member takes over.
function Teams.admin_set(force_index, player_index, leader)
  local d = data()
  local player = game.get_player(player_index)
  if not (player and player.force_index == force_index) then return false end
  local leaders = d.leaders[force_index] or {}
  d.leaders[force_index] = leaders
  if leader then
    leaders[player_index] = true
    return true
  end
  leaders[player_index] = nil
  if next(leaders) == nil then
    for _, index in ipairs(d.order[force_index] or {}) do
      if index ~= player_index then
        leaders[index] = true
        break
      end
    end
  end
  return true
end

--- Leaders who were offline for too long lose their rights; without a leader the longest-serving
--- member who has not been away too long takes over. Runs rarely (heartbeat task).
function Teams.check_inactive(days)
  if not days or days <= 0 or not storage.teams then return end
  local limit = days * 24 * 60 * 60 * 60 -- days in ticks
  local now = game.tick
  local function away(player)
    return not player.connected and now - player.last_online > limit
  end
  for force_index, leaders in pairs(storage.teams.leaders) do
    local removed = false
    for index in pairs(leaders) do
      local player = game.get_player(index)
      if player and away(player) then
        leaders[index] = nil
        removed = true
      end
    end
    if removed and next(leaders) == nil then
      for _, index in ipairs(storage.teams.order[force_index] or {}) do
        local player = game.get_player(index)
        if player and not away(player) then
          leaders[index] = true
          break
        end
      end
    end
  end
end

-- Events (registered in scripts/gui/manager/init.lua)

function Teams.on_player_created(event)
  local player = game.get_player(event.player_index)
  if player then join(player.index, player.force_index) end
  update_active()
end

function Teams.on_player_changed_force(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  if event.force and event.force.valid then leave(player.index, event.force.index) end
  join(player.index, player.force_index)
  update_active()
end

--- Player returns: if the team has no leader (all leaders away for too long), they take over.
function Teams.on_player_joined(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  local d = data()
  local leaders = d.leaders[player.force_index]
  if leaders == nil or next(leaders) == nil then join(player.index, player.force_index) end
  update_active()
end

function Teams.on_player_removed(event)
  local d = data()
  for force_index in pairs(d.order) do leave(event.player_index, force_index) end
  update_active()
end

function Teams.on_forces_merged(event)
  local d = data()
  local order = d.order[event.source_index] or {}
  d.order[event.source_index], d.leaders[event.source_index] = nil, nil
  local target = event.destination and event.destination.valid and event.destination.index
  if target then
    for _, player_index in ipairs(order) do join(player_index, target) end
  end
  update_active()
end

return Teams
