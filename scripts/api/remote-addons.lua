--- Interface "utl" for add-ons (since the API beta), included in api/remote.lua: rebuild trains,
--- hold them, insert stops into deliveries, trains at a station. UTL never couples itself and
--- plans nothing for the add-on – it only carries out schedules and reports what happens.
--- Return values are copies; trains via `train.id`, stations via the `unit_number` of the combinator.
local Deliveries = require("scripts.deliveries.deliveries")
local ExtraStops = require("scripts.deliveries.extra-stops")
local Registry = require("scripts.stations.registry")
local Depot = require("scripts.trains.depot")
local Held = require("scripts.trains.held")
local TrainChange = require("scripts.trains.train-change")
local Jobs = require("scripts.trains.jobs")
local AddonRegistry = require("scripts.api.addons")
local CreateDelivery = require("scripts.api.create-delivery")
local AddonSignals = require("scripts.readout.addon-signals")
local Networks = require("scripts.stations.networks")
local Roles = require("scripts.stations.roles")
local util = require("util")

-- Version of the interface: goes up when functions or events are added.
-- 1: first public version (API beta 1, 2026-10-10) · 2: get_rights/set_rights ("Rights" tab, 2026-12-10)
local API_VERSION = 2

local Addons = {}

local function train_by_id(id)
  return type(id) == "number" and game.train_manager.get_train_by_id(id) or nil
end

--- Version of the interface (number). Add-ons use it to check whether a function exists yet.
function Addons.api_version()
  return API_VERSION
end

--- Rebuild starts (coupling or uncoupling wagons): `ids` = train ID or list of the IDs that are about to
--- disappear. Until end_train_change UTL does not abort their deliveries.
function Addons.begin_train_change(ids)
  TrainChange.begin(ids)
  return true
end

--- Rebuild finished: the entries (delivery, depot, held …) of the old IDs move to `train`
--- (LuaTrain). If the UTL stops are missing from the schedule afterwards, UTL sets them again.
function Addons.end_train_change(old_ids, train)
  return TrainChange.finish(old_ids, train)
end

--- Forget a train for UTL (e.g. uncoupled part). A delivery on it is aborted.
function Addons.forget_train(train_id)
  return TrainChange.forget(train_id)
end

--- Hold a train: UTL does not send it anywhere, gives it no follow-up job, does not put it into the
--- depot pool and aborts nothing (not even in manual mode). A running delivery stays and
--- continues after release_train. Returns false if another mod is already holding it.
function Addons.hold_train(train_id, mod)
  if type(mod) ~= "string" or not train_by_id(train_id) then return false end
  local owner = Held.belongs_to(train_id) -- held or in the depot of another add-on
  if owner and owner ~= mod then return false end
  storage.trains.held[train_id] = mod
  Depot.remove(train_id)
  storage.trains.cargo_waiting[train_id] = nil
  return true
end

--- Release a train again. If it is in a depot without a delivery, it is free again right away;
--- otherwise it continues with its schedule.
function Addons.release_train(train_id)
  if not Held.is(train_id) then return false end
  storage.trains.held[train_id] = nil
  local train = train_by_id(train_id)
  if train and not Deliveries.of_train(train_id) and train.state == defines.train_state.wait_station and train.station then
    local unit = storage.stations.by_stop[train.station.unit_number]
    local station = unit and Registry.get(unit)
    if station then Depot.arrive(train, train.station, station) end
  end
  return true
end

--- Name of the mod that holds the train, otherwise nil.
function Addons.is_held(train_id)
  return Held.owner(train_id)
end

--- Insert a stop into a running delivery. `spec`:
---   where = "before_provider" | "after_provider" (default) | "after_requester"
---   station = UTL station (unit) or stop = train stop (LuaEntity/unit_number) or
---   rail = rail (LuaEntity) + rail_direction
---   wait = wait conditions (as in LuaSchedule; empty = pass through)
--- Returns true or false and a reason.
function Addons.add_delivery_stop(delivery_id, spec)
  return ExtraStops.add(storage.deliveries.active[delivery_id], spec)
end

