--- Room at a train stop for another train (fuel station, cleanup, depot).
--- Both limits apply, as far as set: "max. trains" of the station (UTL) and the train limit of the
--- stop (vanilla). Counted are trains there or on their way there (`trains_count`) and
--- trains that UTL sends via a rail waypoint – the game does not count those (Pending).
local Capacity = {}

local NO_LIMIT = 4294967295 -- trains_limit with the train limit switched off (highest uint32)

--- `heading` = Pending.counts(); `default` = limit if neither "max. trains" nor a train limit is
--- set (nil = unlimited; depots: 1, one train per depot stop); `extra` = further trains that are
--- on their way there.
function Capacity.has_room(stop, cfg, heading, default, extra)
  local limit = stop.trains_limit
  if not limit or limit >= NO_LIMIT then limit = nil end
  local max_trains = cfg.max_trains or 0
  if max_trains > 0 then limit = limit and math.min(limit, max_trains) or max_trains end
  limit = limit or default
  if not limit then return true end
  return stop.trains_count + (heading[stop.unit_number] or 0) + (extra or 0) < limit
end

--- Fuel station with "Provide fuel": delivery trains on their way to this station that are not there yet (the one at
--- the stop is already in `trains_count`). That way refuelling and collecting trains share the places. Otherwise 0.
function Capacity.deliveries_heading(station)
  if not station.config.fuel_provide or not station.config.roles.fuel then return 0 end
  local deliveries = storage.deliveries
  local count = (deliveries.trains_at[station.unit] or 0) - (deliveries.at_station[station.unit] and 1 or 0)
  return math.max(0, count)
end

return Capacity
