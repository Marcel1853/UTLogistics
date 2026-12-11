--- Ladefilter während des Ladens neu aufteilen (Nachladen, Senken beim Einfahren). Anders als beim Losschicken
--- (wagon-filters.lua) liegt schon Ware im Wagen: Belegte Slots bleiben ihrer Ware, nur die leeren werden verteilt.
--- `Replan.room` rechnet mit genau dieser Aufteilung – so bestellt das Nachladen nie mehr, als die Filter zulassen
--- (GitHub #19: Die Reihenfolge der Waren drehte sich um, belegte Slots ließen sich nicht umfiltern, die Ladebedingung
--- war nicht mehr erreichbar).
local Util = require("scripts.lib.util")
local Filters = require("scripts.trains.wagon-filters")
local Log = require("scripts.lib.log")

local Replan = {}

local CARGO = defines.inventory.cargo_wagon

--- Wagen der Lieferung, die UTL filtert: { entry, inventory, size, at = { [Slot] = Ware }, held = { [Ware] = Slots }, empty }.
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

--- Je Ware: wie viele leere Slots fehlen im ganzen Zug noch (`missing`)?
local function add_missing(list, wagons)
  for _, item in ipairs(list) do
    local held = 0
    for _, w in ipairs(wagons) do held = held + (w.held[item.key] or 0) end
    item.missing = math.max(0, item.slots - held)
    item.share = math.ceil(item.slots / #wagons)
  end
end

--- Leere Slots, die eine Ware in diesem Wagen für ihren Anteil noch braucht.
local function open_share(item, w)
  return item.missing > 0 and math.max(0, item.share - (w.held[item.key] or 0)) or 0
end

--- Freie Slots für zusätzliche Ware `key` (neben der Ladeliste und den gesperrten Slots je Ware).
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

--- Leere Slots auf die Waren verteilen: w.give = { [Listenplatz] = Slots }.
local function distribute(list, wagons, locked)
  for _, w in ipairs(wagons) do w.give, w.room = {}, w.empty end
  local function give(w, i, n)
    n = math.min(n, w.room)
    if n <= 0 then return 0 end
    w.give[i] = (w.give[i] or 0) + n
    w.room = w.room - n
    return n
  end
  -- 1. gesperrte Slots je Ware, für das, was der Greifarm noch in der Hand hat
  for _, w in ipairs(wagons) do
    for i in ipairs(list) do give(w, i, locked) end
  end
  -- 2. Anteil je Wagen, zusammen nie mehr als fehlt
  for _, w in ipairs(wagons) do
    for i, item in ipairs(list) do
      item.missing = item.missing - give(w, i, math.min(open_share(item, w), item.missing))
    end
  end
  -- 3. was danach noch fehlt, in irgendeinen Wagen mit Platz
  for _, w in ipairs(wagons) do
    for i, item in ipairs(list) do item.missing = item.missing - give(w, i, item.missing) end
  end
  -- 4. Ausgleich bis zum Doppelten des Anteils (wie beim Losschicken)
  for _, w in ipairs(wagons) do
    for i, item in ipairs(list) do
      give(w, i, math.min(item.slots, 2 * item.share) + locked - (w.held[item.key] or 0) - (w.give[i] or 0))
    end
  end
end

--- Filter und Sperre eines Wagens setzen; belegte Slots werden nicht verschoben.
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
      item = list[index[own] or 0] -- Fremdes bleibt ohne Filter, der Slot ist ohnehin belegt
      used = slot
    else
      while left == 0 and i < #list do
        i = i + 1
        left = w.give[i] or 0
      end
      if left > 0 then
        item, left = list[i], left - 1
      elseif slot < last then
        item = list[1] -- Lücke vor belegten Slots: nicht offen lassen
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

--- Filter der laufenden Lieferung auf die aktuelle Ladeliste bringen.
function Replan.apply(delivery, locked)
  local wagons = read_wagons(delivery)
  local list = Filters.wanted_slots(delivery.manifest)
  if #wagons == 0 or #list == 0 then return end
  add_missing(list, wagons)
  distribute(list, wagons, locked or 0)
  for _, w in ipairs(wagons) do write(w, list) end
end

--- Nur mit Debug-Protokoll: Lassen Filter und Sperre die bestellte Menge überhaupt zu? Sonst läuft der Zug ins Zeitlimit.
--- Liefert false, wenn eine Ware nicht ganz hineinpasst.
function Replan.check(delivery)
  if not Log.on() or not delivery.filters then return true end
  local wagons = read_wagons(delivery)
  if #wagons ~= #delivery.train.cargo_wagons then return true end -- Wagen mit Filtern des Spielers: nicht beurteilbar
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
      Log.debug("Lieferung " .. delivery.id .. ": Ladefilter zu klein für " .. item.key .. " – " .. slots
        .. " Slots, gebraucht " .. item.slots .. " (" .. item.amount .. " Stück)")
    end
  end
  return fits
end

return Replan
