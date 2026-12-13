--- Warnung „Ungleich beladen“ (Kartenwert „utl-uneven-alert“, Standard aus; GitHub #21): Fährt ein Zug beim Anbieter ab
--- und ein Wagen bekam von einer Ware mehr als einen Slot weniger als ein anderer, stimmt an der Station meist etwas
--- nicht – ungleich viele Greifarme je Wagen oder ungleich volle Kisten. Hilfe zum Prüfen der eigenen Stationen.
---
---   * Gezählt wird nur, was an diesem Halt dazukam (Restladung und der erste von zwei Anbietern zählen nicht mit).
---   * Verglichen werden nur Güterwagen desselben Typs; Flüssigkeiten nicht.
---   * Konnte ein Wagen nicht mehr nehmen, weil Filter oder Sperre (von UTL oder vom Spieler) es nicht zulassen, zählt
---     er nicht als zu leer. Das ist so gewollt und kein Fehler der Station.
---   * Eine Warnung je Station; die nächste erst, wenn dazwischen ein Zug gleichmäßig beladen abfuhr.
--- Arbeit fällt nur bei Ankunft und Abfahrt am Anbieter an, einmal je Wagen.
local Util = require("scripts.lib.util")
local Config = require("scripts.core.config")
local Registry = require("scripts.stations.registry")
local Reservations = require("scripts.deliveries.reservations")
local Alerts = require("scripts.alerts.alerts")

local Balance = {}

local CARGO = defines.inventory.cargo_wagon
local SETTING = "utl-uneven-alert"

--- Waren der Ladeliste, die in Slots liegen: { { key, item = { name, quality }, stack } }.
local function goods_of(manifest)
  local list = {}
  for key in pairs(manifest) do
    local stack = Util.stack_size(key) -- nil bei Flüssigkeiten
    if stack then
      local _, name, quality = Util.split_key(key)
      list[#list + 1] = { key = key, item = { name = name, quality = quality }, stack = stack }
    end
  end
  return list
end

--- Ankunft am Anbieter: merken, was schon in den Wagen liegt (meist nichts).
function Balance.on_arrival(delivery)
  delivery.wagon_start = nil
  local train = delivery.train
  if not (storage.cfg.uneven_alert and train.valid) then return end
  local start = {}
  if train.get_item_count() > 0 then
    local goods = goods_of(delivery.manifest)
    for _, wagon in pairs(train.cargo_wagons) do
      local inventory = wagon.get_inventory(CARGO)
      local counts = {}
      for _, good in ipairs(goods) do counts[good.key] = inventory.get_item_count(good.item) end
      start[wagon.unit_number] = counts
    end
  end
  delivery.wagon_start = start
end

--- Hätte dieser Wagen von der Ware noch etwas nehmen können? Ohne Filter und Sperre immer ja: Ist er dann mit einer
--- anderen Ware voll, ist genau das die ungleiche Beladung.
local function had_room(inventory, item, preloaded)
  local limited = preloaded or inventory.is_filtered() or (inventory.supports_bar() and inventory.get_bar() <= #inventory)
  return not limited or inventory.get_insertable_count(item) > 0
end

--- Eine Ware in gleichen Wagen vergleichen. Liefert { good, low, high }, wenn sie ungleich verteilt ist; zweiter Wert:
--- Menge groß genug für ein Urteil?
local function compare(wagons, good, start)
  local low, high, total = nil, 0, 0
  for _, inventory in ipairs(wagons) do
    local before = start[inventory.entity_owner.unit_number]
    local preloaded = before ~= nil and (before[good.key] or 0) > 0
    local loaded = math.max(0, inventory.get_item_count(good.item) - (before and before[good.key] or 0))
    total = total + loaded
    high = math.max(high, loaded)
    if (not low or loaded < low) and had_room(inventory, good.item, preloaded) then low = loaded end
  end
  local uneven = low and high - low > good.stack
  return uneven and { good = good, low = low, high = high } or nil, total > good.stack
end

--- Schlimmste ungleiche Ware im Zug (nach Slots); zweiter Wert: ließ sich überhaupt etwas beurteilen?
local function worst(train, manifest, start)
  local groups = {}
  for _, wagon in pairs(train.cargo_wagons) do
    local kind = wagon.name .. "|" .. wagon.quality.name
    groups[kind] = groups[kind] or {}
    table.insert(groups[kind], wagon.get_inventory(CARGO))
  end
  local found, judged, most = nil, false, 0
  for _, good in ipairs(goods_of(manifest)) do
    for _, wagons in pairs(groups) do
      if #wagons > 1 then
        local result, enough = compare(wagons, good, start)
        judged = judged or enough
        local slots = result and (result.high - result.low) / good.stack or 0
        if slots > most then found, most = result, slots end
      end
    end
  end
  return found, judged
end

--- Abfahrt vom Anbieter (vor Deliveries.on_depart: dort wechselt die Lieferung schon zum nächsten Halt).
function Balance.on_depart(delivery)
  local start, train = delivery.wagon_start, delivery.train
  delivery.wagon_start = nil
  -- `start` fehlt, wenn die Einstellung erst während des Ladens dazukam: dann nicht urteilen
  if not (start and storage.cfg.uneven_alert and delivery.state == "loading" and train.valid) then return end
  local station = Registry.get(Reservations.pickup_unit(delivery))
  local stop = station and station.stop
  if not (stop and stop.valid) then return end
  local found, judged = worst(train, delivery.manifest, start)
  if not found then
    if judged then station.uneven = nil end
    return
  end
  if station.uneven then return end
  station.uneven = true
  local item = found.good.item
  Alerts.raise("cargo", "uneven", stop, { "utl-alert.uneven", stop.backer_name,
    "[item=" .. item.name .. ",quality=" .. item.quality .. "]", found.low, found.high }, "uneven:" .. station.unit)
end

-- Ausgeschaltet: Merker löschen, nach dem nächsten Einschalten wird von vorn gemeldet.
Config.listen(function(name)
  if name ~= SETTING or Config.value(SETTING) then return end
  for _, station in pairs(storage.stations.by_unit) do station.uneven = nil end
end)

return Balance
