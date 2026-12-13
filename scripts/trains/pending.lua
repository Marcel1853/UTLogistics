--- Reserved trips to train stops: storage.trains.pending[train_id] = { [train stop] = tick }.
--- UTL sends trains via a rail waypoint right in front of the intended train stop (otherwise they would
--- stop elsewhere if several have the same name). For the game such a train goes "to a rail", so
--- the train limit of the stop does not count it – UTL counts it here itself.
local Pending = {}

local function map()
  local trains = storage.trains
  trains.pending = trains.pending or {}
  return trains.pending
end

--- How many trains are on their way to which train stop? { [unit] = count }
function Pending.counts()
  local counts = {}
  for _, units in pairs(map()) do
    for unit in pairs(units) do counts[unit] = (counts[unit] or 0) + 1 end
  end
  return counts
end

--- How many trains are on their way to this one train stop?
function Pending.count(unit)
  local count = 0
  for _, units in pairs(map()) do
    if units[unit] then count = count + 1 end
  end
  return count
end

--- Reserve trip(s). `stops` may have gaps (`pairs`, not `ipairs`).
function Pending.reserve(train_id, stops)
  local units = map()[train_id] or {}
  for _, stop in pairs(stops) do
    if stop and stop.valid then units[stop.unit_number] = game.tick end
  end
  map()[train_id] = next(units) and units or nil
end

--- Release a reservation: one train stop (arrived) or all (depot, abort, manual mode).
function Pending.release(train_id, unit)
  local units = map()[train_id]
  if not units then return end
  if unit then
    units[unit] = nil
    if next(units) == nil then map()[train_id] = nil end
  else
    map()[train_id] = nil
  end
end

--- Safety net: remove reservations whose train no longer exists or that never arrived
--- (destination removed, path gone, train stops elsewhere). Without this a train stop would stay
--- occupied forever. Runs rarely as a heartbeat task.
function Pending.sweep(max_age)
  local now = game.tick
  for train_id, units in pairs(map()) do
    local train = game.train_manager.get_train_by_id(train_id)
    if not (train and train.valid) then
      map()[train_id] = nil
    else
      for unit, tick in pairs(units) do
        if now - tick > max_age then units[unit] = nil end
      end
      if next(units) == nil then map()[train_id] = nil end
    end
  end
end

return Pending
