--- Netzwerk-Check für den Manager-Reiter „Netzwerke“ (Plan 2026-12-06, A2): Fehlt einem Netz etwas Grundlegendes?
--- Gezählt wird das Netz samt der Netze, die ihm helfen (Stern), auf derselben Oberfläche und im selben Team.
---   Warnung: kein Depot, Depot ohne Züge, angeforderte Waren, die gerade niemand anbietet.
---   Tipp:    keine Tankstelle, kein Cleanup.
--- Ein Durchlauf über alle Stationen je Auffrischen (nur wenn der Reiter offen ist), dann je Netz zusammenzählen.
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

--- Zahlen je „<oberfläche>|<netz>“ für die Stationen des Teams `force`.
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
        for key in pairs(station.request or {}) do -- aktueller Bedarf, nicht die Einstellung (volle Station zählt nicht)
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
  -- Züge mit Heimatdepot zählen beim Netz ihres Depots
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

--- Alle Netze auf einmal: liefert eine Funktion `of(surface, name)` → Liste { warn = bool, text = LocalisedString }.
function Check.prepare(manager)
  local force = manager.force
  local by_net = aggregate(force)
  return function(surface, name)
    local place = Networks.place(surface, force or 1)
    local sum = { depots = 0, fuel = 0, cleanup = 0, trains = 0, wanted = {}, offered = {} }
    local own = by_net[surface .. "|" .. name]
    if not own then return {} end -- Netz ohne eigene Station (nur über eine Verbindung): nichts prüfen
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

--- Hat die Liste eine echte Warnung (für das Zeichen in der Netzliste)?
function Check.has_warning(list)
  for _, entry in ipairs(list) do
    if entry.warn then return true end
  end
  return false
end

return Check
