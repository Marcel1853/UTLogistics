--- Restladung wiederverwenden (GitHub #13): Steht ein Zug mit genau einer Ware im Depot und fordert gerade eine
--- Station genau diese Ware an, wird er frei statt ins Cleanup zu fahren. Der Dispatcher nimmt ihn dann nur für
--- Lieferungen dieser Ware; am Anbieter lädt er nur noch auf (die Ladebedingung zählt die Restladung mit).
--- Fordert niemand die Ware an, bleibt alles wie bisher (Cleanup bzw. Warten im Depot).
local Util = require("scripts.lib.util")
local Pause = require("scripts.dispatcher.pause")

local CargoReuse = {}

--- Genau eine Ware an Bord? Liefert ihren Schlüssel ("item|name|qualität" / "fluid|name|normal") oder nil.
function CargoReuse.single(train)
  local key = nil
  for _, entry in pairs(train.get_contents()) do
    if key then return nil end
    key = Util.signal_key({ type = "item", name = entry.name, quality = entry.quality })
  end
  for name in pairs(train.get_fluid_contents()) do
    if key then return nil end
    key = Util.signal_key({ type = "fluid", name = name })
  end
  return key
end

--- Fordert gerade eine (nicht pausierte) Station diese Ware an?
function CargoReuse.wanted(key)
  for _, station in pairs(storage.stations.by_unit) do
    local amount = station.request[key]
    if amount and amount > 0 and station.config.roles.requester and not Pause.station(station) then return true end
  end
  return false
end

--- Schlüssel der Ware, wenn der Zug sie für eine Lieferung behalten darf, sonst nil.
function CargoReuse.applies(train)
  local key = CargoReuse.single(train)
  return key and CargoReuse.wanted(key) and key or nil
end

--- Hat der Zug noch genau diese eine Ware geladen (nichts anderes dazu, nicht leer)?
function CargoReuse.still(train, key)
  return CargoReuse.single(train) == key
end

return CargoReuse
