--- Pausieren (GitHub #10): Ein Netz oder eine einzelne Station bekommt keine neuen Lieferungen mehr. Laufende
--- Lieferungen fahren zu Ende, danach kommen die Züge ins Depot und bleiben dort, bis wieder eingeschaltet wird –
--- so lässt sich ein Netz leerfahren oder eine Station in Ruhe umbauen.
---   Station: Schalter `paused` im Stationsfenster (stations/fields.lua).
---   Netz:    storage.network_paused["<ort>|<netz>"] = true (Häkchen im Manager, Reiter Netzwerke).
local Networks = require("scripts.stations.networks")

local Pause = {}

local function map()
  storage.network_paused = storage.network_paused or {}
  return storage.network_paused
end

--- Ist das Netz `name` an diesem Ort (Oberfläche + Team) pausiert?
function Pause.network(place, name)
  return map()[place .. "|" .. name] == true
end

function Pause.set_network(place, name, paused)
  map()[place .. "|" .. name] = paused and true or nil
end

--- Pausiert – selbst oder über ihr Netz?
function Pause.station(station)
  if station.config.paused then return true end
  local stop = station.stop
  return stop ~= nil and stop.valid and Pause.network(Networks.place_of(stop), station.config.network)
end

return Pause
