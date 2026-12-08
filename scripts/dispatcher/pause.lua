--- Pausieren (GitHub #10): Ein Netz oder eine einzelne Station bekommt keine neuen Lieferungen mehr. Laufende
--- Lieferungen fahren zu Ende, danach kommen die Züge ins Depot und bleiben dort, bis wieder eingeschaltet wird –
--- so lässt sich ein Netz leerfahren oder eine Station in Ruhe umbauen.
---   Station: Schalter `paused` im Stationsfenster (stations/fields.lua).
---   Netz:    storage.network_paused["<ort>|<netz>"] = true (Häkchen im Manager, Reiter Netzwerke).
local Networks = require("scripts.stations.networks")

local Pause = {}

--- Pause geändert: alle Auftrags-Ausgaben neu schreiben (Signal utl-paused), abgearbeitet im Heartbeat mit Budget.
local function mark_outputs()
  local dirty = storage.deliveries and storage.deliveries.output_dirty
  if not dirty then return end
  for unit in pairs(storage.stations.by_unit) do dirty[unit] = true end
end

local function map()
  storage.network_paused = storage.network_paused or {}
  return storage.network_paused
end

--- Alles pausiert (Knopf in der Shortcut-Leiste, gilt für alle Netze)?
function Pause.all()
  return storage.paused_all == true
end

function Pause.set_all(paused)
  storage.paused_all = paused and true or nil
  mark_outputs()
end

--- Ist das Netz `name` an diesem Ort (Oberfläche + Team) pausiert – selbst oder weil alles pausiert ist?
function Pause.network(place, name)
  return storage.paused_all == true or map()[place .. "|" .. name] == true
end

--- Nur das Netz selbst (ohne „alles pausiert“), für den Knopf im Reiter Netzwerke.
function Pause.network_only(place, name)
  return map()[place .. "|" .. name] == true
end

function Pause.set_network(place, name, paused)
  map()[place .. "|" .. name] = paused and true or nil
  mark_outputs()
end

--- Pausiert – selbst oder über ihr Netz?
function Pause.station(station)
  if station.config.paused then return true end
  local stop = station.stop
  return stop ~= nil and stop.valid and Pause.network(Networks.place_of(stop), station.config.network)
end

return Pause
