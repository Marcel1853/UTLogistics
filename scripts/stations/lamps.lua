--- State display at UTL train stops: coloured lamps (startup setting
--- "utl-station-lamps") and display panels on the wire of the station (status-panel.lua, always active).
---
--- UTL draws coloured lamps over the two lamps on top of the train stop (sprites from
--- prototypes/sprites/stop-lamps.lua):
---   red    = train stop switched off by circuit (all colours can be changed, map settings),
---   green  = a train is there,
---   turquoise = a train is waiting free in the depot,
---   blue   = a train is on its way here (destination according to the game or UTL delivery),
---   yellow = idle.
---
--- Performance: colours change on events – train state (stop it is standing at and its destination, before
--- and after) and delivery booked/finished (Reservations.count_train). Plus a slow round with a fixed
--- budget for what has no event (circuit on/off, new stations). A change only sets the colour of the
--- two existing objects; they are only drawn again for a new train stop/direction.
local Panel = require("scripts.stations.status-panel")

local Lamps = {}

local ENABLED = settings.startup["utl-station-lamps"].value

-- Colour signals of the game and their tint for the lamps; which state has which colour is in the
-- map settings ("utl-status-color-…")
local TINTS = {
  red = { r = 1, g = 0.12, b = 0.08 },
  green = { r = 0.15, g = 1, b = 0.25 },
  blue = { r = 0.2, g = 0.5, b = 1 },
  cyan = { r = 0.1, g = 0.95, b = 0.95 },
  yellow = { r = 1, g = 0.78, b = 0.15 },
  pink = { r = 1, g = 0.4, b = 0.8 },
  white = { r = 1, g = 1, b = 1 },
}

--- Colour name of a state (incoming, stopped, depot, idle, off) according to the map setting.
function Lamps.color_name(state)
  return storage.cfg["status_color_" .. state] or "yellow"
end

local function tint(state) return TINTS[Lamps.color_name(state)] or TINTS.yellow end

local D = defines.direction
local DIRECTIONS = { [D.north] = "north", [D.east] = "east", [D.south] = "south", [D.west] = "west" }

-- Train stops with the lamps of the vanilla train stop (the UTL train stop is a copy of it)
local SHAPES = { ["train-stop"] = true, ["utl-train-stop"] = true }

local BUDGET = 20 -- stations per round

local function state_of(station, stop)
  local behavior = stop.get_control_behavior() --[[@as LuaTrainStopControlBehavior?]]
  if behavior and behavior.disabled then return "off" end
  if stop.get_stopped_train() then return station.config.roles.depot and "depot" or "stopped" end
  -- UTL delivery to here (also counts while the train is going to the rail waypoint in front of it)
  if (storage.deliveries.trains_at[station.unit] or 0) > 0 then return "incoming" end
  -- otherwise only a train whose current destination is this stop (trains_count counts every train that
  -- has it anywhere in its schedule – a shuttle train would still be "coming" after it has left)
  for _, train in pairs(stop.get_train_stop_trains()) do
    if train.path_end_stop == stop then return "incoming" end
  end
  return "idle"
end

local function destroy(entry)
  for _, id in pairs(entry.ids) do
    local object = rendering.get_object_by_id(id)
    if object then object.destroy() end
  end
end

local function draw(stop, direction, color)
  local ids = {}
  for n = 1, 2 do
    local object = rendering.draw_sprite({
      sprite = "utl-stop-lamp-" .. direction .. "-" .. n,
      target = stop,
      surface = stop.surface,
      tint = color,
      -- above the lamps of the game: they glow yellow as soon as a train is coming or standing there, and in
      -- "higher-object-above" they would be above our colour (seen in a graphical test)
      render_layer = "wires-above",
    })
    ids[n] = object.id
  end
  return ids
end

