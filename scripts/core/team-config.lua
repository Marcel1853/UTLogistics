--- Values per team (force): several teams on one server can e.g. have different loading values.
--- If a team value is missing, the map value applies (Config). Can be set in the UTL Manager, tab
--- "Settings" – by the team leaders (teams.lua). If there are no teams (all players in one
--- force), only the map values count.
local Config = require("scripts.core.config")
local Teams = require("scripts.core.teams")

local TeamConfig = {}

--- Team values with the matching map setting (default) – order as in the manager.
TeamConfig.KEYS = {
  { key = "load_timeout", setting = "utl-load-timeout" },
  { key = "unload_timeout", setting = "utl-unload-timeout" },
  { key = "timeout_mode", setting = "utl-timeout-mode" },
}

local function force_index(force)
  if type(force) == "number" then return force end
  return force and force.valid and force.index or nil
end

--- Value for a team: its own value (only if there are teams) or the map value.
function TeamConfig.get(force, key)
  local index = force_index(force)
  local own = index and Teams.active() and storage.team_config[index]
  if own and own[key] ~= nil then return own[key] end
  local cfg = Config.get()
  return cfg and cfg[key]
end

--- Does the team have its own value? (Without teams only the map values count.)
function TeamConfig.is_own(force, key)
  local index = Teams.active() and force_index(force) or nil
  local own = index and storage.team_config[index]
  return own ~= nil and own[key] ~= nil
end

--- Set an own value; nil = back to the map value.
function TeamConfig.set(force, key, value)
  local index = force_index(force)
  if not index then return end
  local own = storage.team_config[index] or {}
  own[key] = value
  storage.team_config[index] = next(own) and own or nil
end

--- Force deleted or merged: drop the values of the old force.
function TeamConfig.forget(index)
  storage.team_config[index] = nil
end

return TeamConfig
