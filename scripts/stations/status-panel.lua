--- Display panel at the station: a vanilla display panel that is connected by wire (red or
--- green) directly to the UTL station – train stop or station combinator – is taken over by UTL and
--- shows the state there: icon as a coloured signal (blue = train is coming, green = train is there,
--- turquoise = train is waiting in the depot, yellow = idle, red = switched off; can be changed), text
--- without words: train, number and item as rich text, e.g. "[train=134] #134 [item=iron-ore]16k".
--- Words are not possible: the text is a plain string for all players (no translation).
---
--- According to the API, text and icon cannot be set directly while a wire is connected; so UTL writes the
--- one message of the panel, with a condition that is always true ("✓ = 0", the signal does not occur at
--- the station). Only a panel without messages of its own is taken over (a new panel has an empty one) – panels
--- set up by the player are not touched. Wire removed → UTL clears its message again.
local Util = require("scripts.lib.util")
local flib_format = require("__flib__.format")

local Panel = {}

-- condition that is always true: signal ✓ equals 0
local ALWAYS = { first_signal = { type = "virtual", name = "signal-check" }, comparator = "=", constant = 0 }

-- icon = colour signal of the game, colour per state from the map settings
local function icon(state)
  return { type = "virtual", name = "signal-" .. (storage.cfg["status_color_" .. state] or "yellow") }
end

local function wares(manifest)
  local parts = {}
  for key, amount in pairs(manifest or {}) do
    local kind, name, quality = Util.split_key(key)
    local tag = kind == "fluid" and "fluid" or "item"
    local q = (kind ~= "fluid" and quality and quality ~= "normal") and (",quality=" .. quality) or ""
    parts[#parts + 1] = "[" .. tag .. "=" .. name .. q .. "]" .. flib_format.number(amount, true)
    if #parts >= 2 then break end
  end
  return table.concat(parts, " ")
end

local function train_text(train_id)
  return "[train=" .. train_id .. "] #" .. train_id
end

local function delivery_text(delivery, train_id)
  local text = train_text(train_id)
  if delivery then text = text .. " " .. wares(delivery.manifest) end
  return text
end

--- Text for the state: which train is coming or standing there, with which item.
local function text_of(station, stop, state)
  local deliveries = storage.deliveries
  if state == "stopped" or state == "depot" then
    local train = stop.get_stopped_train()
    if not train then return "" end
    local id = deliveries.by_train[train.id]
    return delivery_text(id and deliveries.active[id], train.id)
  elseif state == "incoming" then
    local first, count = nil, 0
    for id in pairs(deliveries.by_requester[station.unit] or {}) do
      local delivery = deliveries.active[id]
      if delivery then
        count = count + 1
        first = first or delivery
      end
    end
    if not first then
      for _, delivery in pairs(deliveries.active) do
        if delivery.provider == station.unit and not delivery.provider_released then
          count = count + 1
          first = first or delivery
        end
      end
    end
    if not first then
      -- not a UTL delivery train: train that has the train stop as its destination (own schedule)
      for _, train in pairs(stop.get_train_stop_trains()) do
        if train.path_end_stop == stop then return train_text(train.id) end
      end
      return ""
    end
    local text = delivery_text(first, first.train_id)
    if count > 1 then text = text .. " +" .. (count - 1) end
    return text
  end
  return ""
end

--- Display panels connected directly to `entity` by wire.
local function wired_panels(entity, into)
  if not (entity and entity.valid) then return end
  for _, connector in pairs(entity.get_wire_connectors(false)) do
    for _, connection in pairs(connector.connections) do
      local owner = connection.target.owner
      if owner.type == "display-panel" then into[owner.unit_number] = owner end
    end
  end
end

--- Does the panel have messages of its own? A new panel already has an empty message ({}) – that does not count.
local function has_own_messages(behavior)
  for _, record in pairs(behavior.records) do
    if (record.text and record.text ~= "") or record.icon or record.condition then return true end
  end
  return false
end

local function release(panel)
  storage.lamps.adopted[panel.unit_number] = nil
  local behavior = panel.get_control_behavior() --[[@as LuaDisplayPanelControlBehavior?]]
  if behavior then behavior.records = {} end
end

--- Look for display panels on the wire of the station (lamp round). Newly taken over panels always show their
--- text above the panel.
function Panel.scan(station)
  local all = storage.lamps.panels
  local adopted = storage.lamps.adopted
  local found = {}
  wired_panels(station.entity, found)
  if station.stop ~= station.entity then wired_panels(station.stop, found) end
  local known = all[station.unit]
  -- wire removed: clear the message again
  for _, old in ipairs(known and known.list or {}) do
    if old.valid and not found[old.unit_number] and adopted[old.unit_number] then release(old) end
  end
  local list = {}
  for number, panel in pairs(found) do
    local behavior = panel.get_or_create_control_behavior() --[[@as LuaDisplayPanelControlBehavior]]
    if adopted[number] or not has_own_messages(behavior) then
      if not adopted[number] then
        adopted[number] = true
        panel.display_panel_always_show = true
      end
      list[#list + 1] = panel
    end
  end
  if #list == 0 then
    all[station.unit] = nil
    return
  end
  -- new list: write all panels again on the next refresh
  all[station.unit] = { list = list }
end

--- Set the panels of a station to the state (only if text or state has changed).
function Panel.refresh(station, stop, state)
  local entry = storage.lamps.panels[station.unit]
  if not entry then return end
  local text = state and text_of(station, stop, state) or ""
  if entry.text == text and entry.state == state then return end
  entry.text, entry.state = text, state
  local records = state and { { text = text, icon = icon(state), condition = ALWAYS } } or {}
  for _, panel in ipairs(entry.list) do
    if panel.valid then
      local behavior = panel.get_control_behavior() --[[@as LuaDisplayPanelControlBehavior?]]
      if behavior then behavior.records = records end
    end
  end
end

--- Station gone: clear the panels that were taken over.
function Panel.forget(station)
  local entry = storage.lamps.panels[station.unit]
  if not entry then return end
  for _, panel in ipairs(entry.list) do
    if panel.valid then release(panel) end
  end
  storage.lamps.panels[station.unit] = nil
end

return Panel
