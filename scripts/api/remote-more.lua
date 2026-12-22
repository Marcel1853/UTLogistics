--- Further functions of the interface "utl" (since 0.0.10), included in api/remote.lua.
--- Everything returns copies, no tables from storage. Stations and trains via `unit_number` or
--- `train.id`, teams via the name of the force.
local Registry = require("scripts.stations.registry")
local Networks = require("scripts.stations.networks")
local Deliveries = require("scripts.deliveries.deliveries")
local PublicEvents = require("scripts.api.public-events")
local Stuck = require("scripts.deliveries.stuck")
local TrainLog = require("scripts.gui.report.train-log")
local Rights = require("scripts.core.rights")
local util = require("util")

local function force_index(name)
  local force = name and game.forces[name]
  return force and force.index or nil
end

local More = {}

--- IDs of the UTL events: { on_delivery_created, on_delivery_state_changed, on_delivery_completed,
--- on_delivery_canceled, on_train_arrived, on_train_departed, on_train_idle, on_train_rebuilt }
--- (fields see api/public-events.lua). Data as in get_delivery, plus `train` (LuaTrain) and for
--- on_delivery_canceled `reason` ("station-lost", "manual", "rebuilt", "provider-empty", "remote").
function More.get_event_ids()
  return util.table.deepcopy(PublicEvents.ids)
end

--- A running delivery (like an entry from get_deliveries) or nil.
function More.get_delivery(id)
  local delivery = storage.deliveries.active[id]
  if not delivery then return nil end
  local info = PublicEvents.info(delivery)
  info.train = nil -- like get_deliveries: without an entity reference
  return info
end

--- Abort a running delivery: the UTL stops disappear, the train continues with its own
--- schedule (cleanup/refuelling, otherwise to the depot). Returns true if it existed.
function More.cancel_delivery(id)
  local delivery = storage.deliveries.active[id]
  if not delivery then return false end
  Deliveries.cancel(delivery, "remote")
  return true
end

--- What UTL knows about a train, or nil if UTL does not know it:
--- { id, idle (free in the depot), network, depot (name of the home depot), depot_stop (unit),
---   delivery (id), service ("fuel" | "cleanup" | "both" | "relocate" …), stuck_minutes }.
function More.get_train(train_id)
  local trains = storage.trains
  local record = trains.by_id[train_id]
  local home = trains.home[train_id]
  local delivery = Deliveries.of_train(train_id)
  local service = trains.service[train_id]
  if not (record or home or delivery or service or trains.held[train_id]) then return nil end
  local depot_stop = home and home.stop and home.stop.valid and home.stop or nil
  local depot_unit = depot_stop and storage.stations.by_stop[depot_stop.unit_number]
  local depot = depot_unit and Registry.get(depot_unit)
  return {
    id = train_id,
    idle = record ~= nil,
    network = record and record.network or (depot and depot.config.network) or nil,
    depot = home and home.depot or nil,
    depot_stop = depot_stop and depot_stop.unit_number or nil,
    delivery = delivery and delivery.id or nil,
    service = service,
    stuck_minutes = delivery and Stuck.minutes(delivery) or nil,
    held_by = trains.held[train_id], -- mod that is holding it (hold_train)
  }
end

--- Text of /utl-log for a team (name): all trains with a job, cargo, stock and history. nil = team unknown.
function More.get_train_log(force)
  local index = force_index(force)
  return index and (TrainLog.build(index)) or nil
end

