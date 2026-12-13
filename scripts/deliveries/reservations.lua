--- Reservations of the deliveries: reserved at the provider until departure (outgoing), on the way
--- at the requester until unloading (incoming), plus trains per station (trains_at).
---
--- Second provider (map value "utl-multi-pickup"): `delivery.second = { unit, manifest, name,
--- released }` is the second loading stop. `delivery.manifest` stays the total amount; at the first
--- provider only its share is reserved (total minus the share of the second).
local Output = require("scripts.stations.output")
local Lamps = require("scripts.stations.lamps")
local Shares = require("scripts.deliveries.shares")
local Trail = require("scripts.deliveries.trail")

local Reservations = {}

function Reservations.add(map, unit, key, amount)
  Output.mark(unit) -- rewrite the job output of this station
  local by_key = map[unit]
  if not by_key then
    by_key = {}
    map[unit] = by_key
  end
  local value = (by_key[key] or 0) + amount
  if value <= 0 then
    by_key[key] = nil
    if next(by_key) == nil then map[unit] = nil end
  else
    by_key[key] = value
  end
end
local add = Reservations.add

function Reservations.count_train(unit, delta)
  local trains_at = storage.deliveries.trains_at
  local value = (trains_at[unit] or 0) + delta
  trains_at[unit] = value > 0 and value or nil
  Lamps.refresh_unit(unit) -- lamp: blue as long as a delivery to here is running
end
local count_train = Reservations.count_train

--- Reserved amount at the provider.
function Reservations.outgoing(unit, key)
  local by_key = storage.deliveries.outgoing[unit]
  return by_key and by_key[key] or 0
end

--- Amount on the way to the requester.
function Reservations.incoming(unit, key)
  local by_key = storage.deliveries.incoming[unit]
  return by_key and by_key[key] or 0
end

--- Trains that are on their way to this station or standing there.
function Reservations.trains_at(unit)
  return storage.deliveries.trains_at[unit] or 0
end

--- Share of the first provider: total minus the share of the second.
Reservations.first_share = Shares.first

--- Station where it is loading right now or to which the train goes next for loading.
function Reservations.pickup_unit(delivery)
  if delivery.leg == 2 and delivery.second then return delivery.second.unit end
  return delivery.provider
end

--- Book a new delivery.
function Reservations.book(delivery)
  local deliveries = storage.deliveries
  for key, amount in pairs(Reservations.first_share(delivery)) do add(deliveries.outgoing, delivery.provider, key, amount) end
  for key, amount in pairs(delivery.manifest) do add(deliveries.incoming, delivery.requester, key, amount) end
  Trail.add(delivery, "ordered", delivery.manifest)
  count_train(delivery.provider, 1)
  count_train(delivery.requester, 1)
  local second = delivery.second
  if second then
    for key, amount in pairs(second.manifest) do add(deliveries.outgoing, second.unit, key, amount) end
    count_train(second.unit, 1)
  end
end

--- Lower the manifest to `manifest` and update the reservations (dispatcher/trim.lua).
function Reservations.lower(delivery, manifest)
  for key, amount in pairs(delivery.manifest) do
    local less = amount - (manifest[key] or 0)
    add(storage.deliveries.outgoing, delivery.provider, key, -less)
    add(storage.deliveries.incoming, delivery.requester, key, -less)
  end
  delivery.manifest = manifest
  Trail.add(delivery, "lowered to the stock:", manifest)
end

--- Release the reservation at the (first) provider (once).
function Reservations.release_provider(delivery)
  if delivery.provider_released then return end
  for key, amount in pairs(Reservations.first_share(delivery)) do
    add(storage.deliveries.outgoing, delivery.provider, key, -amount)
  end
  delivery.provider_released = true
  count_train(delivery.provider, -1)
end

--- Release the reservation at the second provider (once).
function Reservations.release_second(delivery)
  local second = delivery.second
  if not second or second.released then return end
  second.released = true
  for key, amount in pairs(second.manifest) do add(storage.deliveries.outgoing, second.unit, key, -amount) end
  count_train(second.unit, -1)
end

--- Release "on the way" at the requester.
function Reservations.release_requester(delivery)
  for key, amount in pairs(delivery.manifest) do add(storage.deliveries.incoming, delivery.requester, key, -amount) end
  count_train(delivery.requester, -1)
end

return Reservations
