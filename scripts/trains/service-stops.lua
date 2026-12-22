--- Service stations (fuel station, cleanup): maintain the sets and find the suitable one.
--- Suitable = role, same network, same surface, train length in the range of the station;
--- among the suitable ones a single path search picks the nearest reachable one.
local Registry = require("scripts.stations.registry")
local Networks = require("scripts.stations.networks")
local Pending = require("scripts.trains.pending")
local Capacity = require("scripts.trains.capacity")
local Reach = require("scripts.dispatcher.reach")
local Log = require("scripts.lib.log")

local ServiceStops = {}

local ROLES = { "fuel", "cleanup" }
local MAX_CANDIDATES = 20 -- stations per path search
local PATH_STEPS = 20000

local function set_of(role)
  return storage.service_stations[role]
end

--- Adjust the sets after a role change, copying etc. Returns the roles that were added.
function ServiceStops.update_station(station)
  local added = {}
  for _, role in ipairs(ROLES) do
    local set = set_of(role)
    local has = station.config.roles[role] or nil
    if has and not set[station.unit] then added[#added + 1] = role end
    set[station.unit] = has
  end
  return added
end

function ServiceStops.forget_station(unit)
  for _, role in ipairs(ROLES) do set_of(role)[unit] = nil end
end

local function length_ok(cfg, length)
  return (cfg.min_train_length <= 0 or length >= cfg.min_train_length)
    and (cfg.max_train_length <= 0 or length <= cfg.max_train_length)
end

--- Is there any station with this role for this train at all (free or not)? `front` = locomotive:
--- only stations on the same surface and of the same team count – otherwise a fuel station on
--- Nauvis would also count for Vulcanus, and the train there would wait forever for a trip that never comes.
function ServiceStops.exists(network, role, front)
  local surface = front and front.surface_index
  local force = front and front.force_index
  for unit in pairs(set_of(role)) do
    local station = Registry.get(unit)
    local stop = station and station.stop
    if station and station.config.roles[role] and stop and stop.valid
      and (surface == nil or stop.surface_index == surface)
      and (force == nil or stop.force_index == force)
      and Networks.related(Networks.place_of(stop), station.config.network, network) then
      return true
    end
  end
  return false
end

--- Like `exists`, but only stations that the train can also reach from `from_stop` (depot or train stop it is
--- standing at) – occupied or not. Uses the reachability cache (reach.lua), so the path search
--- runs only once per depot name and station. Example: with Cargo Ships, ports and
--- train stops are in the same network – no train can reach a port fuel station.
function ServiceStops.reachable(train, from_stop, network, role)
  local front = train.front_stock
  if not (front and from_stop and from_stop.valid) then return false end
  for unit in pairs(set_of(role)) do
    local station = Registry.get(unit)
    local stop = station and station.stop
    if station and station.config.roles[role] and stop and stop.valid
      and stop.surface_index == front.surface_index and stop.force_index == front.force_index
      and Networks.related(Networks.place_of(stop), station.config.network, network)
      and Reach.check(train, from_stop, stop, true) then
      return true
    end
  end
  return false
end

--- All suitable stations with the role `role` for this train: list of { stop, config }.
function ServiceStops.candidates(train, network, role)
  local list = {}
  local front = train.front_stock
  if not front then return list end
  local surface, force = front.surface_index, front.force_index
  local place = Networks.place_of(front)
  local length = #train.carriages
  local set = set_of(role)
  local heading = Pending.counts()
  for unit in pairs(set) do
    local station = Registry.get(unit)
    if not station then
      set[unit] = nil
    else
      local stop, cfg = station.stop, station.config
      -- Respect "max. trains" and the train limit of the stop: UTL goes right in front of it via a rail
      -- waypoint, where the vanilla limit does not apply by itself – otherwise a queue would block the
      -- main line.
      -- without a rail (stop from a blueprint, rail still missing) not a destination: the path search would abort
      if stop and stop.valid and cfg.roles[role] and not stop.connected_rail then
        Log.debug_once("no-rail:" .. stop.unit_number,
          "Train stop " .. Log.stop_name(stop) .. " (" .. role .. ") has no rail: no train is sent there until there is one.")
      elseif stop and stop.valid and cfg.roles[role] and stop.surface_index == surface
        and stop.force_index == force
        and Networks.related(place, cfg.network, network) and length_ok(cfg, length)
        and Capacity.has_room(stop, cfg, heading, nil, Capacity.deliveries_heading(station)) then
        list[#list + 1] = { stop = stop, config = cfg }
      end
    end
  end
  return list
end

--- Nearest reachable station from `candidates` (one path search over at most 20 goals) or nil.
function ServiceStops.nearest(train, candidates)
  local goals = {}
  for i = 1, math.min(#candidates, MAX_CANDIDATES) do goals[i] = { train_stop = candidates[i].stop } end
  if #goals == 0 then return nil end
  local result = game.train_manager.request_train_path({ train = train, goals = goals, steps_limit = PATH_STEPS })
  if not result.found_path then
    Log.debug("Train " .. train.id .. ": none of the " .. #goals .. " matching fuel/cleanup stations can be reached.")
  end
  return result.found_path and candidates[result.goal_index] or nil
end

--- Nearest reachable suitable station with the role `role` ("fuel"/"cleanup") or nil.
function ServiceStops.find(train, network, role)
  local found = ServiceStops.nearest(train, ServiceStops.candidates(train, network, role))
  return found and found.stop or nil
end

return ServiceStops
