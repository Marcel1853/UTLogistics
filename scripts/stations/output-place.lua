--- Where the job/depot output stands next to the train stop (station value `output_place`, GitHub #23):
---   1 = next to the train stop, away from the rail (3rd tile from the rail; default, as always),
---   2 = behind the train stop, 2nd tile from the rail,
---   3 = behind the train stop, right next to the rail.
--- With 2 and 3 the platform stays two tiles wide. "Behind" means: against the direction of travel.
local C = require("scripts.core.constants")

local Place = {}

-- direction of the train stop → vector away from the rail and vector to the back
local AWAY = {
  [defines.direction.north] = { 1, 0 }, [defines.direction.east] = { 0, 1 },
  [defines.direction.south] = { -1, 0 }, [defines.direction.west] = { 0, -1 },
}
local BACK = {
  [defines.direction.north] = { 0, 1 }, [defines.direction.east] = { -1, 0 },
  [defines.direction.south] = { 0, -1 }, [defines.direction.west] = { 1, 0 },
}

--- Point `away` tiles away from the rail and `back` tiles to the back, from the centre of the train stop.
local function point(stop, away, back)
  local a, b = AWAY[stop.direction] or AWAY[defines.direction.north], BACK[stop.direction] or BACK[defines.direction.north]
  local p = stop.position
  return { x = p.x + a[1] * away + b[1] * back, y = p.y + a[2] * away + b[2] * back }
end

--- Positions for the choice `place`, the best first. Default: right at the edge of the train stop (which is
--- 2 × 2), so 1.5 tiles next to it. If a rail is in the way, move outwards tile by tile and, if need be, to the
--- other side.
function Place.spots(stop, place)
  if place == 2 then return { point(stop, 0.5, 1.5) } end
  if place == 3 then return { point(stop, -0.5, 1.5) } end
  return { point(stop, 1.5, 0), point(stop, 2.5, 0), point(stop, 3.5, 0), point(stop, -1.5, 0) }
end

function Place.area(position)
  return { { position.x - 0.6, position.y - 0.6 }, { position.x + 0.6, position.y + 0.6 } }
end

--- Is the position behind the train stop free (no inserter, signal, pole, no other output)? The output itself
--- only collides with rails; so this asks whether an ordinary combinator could be built there (`manual`: the check
--- type `script` misses chests and inserters).
function Place.free(stop, position)
  local surface = stop.surface
  if surface.count_entities_filtered({ position = position, radius = 0.4, name = { C.station_output, C.depot_output } }) > 0 then
    return false
  end
  return surface.can_place_entity({ name = "constant-combinator", position = position, force = stop.force,
    build_check_type = defines.build_check_type.manual })
end

--- Is the ghost of the output waiting at the usual position although `place` is chosen? That is how a station comes
--- from a blueprint whose output could not move to the back when it was copied. Then take the ghost first (with its
--- wires); Place.move moves the output to the back afterwards.
function Place.ghost_waits(stop, place, name)
  local function ghosts(position)
    return stop.surface.count_entities_filtered({ area = Place.area(position), ghost_name = name })
  end
  return ghosts(Place.spots(stop, place)[1]) == 0 and ghosts(Place.spots(stop, 1)[1]) > 0
end

--- Move an existing output to the chosen position. It is moved, not rebuilt: that keeps the wires.
--- If the position is occupied, it stays where it is (`station.output_blocked` → hint in the station window).
--- Returns false if a ghost from a blueprint (with wires) is waiting at the new position: then the caller builds that.
function Place.move(station)
  local output, stop = station.output, station.stop
  local place = station.config.output_place or 1
  station.output_blocked = nil
  if not (output and output.valid and stop and stop.valid) or (station.output_place or 1) == place then return true end
  for _, position in ipairs(Place.spots(stop, place)) do
    if stop.surface.count_entities_filtered({ area = Place.area(position), ghost_name = output.name }) > 0 then return false end
    if (place == 1 or Place.free(stop, position)) and output.teleport(position, nil, false, false) then
      station.output_place = place
      return true
    end
  end
  station.output_blocked = true
  return true
end

return Place
