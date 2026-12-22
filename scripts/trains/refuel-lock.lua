--- Fuel station with "Provide fuel" (GitHub #22): at the same stop some trains refuel and others are loaded. The
--- loading inserters cannot tell them apart and would also put fuel into the wagons of a refuelling train.
--- So UTL locks its cargo wagons while it refuels (bar from slot 1: nothing goes in, cargo inside stays),
--- and restores the old state at departure. Called from refuel-target.lua.
local RefuelLock = {}

local CARGO = defines.inventory.cargo_wagon

local function map()
  local trains = storage.trains
  trains.refuel_locked = trains.refuel_locked or {}
  return trains.refuel_locked
end

--- Train is at `station` for refuelling: lock the wagons (only if the station provides fuel).
function RefuelLock.set(train, station)
  if not station.config.roles.provider or map()[train.id] then return end
  local wagons = {}
  for _, wagon in pairs(train.cargo_wagons) do
    local inventory = wagon.get_inventory(CARGO)
    if inventory and inventory.supports_bar() and inventory.get_bar() > 1 then
      wagons[#wagons + 1] = { wagon = wagon, bar = inventory.get_bar() }
      inventory.set_bar(1)
    end
  end
  if wagons[1] then map()[train.id] = { train = train, wagons = wagons } end
end

--- Remove the lock. If it was changed in the meantime (player, new wagon filters), the new state stays.
function RefuelLock.clear(train_id)
  local entry = map()[train_id]
  if not entry then return end
  map()[train_id] = nil
  for _, w in ipairs(entry.wagons) do
    local inventory = w.wagon.valid and w.wagon.get_inventory(CARGO)
    if inventory and inventory.get_bar() == 1 then
      if w.bar <= #inventory then inventory.set_bar(w.bar) else inventory.set_bar() end
    end
  end
end

--- Safety net (heartbeat): train rebuilt or taken apart without leaving – release the wagons again.
function RefuelLock.sweep()
  for id, entry in pairs(map()) do
    if not (entry.train.valid and entry.train.id == id) then RefuelLock.clear(id) end
  end
end

return RefuelLock
