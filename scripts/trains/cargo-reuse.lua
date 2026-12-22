--- Reuse leftover cargo (GitHub #13): if a train with exactly one item is in the depot and a station
--- requests exactly this item right now, the train becomes free instead of going to the cleanup. The dispatcher then
--- only uses it for deliveries of this item; at the provider it only fills up (the loading condition counts the leftover).
--- If nobody requests the item, nothing special happens (cleanup or waiting in the depot).
local Util = require("scripts.lib.util")
local Pause = require("scripts.dispatcher.pause")

local CargoReuse = {}

--- Exactly one item on board? Returns its key ("item|name|quality" / "fluid|name|normal") or nil.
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

--- Does a (not paused) station request this item right now?
function CargoReuse.wanted(key)
  for _, station in pairs(storage.stations.by_unit) do
    local amount = station.request[key]
    if amount and amount > 0 and station.config.roles.requester and not Pause.station(station) then return true end
  end
  return false
end

--- Key of the item if the train may keep it for a delivery, otherwise nil.
function CargoReuse.applies(train)
  local key = CargoReuse.single(train)
  return key and CargoReuse.wanted(key) and key or nil
end

--- Does the train still carry exactly this one item (nothing else added, not empty)?
function CargoReuse.still(train, key)
  return CargoReuse.single(train) == key
end

return CargoReuse
