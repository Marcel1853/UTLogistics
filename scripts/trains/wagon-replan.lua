--- Redistribute the wagon filters while loading (top up, lowering on arrival). Unlike when sending
--- (wagon-filters.lua), there is already cargo in the wagon: occupied slots stay with their item, only the empty ones
--- are distributed. `Replan.room` calculates with exactly this distribution – so topping up never orders more than the
--- filters allow (GitHub #19: the order of the items was reversed, occupied slots could not be filtered differently, the
--- loading condition could no longer be reached).
local Util = require("scripts.lib.util")
local Filters = require("scripts.trains.wagon-filters")
local Log = require("scripts.lib.log")

local Replan = {}

local CARGO = defines.inventory.cargo_wagon

--- Wagons of the delivery that UTL filters: { entry, inventory, size, at = { [slot] = item }, held = { [item] = slots }, empty }.
local function read_wagons(delivery)
  local wagons = {}
  for _, entry in ipairs(delivery.filters or {}) do
    local inventory = entry.wagon.valid and entry.wagon.get_inventory(CARGO)
    if inventory then
      local w = { entry = entry, inventory = inventory, size = #inventory, at = {}, held = {}, empty = 0 }
      for slot = 1, w.size do
        local stack = inventory[slot]
        if stack.valid_for_read then
          local key = Util.signal_key({ type = "item", name = stack.name, quality = stack.quality.name }) or ""
          w.at[slot] = key
          w.held[key] = (w.held[key] or 0) + 1
        else
          w.empty = w.empty + 1
        end
      end
      wagons[#wagons + 1] = w
    end
  end
  return wagons
end

--- Per item: how many empty slots are still missing in the whole train (`missing`)?
local function add_missing(list, wagons)
  for _, item in ipairs(list) do
    local held = 0
    for _, w in ipairs(wagons) do held = held + (w.held[item.key] or 0) end
    item.missing = math.max(0, item.slots - held)
    item.share = math.ceil(item.slots / #wagons)
  end
end

--- Empty slots that an item still needs in this wagon for its share.
local function open_share(item, w)
  return item.missing > 0 and math.max(0, item.share - (w.held[item.key] or 0)) or 0
end

--- Free slots for more of item `key` (next to the manifest and the locked slots per item).
function Replan.room(delivery, key, locked)
  local wagons = read_wagons(delivery)
  if #wagons == 0 then return 0 end
  local list = Filters.wanted_slots(delivery.manifest)
  add_missing(list, wagons)
  local goods = #list + (delivery.manifest[key] and 0 or 1)
  local room = 0
  for _, w in ipairs(wagons) do
    room = room + w.empty - (locked or 0) * goods
    for _, item in ipairs(list) do room = room - open_share(item, w) end
  end
  return math.max(0, room)
end

--- Distribute empty slots to the items: w.give = { [list position] = slots }.
local function distribute(list, wagons, locked)
  for _, w in ipairs(wagons) do w.give, w.room = {}, w.empty end
  local function give(w, i, n)
    n = math.min(n, w.room)
    if n <= 0 then return 0 end
    w.give[i] = (w.give[i] or 0) + n
    w.room = w.room - n
    return n
  end
  -- 1. locked slots per item, for what the inserter still has in its hand
  for _, w in ipairs(wagons) do
    for i in ipairs(list) do give(w, i, locked) end
  end
  -- 2. share per wagon, together never more than what is missing
  for _, w in ipairs(wagons) do
    for i, item in ipairs(list) do
      item.missing = item.missing - give(w, i, math.min(open_share(item, w), item.missing))
    end
  end
  -- 3. what is still missing after that, into any wagon with room
  for _, w in ipairs(wagons) do
    for i, item in ipairs(list) do item.missing = item.missing - give(w, i, item.missing) end
  end
  -- 4. compensation up to twice the share (as when sending)
  for _, w in ipairs(wagons) do
    for i, item in ipairs(list) do
      give(w, i, math.min(item.slots, 2 * item.share) + locked - (w.held[item.key] or 0) - (w.give[i] or 0))
    end
  end
end

--- Set filters and bar of a wagon; occupied slots are not moved.
local function write(w, list)
  local inventory, entry = w.inventory, w.entry
  local index = {}
  for i, item in ipairs(list) do index[item.key] = i end
  local last = 0
  for slot in pairs(w.at) do last = math.max(last, slot) end
  for slot in pairs(entry.slots) do inventory.set_filter(slot, nil) end
  entry.slots, entry.pending = {}, {}
  local i, left, used = 1, w.give[1] or 0, 0
  for slot = 1, w.size do
    local own = w.at[slot]
    local item
    if own then
      item = list[index[own] or 0] -- foreign items stay without a filter, the slot is occupied anyway
      used = slot
    else
      while left == 0 and i < #list do
        i = i + 1
        left = w.give[i] or 0
      end
      if left > 0 then
        item, left = list[i], left - 1
      elseif slot < last then
        item = list[1] -- gap before occupied slots: do not leave it open
      end
      if item then used = slot end
    end
    if item and inventory.set_filter(slot, item.filter) then entry.slots[slot] = true end
  end
  if inventory.supports_bar() then
    entry.bar = used + 1
    inventory.set_bar(entry.bar)
  end
end

--- Adjust the filters of the running delivery to the current manifest.
function Replan.apply(delivery, locked)
  local wagons = read_wagons(delivery)
  local list = Filters.wanted_slots(delivery.manifest)
  if #wagons == 0 or #list == 0 then return end
  add_missing(list, wagons)
  distribute(list, wagons, locked or 0)
  for _, w in ipairs(wagons) do write(w, list) end
end

--- Only with the debug log: do filters and bar allow the ordered amount at all? Otherwise the train runs into the time limit.
--- Returns false if an item does not fit completely.
function Replan.check(delivery)
  if not Log.on() or not delivery.filters then return true end
  local wagons = read_wagons(delivery)
  if #wagons ~= #delivery.train.cargo_wagons then return true end -- wagons with filters of the player: cannot be judged
  local fits = true
  for _, item in ipairs(Filters.wanted_slots(delivery.manifest)) do
    local slots = 0
    for _, w in ipairs(wagons) do
      local open = w.inventory.supports_bar() and w.inventory.get_bar() - 1 or w.size
      for slot = 1, w.size do
        local filter = w.inventory.get_filter(slot)
        if w.at[slot] then
          if w.at[slot] == item.key then slots = slots + 1 end
        elseif slot <= open and filter and filter.name == item.filter.name
          and (filter.quality or "normal") == (item.filter.quality or "normal") then
          slots = slots + 1
        end
      end
    end
    if slots < item.slots then
      fits = false
      Log.debug("Delivery " .. delivery.id .. ": wagon filters too small for " .. item.key .. " – " .. slots
        .. " slots, needed " .. item.slots .. " (" .. item.amount .. " items)")
    end
  end
  return fits
end

return Replan
