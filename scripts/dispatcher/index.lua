--- Provider index per item and the set of requesters – maintained incrementally.
--- Only stations whose supply/demand has changed (stations.dirty) are entered
--- again. Never rebuild the whole index: that is expensive with many stations.
--- Removed stations drop out on the next access (lazy).
local Fields = require("scripts.stations.fields")

local Index = {}

-- Whoever wants to know about changed stations (network combinator: totals per network) subscribes here.
-- fn(unit, station) – station = nil when the station is gone.
local listeners = {}
function Index.on_change(fn)
  listeners[#listeners + 1] = fn
end

local function notify(unit, station)
  for _, fn in ipairs(listeners) do fn(unit, station) end
end

local function unindex(dispatch, unit)
  local keys = dispatch.provider_keys[unit]
  if not keys then return end
  local providers = dispatch.providers
  for key in pairs(keys) do
    local set = providers[key]
    if set then
      set[unit] = nil
      if next(set) == nil then providers[key] = nil end
    end
  end
  dispatch.provider_keys[unit] = nil
end

local function reindex(dispatch, station)
  local unit = station.unit
  unindex(dispatch, unit)
  if station.provide_count > 0 then
    local keys = {}
    local providers = dispatch.providers
    for key in pairs(station.provide) do
      keys[key] = true
      local set = providers[key]
      if not set then
        set = {}
        providers[key] = set
      end
      set[unit] = true
    end
    dispatch.provider_keys[unit] = keys
  end
  -- Storage also counts as a requester when "filling up" (only from active providers)
  dispatch.requesters[unit] = (station.request_count > 0 or next(station.fill or {}) ~= nil) or nil
  dispatch.active[unit] = (station.provide_count > 0 and Fields.is_active(station.config)) or nil
  -- Drop waiting times for items that are no longer needed ("no train" warning).
  local waiting = dispatch.waiting[unit]
  if waiting then
    for key in pairs(waiting) do
      if not station.request[key] then waiting[key] = nil end
    end
    if next(waiting) == nil then dispatch.waiting[unit] = nil end
  end
end

--- Take over changed stations.
function Index.update()
  local stations = storage.stations
  local dirty = stations.dirty
  if next(dirty) == nil then return end
  local dispatch = storage.dispatch
  local by_unit = stations.by_unit
  for unit in pairs(dirty) do
    local station = by_unit[unit]
    if station then
      reindex(dispatch, station)
    else
      unindex(dispatch, unit)
      dispatch.requesters[unit] = nil
      dispatch.active[unit] = nil
      dispatch.waiting[unit] = nil
    end
    dirty[unit] = nil
    notify(unit, station)
  end
end

--- Station is gone: remove it right away.
function Index.remove(unit)
  local dispatch = storage.dispatch
  unindex(dispatch, unit)
  dispatch.requesters[unit] = nil
  dispatch.active[unit] = nil
  dispatch.waiting[unit] = nil
  if dispatch.cursor == unit then dispatch.cursor = nil end
  notify(unit, nil)
end

return Index
