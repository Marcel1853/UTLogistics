--- Ways to the depot that UTL steers itself: find a free depot place of the same name (with "max.
--- trains" and train limit, see capacity.lua) and send the train there via a rail waypoint in front of it; its
--- depot stop in the schedule then leads it exactly there.
---   * relocate: train is at a train stop of the same name without a depot role or in the wrong team.
---   * send_home: train returns after a trip without a follow-up job. Without this steering the
---     game chooses the depot by name – "max. trains" at the depot would then not apply.
local Schedule = require("scripts.trains.schedule")
local Networks = require("scripts.stations.networks")
local Pending = require("scripts.trains.pending")
local Capacity = require("scripts.trains.capacity")
local Held = require("scripts.trains.held")
local Log = require("scripts.lib.log")

local DepotRoute = {}

local MAX_DEPOT_CANDIDATES = 20
local NO_LIMIT = 4294967295 -- trains_limit with the train limit switched off (highest uint32)
local DEPOT_DEFAULT = 1 -- without "max. trains" and train limit: one train per depot stop

local function length_ok(cfg, length)
  return (cfg.min_train_length <= 0 or length >= cfg.min_train_length)
    and (cfg.max_train_length <= 0 or length <= cfg.max_train_length)
end

--- Nearest reachable depot named `name` with room, or nil. `network` = nil: any network;
--- `exclude` = train stop where the train is standing right now.
local function find_free(train, name, surface, network, exclude)
  local length = #train.carriages
  local front = train.front_stock
  if not front then return nil end
  -- team of the train (not of the train stop: that can belong to another team)
  local force = front.force_index
  local place = Networks.place(surface, force)
  local goals, stops = {}, {}
  -- Trains already on their way to a depot via a waypoint count too: otherwise UTL sends
  -- several to the same free depot and the others queue up in front of it.
  local heading = Pending.counts()
  for _, station in pairs(storage.stations.by_unit) do
    local stop, cfg = station.stop, station.config
    if cfg.roles.depot and stop and stop.valid and not stop.connected_rail then
      Log.debug_once("no-rail:" .. stop.unit_number,
        "Depot " .. Log.stop_name(stop) .. " has no rail: no train is sent there until there is one.")
    elseif cfg.roles.depot and stop and stop.valid and stop ~= exclude and stop.backer_name == name
      and stop.surface_index == surface and stop.force_index == force
      and (network == nil or Networks.related(place, cfg.network, network))
      and length_ok(cfg, length)
      and Capacity.has_room(stop, cfg, heading, DEPOT_DEFAULT) then
      stops[#stops + 1] = stop
      goals[#goals + 1] = { train_stop = stop }
      if #goals >= MAX_DEPOT_CANDIDATES then break end
    end
  end
  if #goals == 0 then
    Log.debug("Train " .. train.id .. ': no free depot "' .. name .. '" with room and a matching length.')
    return nil
  end
  local result = game.train_manager.request_train_path({ train = train, goals = goals, steps_limit = 20000 })
  if not result.found_path then
    Log.debug("Train " .. train.id .. ": none of the " .. #goals .. ' free depots "' .. name .. '" can be reached.')
  end
  return result.found_path and stops[result.goal_index] or nil
end

--- Train is at `current` (same name as a depot, but not one or of another team): move it to a
--- free real depot.
function DepotRoute.relocate(train, current, network, after_service)
  local target = find_free(train, current.backer_name, current.surface_index, network, current)
  if not target then return false end
  if not Schedule.send_waypoint(train, target) then return false end
  Pending.reserve(train.id, { target })
  storage.trains.service[train.id] = after_service and "relocate-serviced" or "relocate"
  return true
end

--- Does one of the depots named `name` (same surface, same team) have a Factorio train limit?
local function vanilla_limited(name, surface, force)
  for _, station in pairs(storage.stations.by_unit) do
    local stop = station.stop
    if station.config.roles.depot and stop and stop.valid and stop.backer_name == name
      and stop.surface_index == surface and stop.force_index == force
      and stop.trains_limit and stop.trains_limit < NO_LIMIT then
      return true
    end
  end
  return false
end

--- Train has just left without a follow-up job: steer it to a depot of its name with room.
--- If the depots have a Factorio train limit, it goes by name and the game chooses the depot (GitHub #9): the train
--- limit does not see trains on a UTL waypoint; if UTL sent trains by waypoint here and the game sent others by name,
--- too many would end up at one depot and the surplus train would stop on the line with "destination full". By name
--- the game counts all of them and lets a train wait at its last station while the depot is full.
--- Only if its next stop really is this depot (no interrupt, no further
--- service station in between). If there is no room, it follows its schedule.
function DepotRoute.send_home(train)
  if not train.valid or Held.is(train.id) then return false end
  local home = storage.trains.home[train.id]
  if not (home and home.stop and home.stop.valid) then return false end
  local schedule = train.get_schedule()
  local current = schedule and schedule.current
  local record = current and schedule.get_record({ schedule_index = current })
  if not (record and record.station == home.depot and not record.temporary) then return false end
  local front = train.front_stock
  if front and vanilla_limited(home.depot, home.stop.surface_index, front.force_index) then return false end
  local unit = storage.stations.by_stop[home.stop.unit_number]
  local station = unit and storage.stations.by_unit[unit]
  local network = station and station.config.network or nil
  local target = find_free(train, home.depot, home.stop.surface_index, network, nil)
  if not target then return false end
  if not Schedule.waypoint_before(train, target, current) then return false end
  Pending.reserve(train.id, { target })
  return true
end

return DepotRoute
