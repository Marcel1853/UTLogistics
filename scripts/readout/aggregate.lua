--- Totals per network for the network combinators: supply, demand and storage stock of all stations
--- of a network, separated by place (surface + team).
---
--- Incremental: if supply or demand of a station changes, `sync` subtracts its old
--- share and adds the new one – triggered by the dispatcher index (all changed
--- stations end up there), when the network changes and on removal. It is only maintained as long as
--- there is at least one network combinator; without one it costs nothing.
---
--- storage.readout_agg = {
---   active  = true/false,
---   nets    = { ["<place>|<network>"] = { provide = {[key]=n}, request = {[key]=n}, stock = {[key]=n} } },
---   counted = { [station] = { net, provide, request, stock } },  -- share counted last
--- }
local Networks = require("scripts.stations.networks")

local Aggregate = {}

local function data()
  local agg = storage.readout_agg
  if not agg then
    agg = { active = false, nets = {}, counted = {} }
    storage.readout_agg = agg
  end
  return agg
end

local EMPTY_MAP = {}

local function add_into(target, source, sign)
  for key, value in pairs(source) do
    local n = (target[key] or 0) + sign * value
    target[key] = n ~= 0 and n or nil
  end
end

--- Key "<place>|<network>" of a station, nil without a train stop.
local function net_key(station)
  local stop = station.stop
  if not (stop and stop.valid) then return nil end
  return Networks.place_of(stop) .. "|" .. (station.config.network or "default")
end

--- Count the share of a station again (`station` = nil: the station is gone).
function Aggregate.sync(unit, station)
  local agg = data()
  if not agg.active then return end
  local old = agg.counted[unit]
  if old then
    local net = agg.nets[old.net]
    if net then
      add_into(net.provide, old.provide, -1)
      add_into(net.request, old.request, -1)
      add_into(net.stock, old.stock, -1)
    end
    agg.counted[unit] = nil
  end
  local key = station and net_key(station)
  if not key then return end
  -- References instead of copies: UTL replaces provide/request/stock with new tables on every change
  -- (reader.lua, storage-reader.lua) and never changes them in place – so the old share stays
  -- unchanged until it is subtracted.
  local entry = { net = key, provide = station.provide or EMPTY_MAP, request = station.request or EMPTY_MAP,
    stock = station.stock or EMPTY_MAP }
  local net = agg.nets[key]
  if not net then
    net = { provide = {}, request = {}, stock = {} }
    agg.nets[key] = net
  end
  add_into(net.provide, entry.provide, 1)
  add_into(net.request, entry.request, 1)
  add_into(net.stock, entry.stock, 1)
  agg.counted[unit] = entry
end

--- First network combinator built (or save loaded): count all stations once.
function Aggregate.activate()
  local agg = data()
  if agg.active then return end
  agg.active, agg.nets, agg.counted = true, {}, {}
  for unit, station in pairs(storage.stations.by_unit) do Aggregate.sync(unit, station) end
end

--- Last network combinator gone: drop the totals.
function Aggregate.deactivate()
  local agg = data()
  agg.active, agg.nets, agg.counted = false, {}, {}
end

--- Rebuild (safety net after mod updates).
function Aggregate.rebuild()
  local agg = data()
  if not agg.active then return end
  agg.active = false
  Aggregate.activate()
end

local EMPTY = { provide = {}, request = {}, stock = {} }

--- Totals of a network (never nil).
function Aggregate.net(place, name)
  return data().nets[place .. "|" .. name] or EMPTY
end

return Aggregate