--- Create, recolour or remove the lamps of a station (no stop / other kind of train stop).
local function refresh_lamps(station, state)
  local by_station = storage.lamps.by_station
  local entry = by_station[station.unit]
  local stop = station.stop
  local direction = stop and stop.valid and SHAPES[stop.name] and DIRECTIONS[stop.direction]
  if not direction then
    if entry then
      destroy(entry)
      by_station[station.unit] = nil
    end
    return
  end
  if entry and (entry.stop ~= stop or entry.direction ~= direction or not rendering.get_object_by_id(entry.ids[1])) then
    destroy(entry)
    entry = nil
  end
  if not entry then
    by_station[station.unit] = { stop = stop, direction = direction, state = state, ids = draw(stop, direction, tint(state)) }
  elseif entry.state ~= state then
    entry.state = state
    for _, id in pairs(entry.ids) do
      local object = rendering.get_object_by_id(id)
      if object then object.color = tint(state) end
    end
  end
end

--- Refresh the display of a station: lamps (if switched on) and display panels next to it.
function Lamps.refresh(station)
  -- without lamps and without a display panel at this station there is nothing to show
  if not ENABLED and not storage.lamps.panels[station.unit] then return end
  local stop = station.stop
  local state = stop and stop.valid and state_of(station, stop) or nil
  if ENABLED then refresh_lamps(station, state) end
  Panel.refresh(station, stop, state)
end

--- Station by unit_number (e.g. from the reservations).
function Lamps.refresh_unit(unit)
  local station = storage.stations.by_unit[unit]
  if station then Lamps.refresh(station) end
end

local function refresh_stop(stop)
  if not stop.valid then return end
  local unit = storage.stations.by_stop[stop.unit_number]
  if unit then Lamps.refresh_unit(unit) end
end

--- Train state changed: stop it is standing at and its destination – before and now.
function Lamps.on_train(train)
  if not train.valid then return end
  if not ENABLED and next(storage.lamps.panels) == nil then return end -- nothing to show
  local trains = storage.lamps.trains
  local id = train.id
  local before = trains[id]
  local now = {}
  local here, target = train.station, train.path_end_stop
  if here then now[#now + 1] = here end
  if target and target ~= here then now[#now + 1] = target end
  trains[id] = #now > 0 and now or nil
  if before then for _, stop in pairs(before) do refresh_stop(stop) end end
  for _, stop in ipairs(now) do refresh_stop(stop) end
end

--- Station gone: remove the lamps (at a removed train stop they disappear by themselves).
function Lamps.destroy(station)
  Panel.forget(station)
  local entry = storage.lamps.by_station[station.unit]
  if not entry then return end
  destroy(entry)
  storage.lamps.by_station[station.unit] = nil
end

--- Heartbeat task: check some stations round-robin (circuit on/off, new stations) and
--- forget entries of removed trains.
function Lamps.step()
  local lamps = storage.lamps
  local by_unit = storage.stations.by_unit
  local unit = lamps.cursor
  if unit and not by_unit[unit] then unit = nil end
  for _ = 1, BUDGET do
    local station
    unit, station = next(by_unit, unit)
    if not unit then break end
    Panel.scan(station)
    Lamps.refresh(station)
  end
  lamps.cursor = unit
  local train_id = lamps.train_cursor
  if train_id and not lamps.trains[train_id] then train_id = nil end
  for _ = 1, BUDGET do
    train_id = next(lamps.trains, train_id)
    if not train_id then break end
    if not game.train_manager.get_train_by_id(train_id) then lamps.trains[train_id] = nil end
  end
  lamps.train_cursor = train_id
end

--- Colour setting changed: recolour everything on the next refresh (lamp round).
function Lamps.colors_changed()
  for _, entry in pairs(storage.lamps.by_station) do entry.state = nil end
  for _, entry in pairs(storage.lamps.panels) do entry.state = nil end
end

--- After mod updates / changed startup setting: switched off → remove all lamps. Lamps
--- without a station (station gone in the meantime) as well.
function Lamps.on_configuration_changed()
  local lamps = storage.lamps
  for unit, entry in pairs(lamps.by_station) do
    if not ENABLED or not storage.stations.by_unit[unit] then
      destroy(entry)
      lamps.by_station[unit] = nil
    end
  end
end

return Lamps
