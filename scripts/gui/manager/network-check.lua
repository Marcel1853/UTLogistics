--- Network check for the manager tab "Networks": is something basic missing in a network?
--- The network counts together with the networks that help it (star), on the same surface and in the same team.
---   Warning: no depot, depot without trains, requested items that nobody offers right now.
---   Tip:     no fuel station, no cleanup.
--- One pass over all stations per refresh (only when the tab is open), then added up per network.
local Networks = require("scripts.stations.networks")
local Util = require("scripts.lib.util")

local Check = {}

local MAX_ICONS = 5

local function ware_of(key)
  local kind, name = Util.split_key(key)
  return kind and (kind .. "|" .. name) or nil
end

local function icon(ware)
  local kind, name = ware:match("^([^|]+)|(.+)$")
  return "[" .. kind .. "=" .. name .. "]"
end

--- Counts per "<surface>|<network>" for the stations of the team `force`.
local function aggregate(force)
  local by_net = {}
  local function net_of(surface, name)
    local key = surface .. "|" .. name
    local n = by_net[key]
    if not n then
      n = { depots = 0, fuel = 0, cleanup = 0, trains = 0, wanted = {}, offered = {} }
      by_net[key] = n
    end
    return n
  end
  local stations = storage.stations
  for _, station in pairs(stations.by_unit) do
    local stop, cfg = station.stop, station.config
    if stop and stop.valid and (not force or stop.force_index == force) then
      local n = net_of(stop.surface_index, cfg.network)
      local roles = cfg.roles
      if roles.depot then n.depots = n.depots + 1 end
      if roles.fuel then n.fuel = n.fuel + 1 end
      if roles.cleanup then n.cleanup = n.cleanup + 1 end
      if roles.requester then
        for key in pairs(station.request or {}) do -- current demand, not the setting (a full station does not count)
          local ware = ware_of(key)
          if ware then n.wanted[ware] = true end
        end
      end
      for key in pairs(station.provide or {}) do
        local ware = ware_of(key)
        if ware then n.offered[ware] = true end
      end
    end
  end
  -- trains with a home depot count for the network of their depot
  for _, home in pairs(storage.trains.home) do
    local train, stop = home.train, home.stop
    if train and train.valid and stop and stop.valid and (not force or stop.force_index == force) then
      local unit = stations.by_stop[stop.unit_number]
      local depot = unit and stations.by_unit[unit]
      if depot then
        local n = net_of(stop.surface_index, depot.config.network)
        n.trains = n.trains + 1
      end
    end
  end
  return by_net
end

--- All networks at once: returns a function `of(surface, name)` → list { warn = bool, text = LocalisedString }.
function Check.prepare(manager)
  local force = manager.force
  local by_net = aggregate(force)
  return function(surface, name)
    local place = Networks.place(surface, force or 1)
    local sum = { depots = 0, fuel = 0, cleanup = 0, trains = 0, wanted = {}, offered = {} }
    local own = by_net[surface .. "|" .. name]
    if not own then return {} end -- network without a station of its own (only through a link): check nothing
    for _, related in ipairs(Networks.related_list(place, name)) do
      local n = by_net[surface .. "|" .. related]
      if n then
        sum.depots, sum.fuel = sum.depots + n.depots, sum.fuel + n.fuel
        sum.cleanup, sum.trains = sum.cleanup + n.cleanup, sum.trains + n.trains
        for ware in pairs(n.offered) do sum.offered[ware] = true end
      end
    end
    local list = {}
    if sum.depots == 0 then
      list[#list + 1] = { warn = true, text = { "utl-manager.net-no-depot" } }
    elseif sum.trains == 0 then
      list[#list + 1] = { warn = true, text = { "utl-manager.net-no-trains" } }
    end
    local missing = {}
    for ware in pairs(own.wanted) do
      if not sum.offered[ware] then missing[#missing + 1] = ware end
    end
    if #missing > 0 then
      table.sort(missing)
      local icons = {}
      for i = 1, math.min(#missing, MAX_ICONS) do icons[i] = icon(missing[i]) end
      local text = table.concat(icons, " ") .. (#missing > MAX_ICONS and (" +" .. (#missing - MAX_ICONS)) or "")
      list[#list + 1] = { warn = true, text = { "utl-manager.net-unserved", text } }
    end
    if sum.fuel == 0 then list[#list + 1] = { warn = false, text = { "utl-manager.net-no-fuel" } } end
    if sum.cleanup == 0 then list[#list + 1] = { warn = false, text = { "utl-manager.net-no-cleanup" } } end
    return list
  end
end

--- Does the list contain a real warning (for the mark in the network list)?
function Check.has_warning(list)
  for _, entry in ipairs(list) do
    if entry.warn then return true end
  end
  return false
end

return Check
