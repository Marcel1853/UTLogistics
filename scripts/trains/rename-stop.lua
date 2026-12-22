--- Rename a train stop like a player does in Factorio's window: if no other stop of the force has the old name any more,
--- the schedules of the trains get the new name. A script that only writes `backer_name` would leave the old name there,
--- and the trains would have no path (e.g. to their depot).
local OwnRecords = require("scripts.trains.own-records")

local RenameStop = {}

local function rename_conditions(conditions, old, new)
  local found = false
  for _, condition in pairs(conditions or {}) do
    if condition.station == old then
      condition.station = new
      found = true
    end
  end
  return found
end

--- Records with the old name → new name. Returns true if there were any.
local function rename_records(records, old, new)
  local found = false
  for _, record in pairs(records or {}) do
    if record.station == old then
      record.station = new
      found = true
    end
    if rename_conditions(record.wait_conditions, old, new) then found = true end
  end
  return found
end

--- What has to change at this train: renamed records and interrupts with its current state, nil = nothing.
local function plan(train, old, new)
  local schedule = train.get_schedule()
  if not schedule then return nil end
  local records, interrupts = schedule.get_records() or {}, schedule.get_interrupts() or {}
  local changed = rename_records(records, old, new)
  for _, interrupt in pairs(interrupts) do
    if rename_records(interrupt.targets, old, new) then changed = true end
    if rename_conditions(interrupt.conditions, old, new) then changed = true end
  end
  if not changed then return nil end
  return { train = train, records = records, interrupts = interrupts, current = schedule.current, group = schedule.group }
end

--- Writing `train.schedule` does not disturb the train, not even while it is waiting at the stop. But it removes the
--- interrupts and takes the train out of its group.
local function apply(entry)
  if entry.records[1] then entry.train.schedule = { current = entry.current or 1, records = entry.records } end
  entry.train.get_schedule().set_interrupts(entry.interrupts)
end

local function matches(schedule, entry)
  local records = schedule.get_records() or {}
  if schedule.current ~= entry.current or #records ~= #entry.records then return false end
  for i, record in ipairs(records) do
    if record.station ~= entry.records[i].station or record.temporary ~= entry.records[i].temporary then return false end
  end
  return true
end

--- Back into the group. The first train keeps everything; the others get the records of the group, so their own temporary
--- records (deliveries) and their destination are set again. A waiting train then arrives again one tick later.
local function rejoin(entry)
  local train, schedule = entry.train, entry.train.get_schedule()
  schedule.group = entry.group
  if matches(schedule, entry) then return end
  local manual = train.manual_mode
  local records = schedule.get_records() or {}
  for i = #records, 1, -1 do
    if records[i].temporary then schedule.remove_record({ schedule_index = i }) end
  end
  for i, record in ipairs(entry.records) do
    if record.temporary then
      record.index = { schedule_index = i }
      schedule.add_record(record)
    end
  end
  if entry.current then schedule.go_to_station(entry.current) end
  if manual then train.manual_mode = true end
end

--- Returns false if nothing changes (empty name or the same one).
function RenameStop.rename(stop, name)
  local old = stop.backer_name
  if name:match("^%s*$") or name == old then return false end
  stop.backer_name = name
  if game.train_manager.get_train_stops({ station_name = old, force = stop.force })[1] then return true end
  local entries = {}
  for _, train in pairs(game.train_manager.get_trains({ force = stop.force })) do entries[#entries + 1] = plan(train, old, name) end
  for _, entry in ipairs(entries) do apply(entry) end
  for _, entry in ipairs(entries) do
    if entry.group then rejoin(entry) end
    OwnRecords.rename(entry.train, old, name)
  end
  return true
end

return RenameStop
