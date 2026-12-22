--- Which temporary schedule records did UTL write itself? Factorio cannot note on a record who
--- created it. Without this list Schedule.clear would also delete temporary records that
--- another mod (add-on) has set itself. storage.trains.own_records[train_id] = { [key] = count }.
--- Key: station name or "rail|x,y|direction".
local OwnRecords = {}

local function key_of(record)
  if record.station then return "station|" .. record.station end
  local rail = record.rail
  if rail and rail.valid then
    return "rail|" .. rail.position.x .. "," .. rail.position.y .. "|" .. tostring(record.rail_direction)
  end
  return nil
end

local function list()
  local trains = storage.trains
  trains.own_records = trains.own_records or {}
  return trains.own_records
end

--- Write a temporary record and remember it as a UTL record. `record` as in LuaSchedule.add_record.
function OwnRecords.add(schedule, record)
  local owner = schedule.owner
  if owner and owner.valid and owner.object_name == "LuaTrain" then OwnRecords.prune(owner) end
  schedule.add_record(record)
  local key = key_of(record)
  if not (owner and owner.valid and owner.object_name == "LuaTrain" and key) then return end
  local own = list()[owner.id] or {}
  own[key] = (own[key] or 0) + 1
  list()[owner.id] = own
end

--- Is this record (still) one of UTL's? Counts it off in the process.
local function take(own, record)
  local key = key_of(record)
  if not key then return false end
  local n = own[key]
  if not n or n <= 0 then return false end
  own[key] = n > 1 and n - 1 or nil
  return true
end

--- Remove all temporary UTL records; records of other mods and of interrupts stay.
--- Trains without a list (delivery from a save before the API beta) clear all temporary ones.
function OwnRecords.clear(train)
  if not train.valid then return end
  local schedule = train.get_schedule()
  local records = schedule and schedule.get_records()
  if not records then return end
  local own = list()[train.id]
  -- without a list: only clear everything for a delivery/service trip from an older save –
  -- a train in which UTL never entered anything is not touched
  if own == nil and not (storage.deliveries.by_train[train.id] or storage.trains.service[train.id]) then own = {} end
  for i = #records, 1, -1 do
    local record = records[i]
    if record.temporary and not record.created_by_interrupt and (own == nil or take(own, record)) then
      schedule.remove_record({ schedule_index = i })
    end
  end
  list()[train.id] = {} -- empty instead of nil: from now on only delete own records
end

--- Shorten the list to the records still in the schedule (completed ones disappear by themselves).
function OwnRecords.prune(train)
  local own = train.valid and list()[train.id]
  if not own then return end
  local present = {}
  for _, record in pairs(train.get_schedule().get_records() or {}) do
    local key = record.temporary and key_of(record)
    if key then present[key] = (present[key] or 0) + 1 end
  end
  for key, n in pairs(own) do
    local p = present[key] or 0
    own[key] = p > 0 and math.min(n, p) or nil
  end
end

--- A train stop was renamed: keep recognising the records that point to it.
function OwnRecords.rename(train, old, new)
  local own = list()[train.id]
  local n = own and own["station|" .. old]
  if not n then return end
  own["station|" .. old] = nil
  own["station|" .. new] = (own["station|" .. new] or 0) + n
end

return OwnRecords
