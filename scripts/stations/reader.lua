--- Reads the input signals of the stations round-robin, with a fixed budget per heartbeat.
--- Net amount per item = input − requests from the window.
--- Positive above the provide threshold → supply, negative above the request threshold → demand.
--- In the normal case (nothing has changed) no new tables are created.
local Util = require("scripts.lib.util")
local Input = require("scripts.stations.input")
local Registry = require("scripts.stations.registry")
local StorageReader = require("scripts.stations.storage-reader")
local OwnSignals = require("scripts.stations.own-signals")

local Reader = {}

local signal_key = Util.signal_key
local stack_size = Util.stack_size

-- Placeholders for blueprint parameters (parameter-0 … parameter-9) are not cargo.
local placeholder = {}
for name, proto in pairs(prototypes.item) do
  if proto.parameter then placeholder[name] = true end
end

-- Reused working table [key] = net amount (Lua state only, not storage).
local net = {}

local function collect(station, cfg, leaving)
  local signals = Input.read(station)
  for key in pairs(net) do net[key] = nil end
  if signals then
    for i = 1, #signals do
      local s = signals[i]
      local key = not placeholder[s.signal.name] and signal_key(s.signal)
      if key then net[key] = (net[key] or 0) + s.count end
    end
  end
  OwnSignals.subtract(station, net, leaving) -- own job and train contents on the same wire are not stock
  -- storage works with limits instead of request slots (storage-reader.lua)
  local fuel = cfg.mode == "fuel"
  -- fuel station without "Request fuel": entries in the slots have no effect, not even as a reserve
  local requests = cfg.mode ~= "storage" and not (fuel and not cfg.fuel_request) and cfg.request_map
  if requests then
    for key, count in pairs(requests) do net[key] = (net[key] or 0) - count end
  end
  -- fuel station with "Provide fuel": anything other than locomotive fuel on the wire is not offered
  if fuel and cfg.fuel_provide then
    for key, n in pairs(net) do
      if n > 0 and not Util.is_locomotive_fuel(key) then net[key] = 0 end
    end
  end
end

--- Threshold of an item; a stack threshold > 0 applies if it is higher.
local function threshold(base, stacks, key)
  if stacks > 0 then
    local size = stack_size(key)
    if size and stacks * size > base then return stacks * size end
  end
  return base
end
Reader.threshold = threshold

--- Returns true if `net` matches the previous supply/demand exactly.
local function unchanged(station, cfg)
  local roles = cfg.roles
  local provide, request = station.provide, station.request
  local matched = 0
  for key, n in pairs(net) do
    if n > 0 then
      if roles.provider and n >= threshold(cfg.provide_threshold, cfg.provide_stack_threshold, key) then
        if provide[key] ~= n then return false end
        matched = matched + 1
      end
    elseif n < 0 then
      if roles.requester and -n >= threshold(cfg.request_threshold, cfg.request_stack_threshold, key) then
        if request[key] ~= -n then return false end
        matched = matched + 1
      end
    end
  end
  return matched == station.provide_count + station.request_count
end

local function rebuild(station, cfg)
  local roles = cfg.roles
  local provide, request = {}, {}
  local p_count, r_count = 0, 0
  for key, n in pairs(net) do
    if n > 0 then
      if roles.provider and n >= threshold(cfg.provide_threshold, cfg.provide_stack_threshold, key) then
        provide[key] = n
        p_count = p_count + 1
      end
    elseif n < 0 then
      if roles.requester and -n >= threshold(cfg.request_threshold, cfg.request_stack_threshold, key) then
        request[key] = -n
        r_count = r_count + 1
      end
    end
  end
  station.provide, station.provide_count = provide, p_count
  station.request, station.request_count = request, r_count
  station.version = station.version + 1
  station.changed = game.tick -- how long the stock has been at rest (active-push.lua)
  storage.stations.dirty[station.unit] = true
end

--- Reads a station immediately (e.g. after a change in the window). `leaving` (optional) = train that is leaving right now.
function Reader.read(station, leaving)
  if not station.entity.valid then return end
  local cfg = station.config
  collect(station, cfg, leaving)
  if cfg.mode == "storage" then
    StorageReader.apply(station, net, cfg)
  else
    if station.provide_rank then station.provide_rank = nil end -- was a storage before
    if station.fill then
      station.fill = nil
      storage.stations.dirty[station.unit] = true
    end
    if station.stock then
      station.stock = nil
      storage.stations.dirty[station.unit] = true -- remove the stored stock from the network combinator
    end
    if not unchanged(station, cfg) then rebuild(station, cfg) end
  end
  station.last_read = game.tick
end

--- What the station can give away right now, freshly read and **without** the provide threshold: { [item] = amount }.
--- For storage only what is above the minimum stock.
function Reader.stock(station)
  if not station.entity.valid then return {} end
  if station.config.mode == "storage" then
    Reader.read(station)
    return station.provide
  end
  collect(station, station.config)
  local stock = {}
  for key, n in pairs(net) do stock[key] = n end
  return stock
end

--- What is on the wires of the station right now, without its own job and train contents: { [item] = amount > 0 }.
--- Before requests and thresholds. Only for the station window, changes nothing.
function Reader.on_wire(station)
  local stock = {}
  if not station.entity.valid then return stock end
  local signals = Input.read(station)
  if signals then
    for i = 1, #signals do
      local s = signals[i]
      local key = not placeholder[s.signal.name] and signal_key(s.signal)
      if key then stock[key] = (stock[key] or 0) + s.count end
    end
  end
  OwnSignals.subtract(station, stock)
  for key, n in pairs(stock) do
    if n <= 0 then stock[key] = nil end
  end
  return stock
end

--- Heartbeat task: read up to `station_batch_size` stations.
function Reader.step()
  local stations = storage.stations
  local by_unit = stations.by_unit
  local unit = stations.cursor
  if unit and not by_unit[unit] then unit = nil end
  local station
  for _ = 1, storage.cfg.station_batch_size do
    unit, station = next(by_unit, unit)
    if not unit then break end -- round finished, the next heartbeat starts from the front
    if station.kind == "combinator" then Registry.relink(station) end -- wire to the train stop changed?
    Reader.read(station)
  end
  stations.cursor = unit
end

return Reader