--- Free trains in depots: list { id, network, depot, length, surface, force }.
--- `filter` (optional): { surface = index, force = name, network = name }.
function More.get_idle_trains(filter)
  filter = filter or {}
  -- depot of an add-on with its own trains: { role = "mod/name" }
  if filter.role then
    local list = {}
    for id, entry in pairs(storage.trains.addon_idle) do
      local stop = entry.stop
      if entry.role == filter.role and entry.train.valid and stop and stop.valid then
        list[#list + 1] = { id = id, station = entry.station, depot = stop.backer_name, length = #entry.train.carriages,
          surface = stop.surface_index, force = stop.force.name, role = entry.role }
      end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
  end
  local wanted_force = filter.force and force_index(filter.force)
  if filter.force and not wanted_force then return {} end
  local list = {}
  for id, record in pairs(storage.trains.by_id) do
    if (not filter.surface or record.surface_index == filter.surface)
      and (not wanted_force or record.force_index == wanted_force)
      and (not filter.network or record.network == filter.network) then
      local stop = record.stop
      list[#list + 1] = { id = id, network = record.network, depot = stop and stop.valid and stop.backer_name or nil,
        length = record.length, surface = record.surface_index, force = game.forces[record.force_index].name }
    end
  end
  table.sort(list, function(a, b) return a.id < b.id end)
  return list
end

--- UTL stations: list { unit, stop (unit_number of the train stop), stop_name, network, roles,
--- surface, force }. `filter` (optional): { surface = index, force = name, network = name,
--- role = "provider" | "requester" | "depot" | "fuel" | "cleanup" | "storage", addon_role = "mod/name" }.
function More.get_stations(filter)
  filter = filter or {}
  local wanted_force = filter.force and force_index(filter.force)
  if filter.force and not wanted_force then return {} end
  local list = {}
  for unit, station in pairs(storage.stations.by_unit) do
    local stop, cfg = station.stop, station.config
    local entity = stop and stop.valid and stop or station.entity
    if entity and entity.valid
      and (not filter.surface or entity.surface_index == filter.surface)
      and (not wanted_force or entity.force_index == wanted_force)
      and (not filter.network or cfg.network == filter.network)
      and (not filter.role or cfg.roles[filter.role])
      and (not filter.addon_role or cfg.addon_role == filter.addon_role) then
      list[#list + 1] = {
        unit = unit,
        stop = stop and stop.valid and stop.unit_number or nil,
        stop_name = stop and stop.valid and stop.backer_name or nil,
        network = cfg.network,
        roles = util.table.deepcopy(cfg.roles),
        addon_role = cfg.addon_role,
        surface = entity.surface_index,
        force = entity.force.name,
      }
    end
  end
  table.sort(list, function(a, b) return a.unit < b.unit end)
  return list
end

--- Network names that occur on a surface for a team (home networks of the stations and
--- linked networks), sorted. `force` = name, default "player".
function More.get_networks(surface_index, force)
  local index = force_index(force or "player")
  if not index then return {} end
  local place = Networks.place(surface_index, index)
  local set = {}
  for _, station in pairs(storage.stations.by_unit) do
    local stop = station.stop
    if stop and stop.valid and stop.surface_index == surface_index and stop.force_index == index then
      set[station.config.network] = true
      for _, name in ipairs(Networks.related_list(place, station.config.network)) do set[name] = true end
    end
  end
  local list = {}
  for name in pairs(set) do list[#list + 1] = name end
  table.sort(list)
  return list
end

--- Granted rights of a player in the team `force` (name): { pause = true | { [network] = true }, pause_all = true,
--- links = …, team_values = true } – empty if they have none. Managers (admins, leaders) may do everything anyway.
function More.get_rights(force, player_index)
  local index = force_index(force)
  local own = index and Rights.get(index, player_index)
  return own and util.table.deepcopy(own) or {}
end

--- Set a right: `key` = "pause" | "pause_all" | "links" | "team_values"; `value` = nil (take away), true (yes or
--- all networks) or for pause/links a list of network names { "A", "B" }. Returns true on success.
function More.set_rights(force, player_index, key, value)
  local index = force_index(force)
  if not (index and type(player_index) == "number") then return false end
  if type(value) == "table" then
    local set = {}
    for _, name in pairs(value) do if type(name) == "string" then set[name] = true end end
    value = set
  elseif value ~= nil and value ~= true then
    return false
  end
  return Rights.set(index, player_index, key, value)
end

return More
