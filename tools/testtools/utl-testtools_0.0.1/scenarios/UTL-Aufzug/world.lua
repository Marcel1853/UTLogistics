--- Layout per side of the space elevator: a one-way loop from the exit (east) back to the
--- entrance (west), with depots at the top (facing west) and provider/requester at the bottom (facing
--- east, right in front of the elevator). Trains only drive in a circle – turning around is not needed.
---
---      ┌──────── depots ◄───────────┐
---      │                            │
---      └─► requester ─► provider ─► [elevator] ─► exit ┘
local Track = require("__utl-testtools__/scenarios/UTL-Aufzug/track")

local World = {}

local TOP = 90 -- straight pieces at the top (2 tiles each)
local SIDE = 14 -- straight pieces to the north or south (across the elevator)
local STATION = 18 -- straight pieces in front of every train stop (train with 4 vehicles = 28 tiles)

--- Entrance and exit of the elevator: the open rail ends at the western and eastern edge.
function World.elevator_ends(surface, center)
  local entrance, exit = nil, nil
  for _, e in pairs(Track.open_ends(surface, center, 14)) do
    local p = e.location.position
    if p.x < center.x - 9 then entrance = e elseif p.x > center.x + 9 then exit = e end
  end
  return entrance, exit
end

--- Build the loop. `layout` = { top = { names of the depots }, bottom = { names of the stations } }.
--- Returns { stops = { { name, stop } … }, ok = bool, info = text }.
function World.loop(surface, force, center, planner, layout)
  local entrance, exit = World.elevator_ends(surface, center)
  if not (entrance and exit) then return { stops = {}, ok = false, info = "Aufzug-Gleisenden nicht gefunden" } end
  local w = Track.walker(exit, surface, force, planner)
  local stops = {}
  local function fail(where) return { stops = stops, ok = false, info = where .. " (gebaut " .. w.built .. ")" } end
  if not Track.straight(w, 4) then return fail("Ausfahrt") end
  Track.signal(w)
  if not Track.turn(w, -1) then return fail("Kurve nach Norden") end
  if not Track.straight(w, SIDE) then return fail("nach Norden") end
  Track.signal(w)
  if not Track.turn(w, -1) then return fail("Kurve nach Westen") end
  local used = 0
  for _, name in ipairs(layout.top) do
    if not Track.straight(w, STATION) then return fail("oben vor " .. name) end
    used = used + STATION
    stops[#stops + 1] = { name = name, stop = Track.stop(w, name) }
    Track.signal(w)
  end
  if not Track.straight(w, TOP - used) then return fail("oben") end
  if not Track.turn(w, -1) then return fail("Kurve nach Süden") end
  if not Track.straight(w, SIDE) then return fail("nach Süden") end
  Track.signal(w)
  if not Track.turn(w, -1) then return fail("Kurve nach Osten") end
  if math.abs(w.e.location.position.y - entrance.location.position.y) > 0.01 then
    return fail("Höhe passt nicht: " .. w.e.location.position.y .. " statt " .. entrance.location.position.y)
  end
  for _, name in ipairs(layout.bottom) do
    if not Track.straight(w, STATION) then return fail("unten vor " .. name) end
    stops[#stops + 1] = { name = name, stop = Track.stop(w, name) }
    Track.signal(w)
  end
  if not Track.close(w, entrance, 200) then return fail("Anschluss an die Einfahrt") end
  return { stops = stops, ok = true, info = "gebaut " .. w.built }
end

--- Train (locomotive – 2 wagons – locomotive) at a depot stop at the top (facing west), schedule: depot.
function World.train(stop, fuel)
  local surface, force = stop.surface, stop.force
  local y = stop.position.y + 2 -- rail below the train stop (to the right of facing west = north)
  local x = stop.position.x
  local l1 = surface.create_entity({ name = "locomotive", position = { x + 4, y }, direction = defines.direction.west, force = force })
  if not l1 then return nil end
  surface.create_entity({ name = "cargo-wagon", position = { x + 11, y }, direction = defines.direction.west, force = force })
  surface.create_entity({ name = "cargo-wagon", position = { x + 18, y }, direction = defines.direction.west, force = force })
  local l2 = surface.create_entity({ name = "locomotive", position = { x + 25, y }, direction = defines.direction.east, force = force })
  for _, loco in pairs({ l1, l2 }) do if loco then loco.insert({ name = fuel, count = 50 }) end end
  local train = l1.train
  local schedule = train.get_schedule()
  schedule.add_record({ station = stop.backer_name, wait_conditions = { { type = "inactivity", ticks = 300 } } })
  schedule.go_to_station(1)
  train.manual_mode = false
  return train
end

--- Inserters and chests at the wagons of a train that stops at `stop` (once per train stop).
--- `load` = true: infinity chest with `item` → wagon; otherwise wagon → chest that destroys everything.
--- The side opposite the train stop stays free for inserters; power from an energy interface.
function World.dock(stop, train, load, item)
  local surface, force = stop.surface, stop.force
  local rail_y = stop.position.y + (stop.direction == defines.direction.east and -2 or 2)
  local side = stop.direction == defines.direction.east and -1 or 1 -- opposite the train stop
  local built = 0
  local last_pole = nil
  for _, wagon in pairs(train.cargo_wagons) do
    local cx = math.floor(wagon.position.x) + 0.5
    for _, dx in pairs({ -2, 0, 2 }) do
      local ix, iy = cx + dx, rail_y + side * 1.5
      local chest = surface.create_entity({ name = "infinity-chest", position = { ix, rail_y + side * 2.5 }, force = force })
      local arm = surface.create_entity({ name = "bulk-inserter", position = { ix, iy }, force = force })
      if chest and arm then
        -- turn the inserter so that it drops in the right direction
        local drops_to_rail = (arm.drop_position.y - iy) * side < 0
        if drops_to_rail ~= load then arm.direction = (arm.direction + 8) % 16 end
        if load then
          chest.set_infinity_container_filter(1, { name = item, count = 1000, mode = "exactly", index = 1 })
        else
          chest.remove_unfiltered_items = true
        end
        built = built + 1
      end
    end
    -- Power: medium pole next to the inserters, one energy interface at the first wagon. Poles placed by
    -- the script do not connect by themselves – draw the copper wire to the previous pole explicitly.
    local pole = surface.create_entity({ name = "medium-electric-pole", position = { cx + 4, rail_y + side * 1.5 }, force = force })
    if pole and last_pole then
      pole.get_wire_connector(defines.wire_connector_id.pole_copper, true)
        .connect_to(last_pole.get_wire_connector(defines.wire_connector_id.pole_copper, true))
    end
    last_pole = pole or last_pole
  end
  local first = train.cargo_wagons[1]
  if first then
    surface.create_entity({ name = "electric-energy-interface", force = force,
      position = { math.floor(first.position.x) + 5, rail_y + side * 4 } })
  end
  return built
end

return World
