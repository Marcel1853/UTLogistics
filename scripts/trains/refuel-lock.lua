--- Tankstelle mit „Treibstoff anbieten“ (GitHub #22): Am selben Halt tanken Züge, und andere werden beladen. Die
--- Lade-Greifarme unterscheiden das nicht und würden auch einem tankenden Zug Treibstoff in die Wagen legen.
--- Deshalb sperrt UTL dessen Güterwagen, solange er tankt (Sperre ab Slot 1: nichts kommt hinein, Ladung darin bleibt),
--- und stellt bei der Abfahrt den alten Stand wieder her. Aufgerufen aus refuel-target.lua.
local RefuelLock = {}

local CARGO = defines.inventory.cargo_wagon

local function map()
  local trains = storage.trains
  trains.refuel_locked = trains.refuel_locked or {}
  return trains.refuel_locked
end

--- Zug steht zum Tanken an `station`: Wagen sperren (nur, wenn die Station Treibstoff anbietet).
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

--- Sperre zurücknehmen. Wurde sie inzwischen geändert (Spieler, neue Ladefilter), bleibt der neue Stand.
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

--- Sicherheitsnetz (Heartbeat): Zug umgebaut oder zerlegt, ohne abzufahren – die Wagen wieder freigeben.
function RefuelLock.sweep()
  for id, entry in pairs(map()) do
    if not (entry.train.valid and entry.train.id == id) then RefuelLock.clear(id) end
  end
end

return RefuelLock
