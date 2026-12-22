--- Train rebuilt: wagons coupled or uncoupled. UTL never couples itself – another mod does that and
--- reports it through the interface (begin_train_change / end_train_change) so that the delivery survives
--- the rebuild. Without a report the old train counts as taken apart (trains/init.lua: retire).
local Registry = require("scripts.stations.registry")
local Deliveries = require("scripts.deliveries.deliveries")
local Reservations = require("scripts.deliveries.reservations")
local Depot = require("scripts.trains.depot")
local Schedule = require("scripts.trains.schedule")
local Filters = require("scripts.trains.wagon-filters")
local Pending = require("scripts.trains.pending")
local Rekey = require("scripts.trains.rekey")
local Held = require("scripts.trains.held")
local TeamConfig = require("scripts.core.team-config")
local Jobs = require("scripts.trains.jobs")

local TrainChange = {}

--- Throw away all UTL entries of the old train ID; a delivery is aborted ("rebuilt").
--- Returns true if a delivery was aborted.
function TrainChange.retire(old)
  local trains = storage.trains
  Filters.reset(old) -- the wagons now belong to another train ID
  Depot.remove(old)
  trains.service[old] = nil
  trains.visiting[old] = nil
  trains.cargo_waiting[old] = nil
  trains.home[old] = nil
  trains.waiting_at[old] = nil
  trains.held[old] = nil
  if trains.transfer then trains.transfer[old] = nil end
  Pending.release(old) -- reserved trips of the old train ID
  local job_id = storage.jobs.by_train[old]
  local job = job_id and storage.jobs.active[job_id]
  if job then Jobs.finish(job, true, "rebuilt") end
  local delivery = Deliveries.of_train(old)
  if delivery then
    Deliveries.cancel(delivery, "rebuilt")
    return true, delivery.id
  end
  return false
end

--- Rebuild starts: `ids` = train ID or list of the train IDs that are about to disappear. The own
--- schedule is saved: if the new train ends up without a schedule, it gets it back.
function TrainChange.begin(ids)
  if type(ids) ~= "table" then ids = { ids } end
  local saved = storage.trains.change_records
  for _, id in pairs(ids) do
    if type(id) == "number" then
      Rekey.start(id)
      local train = game.train_manager.get_train_by_id(id)
      local schedule = train and train.get_schedule()
      if schedule then
        local own = {}
        for _, record in pairs(schedule.get_records() or {}) do
          if not record.temporary then own[#own + 1] = record end
        end
        saved[id] = { group = schedule.group, records = own }
      end
    end
  end
end

--- New train without any schedule: give back the saved own schedule (group or stops).
local function restore_own(train, old_ids)
  local saved = storage.trains.change_records
  local schedule = train.get_schedule()
  for _, old in pairs(old_ids) do
    local entry = saved[old]
    saved[old] = nil
    if entry and schedule and (schedule.get_record_count() or 0) == 0 and not schedule.group then
      if entry.group and entry.group ~= "" then
        schedule.group = entry.group
      elseif entry.records[1] then
        schedule.set_records(entry.records)
      end
    end
  end
end

local function timeouts_of(train)
  local force = train.front_stock and train.front_stock.force
  return { load = TeamConfig.get(force, "load_timeout"), unload = TeamConfig.get(force, "unload_timeout"),
    mode = TeamConfig.get(force, "timeout_mode") }
end

local function stop_of(unit)
  local station = unit and Registry.get(unit)
  local stop = station and station.stop
  return stop and stop.valid and stop or nil
end

--- Is the next stop of the delivery still in the schedule? Depending on the mod only one part
--- keeps the temporary stops when coupling. If they are missing, UTL sets the remaining stops again (without
--- stops that an add-on had inserted and without a space elevator).
local function restore(delivery)
  local train = delivery.train
  if delivery.via or not (train and train.valid) then return end
  local loading = delivery.state == "to_provider" or delivery.state == "loading"
  local target = stop_of(loading and Reservations.pickup_unit(delivery) or delivery.requester)
  local requester = stop_of(delivery.requester)
  if not (target and requester) then return end
  local schedule = train.get_schedule()
  if not schedule then return end
  local records = schedule.get_records() or {}
  for i, record in ipairs(records) do
    if record.temporary and record.station == target.backer_name then
      -- Stops still there: if the schedule points somewhere else after the rebuild (no stop, own stop),
      -- send it to the stop of the delivery again (with the rail waypoint in front of it).
      local current = schedule.current
      if not (current and records[current] and records[current].temporary) then
        local before = records[i - 1]
        schedule.go_to_station((before and before.temporary and before.rail) and i - 1 or i)
      end
      return
    end
  end
  local timeouts = timeouts_of(train)
  local legs = {}
  if loading then
    local first = delivery.second and delivery.leg ~= 2
    legs[#legs + 1] = { stop = target,
      wait = Schedule.loading_wait(first and Reservations.first_share(delivery) or delivery.manifest, timeouts) }
    local second = first and stop_of(delivery.second.unit)
    if second then legs[#legs + 1] = { stop = second, wait = Schedule.loading_wait(delivery.manifest, timeouts) } end
  end
  legs[#legs + 1] = { stop = requester, wait = Schedule.unloading_wait(timeouts) }
  Schedule.clear(train)
  Schedule.send_legs(train, legs)
  delivery.extra_stops = nil
end

--- Rebuild finished: the entries of the old train IDs `old_ids` move to `train`. If several
--- old trains had a delivery, `train` keeps the first, the others are aborted. A part that should
--- not continue is forgotten with `forget`. Returns true on success.
function TrainChange.finish(old_ids, train)
  if type(old_ids) ~= "table" then old_ids = { old_ids } end
  if not (train and train.valid) then
    for _, old in pairs(old_ids) do TrainChange.retire(old) end
    return false
  end
  restore_own(train, old_ids)
  local kept = Deliveries.of_train(train.id)
  for _, old in pairs(old_ids) do
    if type(old) == "number" and old ~= train.id then
      local delivery = Deliveries.of_train(old)
      if delivery and kept then
        TrainChange.retire(old)
      else
        Rekey.move(old, train)
        kept = kept or delivery
      end
    elseif storage.trains.transfer then
      storage.trains.transfer[old] = nil
    end
  end
  if kept then
    restore(kept)
  elseif not Held.is(train.id) and train.state == defines.train_state.wait_station and train.station then
    -- rebuilt in the depot: park again (measures the cargo space again)
    local unit = storage.stations.by_stop[train.station.unit_number]
    local station = unit and Registry.get(unit)
    if station then
      Depot.remove(train.id)
      Depot.arrive(train, train.station, station)
    end
  end
  return true
end

--- Forget a train (old or current ID) for UTL, e.g. the uncoupled part that should not
--- continue. A delivery on it is aborted.
function TrainChange.forget(train_id)
  return (TrainChange.retire(train_id))
end

return TrainChange
