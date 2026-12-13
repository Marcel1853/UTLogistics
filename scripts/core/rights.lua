--- Rights for other players (manager tab "Rights", plan dev/plans/2026-12-10_rights-tab.md).
---
---   * Managers may do everything: admins always, team leaders (teams.lua) if there are teams.
---   * Managers grant additional rights to other members of their team (admins for any team).
---     Rights only add permissions – without a grant only managers are allowed.
---   * Network rights (pause, links) apply to all networks (true) or to certain ones ({ [network] = true }).
---
--- Storage: storage.rights = { [force_index] = { [player_index] = { [right] = true | { [network] = true } } } }
local Teams = require("scripts.core.teams")

local Rights = {}

--- Order as in the tab; `network` = applies per network.
Rights.LIST = {
  { key = "pause", network = true },  -- pause/resume a network
  { key = "pause_all" },              -- "Pause all deliveries" (shortcut)
  { key = "links", network = true },  -- link/unlink networks
  { key = "team_values" },            -- team values in the Settings tab
}
local NETWORK = {}
for _, entry in ipairs(Rights.LIST) do NETWORK[entry.key] = entry.network or false end

local function data()
  storage.rights = storage.rights or {}
  return storage.rights
end

--- Manager: admin or (with teams) team leader.
function Rights.is_manager(player)
  if not (player and player.valid) then return false end
  if player.admin then return true end
  return Teams.active() and Teams.is_leader(player) or false
end

--- May `by` grant rights in the team `force_index`? Admins everywhere, leaders in their own team.
function Rights.can_manage(by, force_index)
  if not (by and by.valid) then return false end
  if by.admin then return true end
  return Teams.active() and by.force_index == force_index and Teams.is_leader(by) or false
end

--- Granted rights of a player (no copy needed: read only) or nil.
function Rights.get(force_index, player_index)
  local team = data()[force_index]
  return team and team[player_index] or nil
end

--- Does `player` have the right `key` (for the network `network`, if it is a network right)?
function Rights.may(player, key, network)
  if Rights.is_manager(player) then return true end
  local own = Rights.get(player.force_index, player.index)
  local value = own and own[key]
  if value == true then return true end
  return type(value) == "table" and network ~= nil and value[network] == true
end

--- Set a right: `value` = nil (none), true (all networks or simply yes) or { [network] = true } (network rights only).
function Rights.set(force_index, player_index, key, value)
  if NETWORK[key] == nil then return false end
  if type(value) == "table" and (not NETWORK[key] or next(value) == nil) then value = nil end
  local all = data()
  local team = all[force_index] or {}
  local own = team[player_index] or {}
  own[key] = value
  team[player_index] = next(own) and own or nil
  all[force_index] = next(team) and team or nil
  return true
end

--- Tick or untick a single network in a network right.
function Rights.set_network(force_index, player_index, key, network, on)
  if not NETWORK[key] then return false end
  local own = Rights.get(force_index, player_index)
  local value = own and own[key]
  local list = {}
  if type(value) == "table" then for name in pairs(value) do list[name] = true end end
  list[network] = on or nil
  return Rights.set(force_index, player_index, key, list)
end

--- Player leaves a team or the game: their rights there expire.
function Rights.forget_player(player_index, force_index)
  local all = data()
  for index, team in pairs(all) do
    if force_index == nil or index == force_index then
      team[player_index] = nil
      if next(team) == nil then all[index] = nil end
    end
  end
end

--- Team dissolved (forces merged): drop all rights of this team.
function Rights.forget_force(force_index)
  data()[force_index] = nil
end

return Rights
