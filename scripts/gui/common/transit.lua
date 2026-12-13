--- "On the way" with train numbers: which train brings or collects what? Helps to find
--- out when a station is waiting for a train that does not come.
---
--- Only for display: one pass over all running deliveries, remembered once per tick (the
--- manager window asks for many stations one after the other). The memory is deliberately not in storage –
--- it changes nothing in the game and is rebuilt in every tick.
local Reservations = require("scripts.deliveries.reservations")
local Widgets = require("scripts.gui.common.widgets")
local flib_format = require("__flib__.format")

local Transit = {}

local MAX_LINES = 5 -- this many trains per item in the tooltip, then "…"

local cache_tick, cache = nil, nil

local function entry_of(index, unit)
  local entry = index[unit]
  if not entry then
    entry = { incoming = {}, outgoing = {}, ids = {}, seen = {} }
    index[unit] = entry
  end
  return entry
end

local function note(index, unit, side, train_id, wares)
  local entry = entry_of(index, unit)
  for key, amount in pairs(wares) do
    local list = entry[side][key]
    if not list then
      list = {}
      entry[side][key] = list
    end
    list[#list + 1] = { id = train_id, amount = amount }
  end
  if not entry.seen[train_id] then
    entry.seen[train_id] = true
    entry.ids[#entry.ids + 1] = train_id
  end
end

--- [unit] = { incoming = { [key] = { {id, amount}, … } }, outgoing = …, ids = { train IDs sorted } }.
local function index()
  if cache_tick == game.tick and cache then return cache end
  local result = {}
  for _, delivery in pairs(storage.deliveries.active) do
    local id = delivery.train_id
    note(result, delivery.requester, "incoming", id, delivery.manifest)
    if not delivery.provider_released then
      note(result, delivery.provider, "outgoing", id, Reservations.first_share(delivery))
    end
    local second = delivery.second
    if second and not second.released then note(result, second.unit, "outgoing", id, second.manifest) end
  end
  for _, entry in pairs(result) do table.sort(entry.ids) end
  cache_tick, cache = game.tick, result
  return result
end

--- Train numbers that are on their way to this station right now (bringing or collecting), e.g. "80, 134".
function Transit.ids_text(unit)
  local entry = index()[unit]
  if not entry or #entry.ids == 0 then return nil end
  local parts = {}
  for i, id in ipairs(entry.ids) do
    if i > 8 then
      parts[#parts + 1] = "…"
      break
    end
    parts[#parts + 1] = tostring(id)
  end
  return table.concat(parts, ", ")
end

--- Tooltip lines "Train 134: 16,000" for an item.
local function train_lines(list)
  local lines = { "" }
  for i, item in ipairs(list or {}) do
    if i > MAX_LINES then
      lines[#lines + 1] = "\n…"
      break
    end
    lines[#lines + 1] = { "", "\n", { "utl-gui.transit-train", item.id, flib_format.number(item.amount) } }
  end
  return lines
end

--- Slots "arriving by train" (blue) and "reserved for trains" (yellow), with train numbers in the tooltip.
function Transit.add_slots(grid, unit, pick)
  local deliveries = storage.deliveries
  local entry = index()[unit]
  for _, side in ipairs({ { "incoming", "utl-gui.transit-incoming" }, { "outgoing", "utl-gui.transit-outgoing" } }) do
    local name, key_text = side[1], side[2]
    for key, count in pairs(deliveries[name][unit] or {}) do
      local trains = entry and entry[name][key]
      Widgets.add_slot(grid, key, count, name, { "", { key_text, flib_format.number(count) }, train_lines(trains) },
        pick and Widgets.pick_tags(key) or nil)
    end
  end
end

return Transit
