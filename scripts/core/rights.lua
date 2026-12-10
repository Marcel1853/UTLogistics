--- Rechte für Mitspieler (Manager-Reiter „Rechte“, Plan docs/pläne/2026-12-10_rechte-reiter.md).
---
---   * Verwalter dürfen alles: Admins immer, Team-Leiter (teams.lua), wenn es Teams gibt.
---   * Verwalter teilen anderen Mitgliedern ihres Teams zusätzliche Rechte zu (Admins für jedes Team).
---     Rechte erlauben nur zusätzlich – ohne Zuteilung dürfen nur Verwalter.
---   * Netzbezogene Rechte (pause, links) gelten für alle Netze (true) oder für bestimmte ({ [netz] = true }).
---
--- Speicher: storage.rights = { [force_index] = { [player_index] = { [recht] = true | { [netz] = true } } } }
local Teams = require("scripts.core.teams")

local Rights = {}

--- Reihenfolge wie im Reiter; `network` = gilt je Netz.
Rights.LIST = {
  { key = "pause", network = true },  -- Netz pausieren/fortsetzen
  { key = "pause_all" },              -- „Alle Lieferungen pausieren“ (Shortcut)
  { key = "links", network = true },  -- Netze verbinden/trennen
  { key = "team_values" },            -- Team-Werte im Reiter Einstellungen
}
local NETWORK = {}
for _, entry in ipairs(Rights.LIST) do NETWORK[entry.key] = entry.network or false end

local function data()
  storage.rights = storage.rights or {}
  return storage.rights
end

--- Verwalter: Admin oder (mit Teams) Team-Leiter.
function Rights.is_manager(player)
  if not (player and player.valid) then return false end
  if player.admin then return true end
  return Teams.active() and Teams.is_leader(player) or false
end

--- Darf `by` die Rechte im Team `force_index` verteilen? Admins überall, Leiter im eigenen Team.
function Rights.can_manage(by, force_index)
  if not (by and by.valid) then return false end
  if by.admin then return true end
  return Teams.active() and by.force_index == force_index and Teams.is_leader(by) or false
end

--- Zugeteilte Rechte eines Spielers (Kopie nicht nötig: nur lesen) oder nil.
function Rights.get(force_index, player_index)
  local team = data()[force_index]
  return team and team[player_index] or nil
end

--- Darf `player` das Recht `key` (für das Netz `network`, falls netzbezogen)?
function Rights.may(player, key, network)
  if Rights.is_manager(player) then return true end
  local own = Rights.get(player.force_index, player.index)
  local value = own and own[key]
  if value == true then return true end
  return type(value) == "table" and network ~= nil and value[network] == true
end

--- Recht setzen: `value` = nil (keins), true (alle Netze bzw. ja) oder { [netz] = true } (nur netzbezogen).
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

--- Einzelnes Netz in einem netzbezogenen Recht an- oder abhaken.
function Rights.set_network(force_index, player_index, key, network, on)
  if not NETWORK[key] then return false end
  local own = Rights.get(force_index, player_index)
  local value = own and own[key]
  local list = {}
  if type(value) == "table" then for name in pairs(value) do list[name] = true end end
  list[network] = on or nil
  return Rights.set(force_index, player_index, key, list)
end

--- Spieler verlässt ein Team oder das Spiel: seine Rechte dort verfallen.
function Rights.forget_player(player_index, force_index)
  local all = data()
  for index, team in pairs(all) do
    if force_index == nil or index == force_index then
      team[player_index] = nil
      if next(team) == nil then all[index] = nil end
    end
  end
end

--- Team aufgelöst (Forces zusammengelegt): alle Rechte dieses Teams verwerfen.
function Rights.forget_force(force_index)
  data()[force_index] = nil
end

return Rights