--- Trains at a UTL station: { here = { train IDs waiting there }, coming = { train IDs with a
--- delivery that goes there next } }. nil if the station does not exist.
function Addons.get_trains_at_station(unit)
  local station = Registry.get(unit)
  if not station then return nil end
  local here, coming = {}, {}
  for id, at in pairs(storage.trains.waiting_at) do
    if at == unit then here[#here + 1] = id end
  end
  for _, delivery in pairs(storage.deliveries.active) do
    local state = delivery.state
    local target = nil
    if state == "to_provider" then
      target = (delivery.leg == 2 and delivery.second) and delivery.second.unit or delivery.provider
    elseif state == "to_requester" then
      target = delivery.requester
    end
    if target == unit then coming[#coming + 1] = delivery.train_id end
  end
  table.sort(here)
  table.sort(coming)
  return { here = here, coming = coming }
end

-- ── Own roles, windows, manager ──────────────────────────────────────────────────────────────

--- Own role for stations: { mod, name, caption, tooltip, base, own_trains }.
---   base nil = role of its own, UTL dispatches nothing there (only events); otherwise the
---   station behaves for the dispatcher like "provider" | "requester" | "provider_requester" | "depot" |
---   "fuel" | "cleanup" | "storage". own_trains = true (only with base "depot"): trains there belong to the
---   add-on, UTL never takes them (free: get_idle_trains{ role = "mod/name" }, event on_train_idle).
--- Call it in on_init and on_configuration_changed. Returns true or false and a reason.
function Addons.register_role(spec)
  return AddonRegistry.register_role(spec)
end

--- Set a station to an add-on role ("mod/name") or back to "no task" with nil.
function Addons.set_station_role(unit, key)
  local station = Registry.get(unit)
  if not station then return false end
  local role = key and AddonRegistry.role(key)
  if key and not role then return false end
  Roles.apply_addon(station.config, role)
  Registry.config_changed(station)
  return true
end

--- Section in the station window: { mod, interface, build }. UTL calls
--- remote.call(interface, build, flow, station_unit, player_index) with an empty flow; if it stays
--- empty, it disappears again. The add-on handles its own GUI events itself.
function Addons.register_gui_section(spec)
  return AddonRegistry.register_section(spec)
end

--- Tab in the UTL Manager: { mod, interface, build, caption }. When the tab is selected (or ⟲),
--- UTL calls remote.call(interface, build, flow, player_index) with the emptied content.
function Addons.register_manager_tab(spec)
  return AddonRegistry.register_tab(spec)
end

--- Have a say in choosing the train: { mod, interface, filter }. Only if the provider or requester of a
--- trip has an add-on role, UTL calls once per dispatch
--- remote.call(interface, filter, train_ids, { provider, requester, key, provider_role, requester_role });
--- return value = allowed train IDs in the preferred order (nil = all, unchanged).
function Addons.register_train_filter(spec)
  return AddonRegistry.register_filter(spec)
end

--- Measure the cargo space of a free train again (e.g. after the add-on has rebuilt it in the depot
--- without the train ID changing). Returns true if UTL knows the train as free.
function Addons.remeasure_train(train_id)
  local record = Depot.get(train_id)
  if not (record and record.train.valid) then return false end
  record.slots, record.wagons, record.fluid = Depot.measure(record.train)
  record.length = #record.train.carriages
  return true
end

-- ── Signals for network combinators ────────────────────────────────────────────────────────

--- Place (surface + team) of a network.
local function place_of(surface_index, force_name)
  local force = game.forces[force_name or "player"]
  if not (force and game.get_surface(surface_index)) then return nil end
  return Networks.place(surface_index, force.index)
end

--- Additional signals for all network combinators of a network: `signals` = list { signal = SignalID,
--- count = number } or nil to delete. Applies per mod (several add-ons add up). Returns true/false.
function Addons.set_network_signals(surface_index, force_name, network, mod, signals)
  local place = place_of(surface_index, force_name)
  if not (place and type(network) == "string" and type(mod) == "string") then return false end
  local values = nil
  if type(signals) == "table" then
    values = {}
    for _, s in ipairs(signals) do
      local signal = s.signal
      if type(signal) == "table" and type(signal.name) == "string" and type(s.count) == "number" then
        local key = (signal.type or "item") .. "|" .. signal.name .. "|" .. (signal.quality or "normal")
        values[key] = (values[key] or 0) + math.floor(s.count)
      end
    end
  end
  AddonSignals.set(place, network, mod, values)
  return true
end

--- Additional signals of a network, per mod: { [mod] = { [key] = amount } } (copy) or nil.
function Addons.get_network_signals(surface_index, force_name, network)
  local place = place_of(surface_index, force_name)
  local by_net = place and AddonSignals.get(place, network)
  return by_net and util.table.deepcopy(by_net) or nil
end

-- ── Data per station ────────────────────────────────────────────────────────────────────────

--- Own value at a station (travels along in blueprints and when copying settings).
--- `value` = number, text, boolean, table of these or nil (delete).
function Addons.set_station_data(unit, mod, key, value)
  local station = Registry.get(unit)
  if not (station and type(mod) == "string" and key ~= nil) then return false end
  local cfg = station.config
  cfg.ext = cfg.ext or {}
  local data = cfg.ext[mod] or {}
  data[key] = util.table.deepcopy(value)
  cfg.ext[mod] = next(data) and data or nil
  if not next(cfg.ext) then cfg.ext = nil end
  return true
end

--- All values of a mod at a station (copy) or nil.
function Addons.get_station_data(unit, mod)
  local station = Registry.get(unit)
  local ext = station and station.config.ext
  return ext and ext[mod] and util.table.deepcopy(ext[mod]) or nil
end

-- ── Jobs ────────────────────────────────────────────────────────────────────────────────────

--- Send a train through own stops: stops = { { station = unit | stop = train stop | rail +
--- rail_direction, wait = wait conditions }, … }. The train is held for that time; at the end
--- on_job_finished is raised and it continues with its schedule. Returns the job ID or nil + reason.
function Addons.send_job(train_id, mod, stops)
  return Jobs.send(train_id, mod, stops)
end

function Addons.cancel_job(id)
  local job = Jobs.get(id)
  if not job then return false end
  Jobs.cancel(job, "remote")
  return true
end

--- { id, mod, train_id, stops, started } or nil.
function Addons.get_job(id)
  local job = Jobs.get(id)
  return job and Jobs.info(job) or nil
end

--- Start a normal UTL delivery: { provider = unit, requester = unit, type, name, quality, amount,
--- train = train ID (optional, otherwise the nearest free one) }. Returns the delivery ID or nil + reason.
function Addons.create_delivery(spec)
  return CreateDelivery.create(spec)
end

return Addons
