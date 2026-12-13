--- Jobs of add-ons (interface send_job): another mod sends a train through a list
--- of stops. UTL writes them into the schedule as temporary stops, holds the train for that time
--- (no dispatcher, no service trip) and reports the end with on_job_finished. Afterwards the
--- train continues with its own schedule (usually to the depot). The planning is done by the add-on.
local Schedule = require("scripts.trains.schedule")
local ExtraStops = require("scripts.deliveries.extra-stops")
local Depot = require("scripts.trains.depot")
local Held = require("scripts.trains.held")
local PublicEvents = require("scripts.api.public-events")
local Log = require("scripts.lib.log")
local Pending = require("scripts.trains.pending")
local Capacity = require("scripts.trains.capacity")
local Registry = require("scripts.stations.registry")

local Jobs = {}

function Jobs.of_train(train_id)
  local id = storage.jobs.by_train[train_id]
  return id and storage.jobs.active[id]
end

function Jobs.get(id)
  return storage.jobs.active[id]
end

--- Public view of a job.
function Jobs.info(job)
  return { id = job.id, mod = job.mod, train_id = job.train_id, stops = job.stops, started = job.started }
end

--- Room for another train at the train stop (train limit, "max. trains" of the UTL station; trains that
--- UTL sends via a waypoint count too – as with deliveries, trains/capacity.lua).
local function has_room(stop, heading)
  local unit = storage.stations.by_stop[stop.unit_number]
  local station = unit and Registry.get(unit)
  return Capacity.has_room(stop, station and station.config or {}, heading)
end

--- Send train `train_id` for `mod` through `stops`. `stops` = list { station = unit | stop =
--- train stop | rail + rail_direction | position, wait = wait conditions, ignore_limit = true,
--- skip_path_check = true (both optional) }. Train stops without room (train limit, "max. trains") and
--- unreachable targets (separate rail networks) cause the job to be rejected. Trains of another add-on
--- (held or free in its depot) stay with it.
--- Returns the job ID or nil and a reason ("unknown-train", "busy", "held-by-other",
--- "owned-by-other", "no-stops", "bad-target"/"station-full"/"unreachable" – plus the number of the
--- stop –, "no-schedule").
function Jobs.send(train_id, mod, stops)
  local train = type(train_id) == "number" and game.train_manager.get_train_by_id(train_id) or nil
  if not train then return nil, "unknown-train" end
  if type(mod) ~= "string" then return nil, "bad-mod" end
  if storage.deliveries.by_train[train_id] or storage.jobs.by_train[train_id] then return nil, "busy" end
  local owner = Held.belongs_to(train_id)
  if owner and owner ~= mod then
    return nil, Held.owner(train_id) and "held-by-other" or "owned-by-other" -- train of another add-on
  end
  if type(stops) ~= "table" or not stops[1] then return nil, "no-stops" end
  local targets, reserve = {}, {}
  local heading = Pending.counts()
  for i, spec in ipairs(stops) do
    local target = type(spec) == "table" and ExtraStops.target_of(spec, train)
    if not target then return nil, "bad-target", i end
    if target.object_name == "LuaEntity" then
      if not spec.ignore_limit and not has_room(target, heading) then return nil, "station-full", i end
      reserve[#reserve + 1] = target
    end
    -- reachable? (separate rail networks) – first stop from the train, further ones from the previous stop
    if not spec.skip_path_check and not ExtraStops.reachable(train, targets[i - 1] and targets[i - 1].target, target) then
      return nil, "unreachable", i
    end
    targets[i] = { target = target, wait = spec.wait }
  end
  local schedule = train.get_schedule()
  if not schedule then return nil, "no-schedule" end
  -- first remove the old UTL stops (e.g. waypoint to the depot), then add those of the job
  Schedule.clear(train)
  local first = (schedule.current or 0) + 1
  local index = first
  for _, t in ipairs(targets) do index = Schedule.insert(schedule, index, t.target, t.wait) end
  schedule.go_to_station(first)
  train.manual_mode = false

  local jobs = storage.jobs
  local id = jobs.next_id
  jobs.next_id = id + 1
  jobs.active[id] = { id = id, mod = mod, train_id = train_id, train = train, stops = #targets, started = game.tick }
  jobs.by_train[train_id] = id
  storage.trains.held[train_id] = mod
  -- reserve: via a waypoint the game does not count the train at the train stop (as with deliveries)
  Pending.release(train_id)
  Pending.reserve(train_id, reserve)
  Depot.remove(train_id)
  storage.trains.service[train_id] = nil
  storage.trains.cargo_waiting[train_id] = nil
  Log.debug("Job " .. id .. ' of "' .. mod .. '": train ' .. train_id .. " via " .. #targets .. " stops.")
  return id
end

--- End a job: release the train, event on_job_finished.
function Jobs.finish(job, canceled, reason)
  local jobs = storage.jobs
  jobs.active[job.id] = nil
  if jobs.by_train[job.train_id] == job.id then jobs.by_train[job.train_id] = nil end
  if Held.owner(job.train_id) == job.mod then storage.trains.held[job.train_id] = nil end
  Pending.release(job.train_id)
  local train = job.train
  Log.debug("Job " .. job.id .. (canceled and (" canceled: " .. tostring(reason)) or " finished") .. ".")
  PublicEvents.raise_data("on_job_finished", { job_id = job.id, mod = job.mod, train = train and train.valid and train or nil,
    train_id = job.train_id, canceled = canceled == true, reason = reason })
end

--- Abort a job: remove the stops, the train continues with its own schedule.
function Jobs.cancel(job, reason)
  if job.train and job.train.valid then Schedule.clear(job.train) end
  Jobs.finish(job, true, reason or "remote")
end

--- After every state change of a train: has the job been completed (no temporary stops left)?
function Jobs.state_changed(train)
  local job = Jobs.of_train(train.id)
  if not job then return end
  if train.state == defines.train_state.wait_station then
    local stop = train.station
    if stop then Pending.release(train.id, stop.unit_number) end -- arrived: now the train limit counts it
    return -- still waiting at a stop
  end
  local schedule = train.get_schedule()
  for _, record in pairs(schedule and schedule.get_records() or {}) do
    if record.temporary and not record.created_by_interrupt then return end
  end
  Jobs.finish(job, false)
end

--- Heartbeat: abort jobs whose train has disappeared.
function Jobs.sweep()
  for _, job in pairs(storage.jobs.active) do
    if not (job.train and job.train.valid) and not (storage.trains.transfer or {})[job.train_id] then
      Jobs.finish(job, true, "train-lost")
    end
  end
end

return Jobs
