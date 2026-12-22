--- Pausing (GitHub #10): a network or a single station gets no new deliveries. Running
--- deliveries are finished, then the trains go to the depot and stay there until it is switched on again –
--- that way a network can be emptied or a station rebuilt in peace.
---   Station:    switch `paused` in the station window (stations/fields.lua).
---   Network:    storage.network_paused["<place>|<network>"] = true (button in the manager, Networks tab).
---   Everything: storage.paused_all[force_index] = true (shortcut) – per team, not for the whole map.
--- Admins, team leaders and whoever they give the right to may pause networks and "everything" (Pause.may,
--- core/rights.lua), so that not every player can stop the trains; a station can be paused by anyone who may use its window.
local Networks = require("scripts.stations.networks")
local Rights = require("scripts.core.rights")

local Pause = {}

--- Pause changed: rewrite all job outputs (signal utl-paused), processed in the heartbeat with a budget.
local function mark_outputs()
  local dirty = storage.deliveries and storage.deliveries.output_dirty
  if not dirty then return end
  for unit in pairs(storage.stations.by_unit) do dirty[unit] = true end
end

local function map()
  storage.network_paused = storage.network_paused or {}
  return storage.network_paused
end

--- May this player pause the network `network` (without `network`: everything)? Managers always, others with the right.
function Pause.may(player, network)
  if not (player and player.valid) then return false end
  return Rights.may(player, network and "pause" or "pause_all", network)
end

--- Has this team paused everything (shortcut)? (0.0.33 stored one value for all: true then applies to every team.)
function Pause.all(force_index)
  local all = storage.paused_all
  if all == true then return true end
  return type(all) == "table" and force_index ~= nil and all[force_index] == true
end

function Pause.set_all(force_index, paused)
  if type(storage.paused_all) ~= "table" then storage.paused_all = {} end
  storage.paused_all[force_index] = paused and true or nil
  mark_outputs()
end

--- Is the network `name` paused at this place (surface + team) – itself or because the team has paused everything?
function Pause.network(place, name)
  local _, force_index = Networks.split_place(place)
  return Pause.all(force_index) or map()[place .. "|" .. name] == true
end

--- Only the network itself (without "everything paused"), for the button in the Networks tab.
function Pause.network_only(place, name)
  return map()[place .. "|" .. name] == true
end

function Pause.set_network(place, name, paused)
  map()[place .. "|" .. name] = paused and true or nil
  mark_outputs()
end

--- Paused – itself or via its network?
function Pause.station(station)
  if station.config.paused then return true end
  local stop = station.stop
  return stop ~= nil and stop.valid and Pause.network(Networks.place_of(stop), station.config.network)
end

return Pause
