--- New train ID for the same train (space elevator of Space Exploration: a new train is created on
--- the other surface; add-ons that couple or uncouple wagons: trains/train-change.lua). All
--- UTL entries move to the new ID instead of aborting the delivery as with a rebuild.
--- Without a matching mod this is never called.
local Depot = require("scripts.trains.depot")
local Filters = require("scripts.trains.wagon-filters")
local Held = require("scripts.trains.held")

local Rekey = {}

local function move(tbl, old, new)
  local value = tbl and tbl[old]
  if value ~= nil then
    tbl[old] = nil
    tbl[new] = value
  end
  return value
end

--- Is this train (old ID) going through an elevator right now? Then on_train_created must not abort anything.
function Rekey.in_transfer(train_id)
  local transfer = storage.trains.transfer
  return transfer ~= nil and transfer[train_id] ~= nil
end

--- Must UTL leave this train (old ID) alone during a rebuild or in manual mode? Yes, if it is
--- being transferred (elevator, rebuild by an add-on) or another mod is holding it.
function Rekey.protected(train_id)
  return Rekey.in_transfer(train_id) or Held.is(train_id)
end

function Rekey.start(train_id)
  local trains = storage.trains
  trains.transfer = trains.transfer or {}
  trains.transfer[train_id] = game.tick
end

--- Forget elevator trips whose end was never reported (train destroyed in the elevator, the other mod
--- only reports the start) – otherwise `in_transfer` would prevent aborting and cleaning up forever.
function Rekey.sweep(max_age)
  local transfer = storage.trains.transfer
  if not transfer then return end
  local saved = storage.trains.change_records
  for id, tick in pairs(transfer) do
    if game.tick - tick > max_age then
      transfer[id] = nil
      saved[id] = nil -- saved schedule (train-change.lua)
    end
  end
end

--- Move `old_id` → `train` (finished new train).
function Rekey.move(old_id, train)
  local trains, deliveries = storage.trains, storage.deliveries
  if trains.transfer then trains.transfer[old_id] = nil end
  if not (train and train.valid) or train.id == old_id then return end
  local new_id = train.id
  Depot.remove(old_id) -- a train in the depot pool does not go through an elevator; just to be safe
  local home = move(trains.home, old_id, new_id)
  if home then home.train = train end
  move(trains.service, old_id, new_id)
  move(trains.visiting, old_id, new_id)
  local waiting = move(trains.cargo_waiting, old_id, new_id)
  if waiting then waiting.train = train end
  move(trains.pending, old_id, new_id)
  move(trains.waiting_at, old_id, new_id)
  move(trains.own_records, old_id, new_id) -- which schedule records are from UTL (own-records.lua)
  move(trains.held, old_id, new_id)
  local filtered = move(trains.filtered, old_id, new_id)
  Filters.rehome(filtered, train)
  local id = move(deliveries.by_train, old_id, new_id)
  local delivery = id and deliveries.active[id]
  if delivery then
    delivery.train_id = new_id
    delivery.train = train
    if delivery.filters and delivery.filters ~= filtered then Filters.rehome(delivery.filters, train) end
  end
  for _, at in pairs(deliveries.at_station) do
    if at.id == old_id then at.id = new_id end
  end
  -- job of an add-on (trains/jobs.lua)
  local jobs = storage.jobs
  local job_id = jobs and move(jobs.by_train, old_id, new_id)
  local job = job_id and jobs.active[job_id]
  if job then
    job.train_id = new_id
    job.train = train
  end
  move(trains.addon_idle, old_id, new_id)
  local stats = storage.statistics
  move(stats and stats.trains, old_id, new_id)
end

return Rekey
