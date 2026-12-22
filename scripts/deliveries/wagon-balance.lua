--- Warning "Loaded unevenly" (map value "utl-uneven-alert", off by default; GitHub #21): if a train leaves the provider
--- and one wagon got over one slot less of an item than another, something is usually wrong with the
--- station – a different number of inserters per wagon or unevenly filled chests. A help for checking your own stations.
---
---   * Only what was added at this stop counts (not leftover cargo or the first of two providers).
---   * Only cargo wagons of the same type are compared; fluids are not.
---   * If a wagon could not take more because filters or bar (from UTL or the player) do not allow it, it does
---     not count as too empty. That is intended and not a fault of the station.
---   * One warning per station; the next one only after a train has left evenly loaded in between.
--- Work is only done on arrival at and departure from the provider, once per wagon.
local Util = require("scripts.lib.util")
local Config = require("scripts.core.config")
local Registry = require("scripts.stations.registry")
local Reservations = require("scripts.deliveries.reservations")
local Alerts = require("scripts.alerts.alerts")

local Balance = {}

local CARGO = defines.inventory.cargo_wagon
local SETTING = "utl-uneven-alert"

--- Items of the manifest that are stored in slots: { { key, item = { name, quality }, stack } }.
local function goods_of(manifest)
  local list = {}
  for key in pairs(manifest) do
    local stack = Util.stack_size(key) -- nil for fluids
    if stack then
      local _, name, quality = Util.split_key(key)
      list[#list + 1] = { key = key, item = { name = name, quality = quality }, stack = stack }
    end
  end
  return list
end

--- Arrival at the provider: remember what is already in the wagons (usually nothing).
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

--- Could this wagon have taken more of the item? Without filters and bar always yes: if it is full of
--- another item then, that is exactly the uneven loading.
local function had_room(inventory, item, preloaded)
  local limited = preloaded or inventory.is_filtered() or (inventory.supports_bar() and inventory.get_bar() <= #inventory)
  return not limited or inventory.get_insertable_count(item) > 0
end

--- Compare one item in identical wagons. Returns { good, low, high } if it is spread unevenly; second value:
--- amount large enough for a verdict?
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

--- Worst uneven item in the train (by slots); second value: could anything be judged at all?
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

--- Departure from the provider (before Deliveries.on_depart: there the delivery already moves on to the next stop).
function Balance.on_depart(delivery)
  local start, train = delivery.wagon_start, delivery.train
  delivery.wagon_start = nil
  -- `start` is missing if the setting was switched on while loading: then no verdict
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

-- Switched off: delete the markers, after it is switched on again reporting starts over.
Config.listen(function(name)
  if name ~= SETTING or Config.value(SETTING) then return end
  for _, station in pairs(storage.stations.by_unit) do station.uneven = nil end
end)

return Balance
