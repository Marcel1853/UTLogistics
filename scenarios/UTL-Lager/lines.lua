--- Scenario "UTL-Lager": parts for the example lines below the circular track. Every line
--- is a straight rail (74 tiles) with a depot in the middle, train stops facing east on the right and
--- facing west on the left, and a train locomotive – wagon – locomotive. Dimensions as in the Tips & tricks scenes
--- (tested there): a train at a train stop at x has its wagon 7–13 tiles behind it.
local Lines = {}

local W = defines.wire_connector_id
Lines.X0 = 74 -- centre of the lines (even number: rails are then on odd x as in the tips)

local surface, force

function Lines.use(s, f) surface, force = s, f end

local function entity(name, x, y, extra)
  local spec = { name = name, position = { Lines.X0 + x, y }, force = force }
  for k, v in pairs(extra or {}) do spec[k] = v end
  return surface.create_entity(spec)
end
Lines.entity = entity

function Lines.rails(line)
  for x = -37, 37, 2 do entity("straight-rail", x, line, { direction = 4 }) end
end

--- Train stop: facing east (`east`) south of the rail, facing west north of it.
function Lines.stop(line, name, x, east)
  local e = entity("utl-train-stop", x, line + (east and 2 or -2), { direction = east and 4 or 12, raise_built = true })
  e.backer_name = name
  return e
end

--- Columns of the wagon positions of a train stop (two inserters as in the tips).
function Lines.columns(x, east)
  if east then return { x - 10.5, x - 8.5 } end
  return { x + 8.5, x + 10.5 }
end

--- Power and wire to the train stop: pole next to the chests, pole in between towards the train stop.
--- Returns pole and pole in between (for red wires of the job output).
function Lines.power(stop, first_chest, line, south)
  local d = south and 1 or -1
  local cy = first_chest.position.y
  local cx = first_chest.position.x - Lines.X0
  local pole = entity("medium-electric-pole", cx - 1, cy + d)
  -- to the left of the pole so that there is room for outflows behind the chests
  local eei = entity("electric-energy-interface", cx - 3, cy + 2 * d)
  eei.power_production = 100000
  eei.electric_buffer_size = 1000000
  local relay = entity("medium-electric-pole", (cx + stop.position.x - Lines.X0) / 2, cy + d)
  local G = W.circuit_green
  first_chest.get_wire_connector(G, true).connect_to(pole.get_wire_connector(G, true))
  pole.get_wire_connector(G, true).connect_to(relay.get_wire_connector(G, true))
  relay.get_wire_connector(G, true).connect_to(stop.get_wire_connector(G, true))
  return pole, relay
end

--- Chests with inserters at the wagon position. `load` = chest → wagon, otherwise wagon → chest.
--- `kind`: "steel-chest" or "infinity-chest"; `fill` = { item = amount } per chest (infinity chest:
--- filter, steel chest: contents); `void` = infinity chest that destroys everything.
function Lines.bay(stop, line, xs, load, kind, fill, void)
  local south = stop.position.y > line
  local y = line + (south and 1.5 or -1.5)
  local chest_y = y + (south and 1 or -1)
  local chests, inserters = {}, {}
  for i, x in ipairs(xs) do
    inserters[i] = entity("bulk-inserter", x, y, { direction = load == south and 8 or 0 })
    local chest = entity(kind, x, chest_y)
    local f = fill and (fill[i] or fill[1])
    if f and kind == "infinity-chest" then
      local filters = {}
      for name, count in pairs(f) do filters[#filters + 1] = { index = #filters + 1, name = name, count = count, mode = "at-least" } end
      chest.infinity_container_filters = filters
    elseif f then
      for name, count in pairs(f) do chest.insert({ name = name, count = count }) end
    elseif void then
      chest.remove_unfiltered_items = true
    end
    if chests[i - 1] then
      chests[i - 1].get_wire_connector(W.circuit_green, true).connect_to(chest.get_wire_connector(W.circuit_green, true))
    end
    chests[i] = chest
  end
  local pole, relay = Lines.power(stop, chests[1], line, south)
  return { chests = chests, inserters = inserters, pole = pole, relay = relay, south = south, chest_y = chest_y }
end

--- Outflow behind every chest (slow inserter into a chest that destroys everything).
function Lines.drains(bay)
  local d = bay.south and 1 or -1
  for _, chest in ipairs(bay.chests) do
    local x = chest.position.x - Lines.X0
    entity("inserter", x, bay.chest_y + d, { direction = bay.south and 0 or 8 })
    local void = entity("infinity-chest", x, bay.chest_y + 2 * d)
    void.remove_unfiltered_items = true
  end
end

--- Train locomotive – wagon – locomotive with enough coal for the scenario (the lines have no fuel station).
function Lines.train(line, x, depot_name)
  local l1 = entity("locomotive", x, line, { direction = 4 })
  local wagon = surface.create_entity({ name = "cargo-wagon", position = { l1.position.x - 7, line }, direction = 4, force = force })
  local l2 = surface.create_entity({ name = "locomotive", position = { wagon.position.x - 7, line }, direction = 12, force = force })
  l1.insert({ name = "coal", count = 150 })
  l2.insert({ name = "coal", count = 150 })
  local schedule = l1.train.get_schedule()
  schedule.add_record({ station = depot_name, wait_conditions = { { type = "inactivity", ticks = 120 } } })
  schedule.go_to_station(1)
  return l1.train, wagon
end

return Lines
