--- Wagon filters: as long as a train is on the road for a delivery, the slots of its
--- cargo wagons are set to the items of the job, the rest is locked. So an ordinary
--- inserter at a chest with several items only loads what was ordered.
---
--- Principles:
---   * Wagons on which the player has set filters or a bar are not touched.
---   * Only what UTL has set itself is remembered – and exactly that is cleaned up.
---   * Fluids have no slots; only the job output helps there.
local Config = require("scripts.core.config")
local Util = require("scripts.lib.util")

local Filters = {}

local CARGO = defines.inventory.cargo_wagon

--- Items of the job with the slots they need, sorted by amount (largest first).
function Filters.wanted_slots(manifest)
  local list = {}
  for key, amount in pairs(manifest) do
    local stack = Util.stack_size(key)
    if stack and amount > 0 then
      local kind, name, quality = Util.split_key(key)
      list[#list + 1] = {
        key = key,
        filter = { name = name, quality = quality, comparator = "=" },
        slots = math.ceil(amount / stack),
        amount = amount,
        kind = kind,
      }
    end
  end
  table.sort(list, function(a, b)
    if a.amount ~= b.amount then return a.amount > b.amount end
    return a.key < b.key
  end)
  return list
end

--- May UTL touch this wagon? No, if the player already has filters or a bar there.
local function usable(inventory, entry)
  if not (inventory and inventory.valid and inventory.supports_filters()) then return false end
  if entry then return true end -- set by UTL itself
  if inventory.is_filtered() then return false end
  if inventory.supports_bar() and inventory.get_bar() <= #inventory then return false end
  return true
end

--- Set filters and bar for a train. `locked` = locked slots per wagon (station value).
--- Returns the list of wagons with the slots that were set. Slots that could not be set because of
--- leftover cargo are in `pending`.
--- Every item gets slots **in every wagon** (not wagon by wagon): if there is a chest with an
--- inserter at every wagon position, every inserter helps loading. Distribution per wagon in three steps:
---   1. every item gets its share (slots ÷ wagons, rounded up) – so no item is left without, even if
---      another one is much larger (GitHub #5: a lot of normal ore left no slot for the higher quality),
---   2. the locked slots per item, still filtered to the item: an inserter drops what it still has
---      in its hand there instead of getting stuck (GitHub #6),
---   3. the rest as compensation up to twice the share (if one chest has less, other wagons load more).
--- The amount is limited by the loading condition in the schedule, not by the number of filters.
local function apply_plan(train, manifest, locked)
  local list = Filters.wanted_slots(manifest)
  if #list == 0 then return nil end

  local wagons = {}
  for _, wagon in pairs(train.cargo_wagons) do
    local inventory = wagon.get_inventory(CARGO)
    if usable(inventory, nil) then wagons[#wagons + 1] = { wagon = wagon, inventory = inventory } end
  end
  if #wagons == 0 then return nil end
  locked = locked or 0
  for _, item in ipairs(list) do
    item.share = math.ceil(item.slots / #wagons)
    item.per_wagon = math.min(item.slots, 2 * item.share)
  end

  local result = {}
  for _, w in ipairs(wagons) do
    local inventory = w.inventory
    local entry = { wagon = w.wagon, slots = {}, pending = {} }
    local room = #inventory
    -- slots per item for this wagon
    local count = {}
    for _, item in ipairs(list) do
      local n = math.min(item.share, room)
      count[item] = n
      room = room - n
    end
    if locked > 0 then
      for _, item in ipairs(list) do
        local n = math.min(locked, room)
        count[item] = count[item] + n
        room = room - n
      end
    end
    for _, item in ipairs(list) do
      local n = math.min(item.per_wagon + locked - count[item], room)
      if n > 0 then
        count[item] = count[item] + n
        room = room - n
      end
    end
    inventory.sort_and_merge()
    local used = 0
    for _, item in ipairs(list) do
      for _ = 1, count[item] do
        used = used + 1
        if inventory.set_filter(used, item.filter) then
          entry.slots[used] = true
        else
          entry.pending[used] = item.filter -- slot occupied: try again on arrival
        end
      end
    end
    -- Nothing behind the filters: that way nothing foreign gets into the other slots.
    if inventory.supports_bar() then
      entry.bar = used + 1
      inventory.set_bar(entry.bar)
    end
    result[#result + 1] = entry
  end
  return result
end

--- Set filters for a delivery (when sending). `locked` comes from the provider.
function Filters.apply(delivery, locked)
  local cfg = Config.get()
  if not (cfg and cfg.wagon_filters) then return end
  local train = delivery.train
  if not (train and train.valid) then return end
  local entries = apply_plan(train, delivery.manifest, locked)
  if not entries then return end
  delivery.filters = entries
  storage.trains.filtered[delivery.train_id] = entries
end

--- Add what could not be set because of leftover cargo (on arrival at the provider).
function Filters.repair(delivery)
  local entries = delivery.filters
  if not entries then return end
  for _, entry in ipairs(entries) do
    local wagon = entry.wagon
    local inventory = wagon.valid and wagon.get_inventory(CARGO)
    if inventory then
      for slot, filter in pairs(entry.pending) do
        if inventory.set_filter(slot, filter) then
          entry.slots[slot] = true
          entry.pending[slot] = nil
        end
      end
    end
  end
end

--- The train has got new wagons (space elevator: the wagons are cloned on the other surface,
--- including filters). Move entries with an invalid wagon to the wagon that has the same filters.
function Filters.rehome(entries, train)
  if not (entries and train and train.valid) then return end
  local taken = {}
  for _, entry in ipairs(entries) do
    if not (entry.wagon and entry.wagon.valid) then
      for _, wagon in pairs(train.cargo_wagons) do
        local match = false
        if not taken[wagon.unit_number] and next(entry.slots) ~= nil then
          local inventory = wagon.get_inventory(CARGO)
          if inventory then
            match = true
            for slot in pairs(entry.slots) do
              if not inventory.get_filter(slot) then match = false break end
            end
          end
        end
        if match then
          entry.wagon = wagon
          taken[wagon.unit_number] = true
          break
        end
      end
    end
  end
end

--- Undo everything UTL has set.
local function clear_entries(entries)
  for _, entry in ipairs(entries or {}) do
    local wagon = entry.wagon
    local inventory = wagon.valid and wagon.get_inventory(CARGO)
    if inventory then
      for slot in pairs(entry.slots) do inventory.set_filter(slot, nil) end
      if entry.bar and inventory.supports_bar() then inventory.set_bar() end
    end
  end
end

--- End of the delivery (finished or aborted).
function Filters.clear(delivery)
  clear_entries(delivery.filters)
  delivery.filters = nil
  storage.trains.filtered[delivery.train_id] = nil
end

--- Safety net: train rebuilt, arrived in the depot or taken over by hand.
function Filters.reset(train_id)
  local entries = storage.trains.filtered[train_id]
  if not entries then return end
  clear_entries(entries)
  storage.trains.filtered[train_id] = nil
end

return Filters
