-- Self-test R55 (GitHub #23): place of the job output. Own surface, everything in one tick.
--   All four directions, all three places · wires stay attached when switching · place occupied → stays where it is ·
--   a ghost from a blueprint at the new place is taken over · depot output · switch off and on again.
local PlaceRound = {}

local W = defines.wire_connector_id
local OUT, DEPOT = "utl-station-output", "utl-depot-output"
-- direction → offset of the output from the centre of the train stop for place 1, 2, 3
local WANT = {
  [0] = { { 1.5, 0 }, { 0.5, 1.5 }, { -0.5, 1.5 } },
  [4] = { { 0, 1.5 }, { -1.5, 0.5 }, { -1.5, -0.5 } },
  [8] = { { -1.5, 0 }, { -0.5, -1.5 }, { 0.5, -1.5 } },
  [12] = { { 0, -1.5 }, { 1.5, -0.5 }, { 1.5, 0.5 } },
}

local function outputs(e, name)
  return e.surface.find_entities_filtered({ name = name or { OUT, DEPOT }, position = e.position, radius = 4 })
end

--- Is there exactly one output, and at place `place`? The combinator snaps to the tile centre (≤ 0.5 offset).
local function at(e, place, name)
  local found, want = outputs(e, name), WANT[e.direction][place]
  if #found ~= 1 or #outputs(e) ~= 1 then return false, #found .. " ausgaben" end
  local p = found[1].position
  local dx, dy = p.x - e.position.x, p.y - e.position.y
  return math.abs(dx - want[1]) <= 0.5 and math.abs(dy - want[2]) <= 0.5, serpent.line({ e.direction, place, dx, dy })
end

local function set(e, changes) return remote.call("utl", "configure_station", e.unit_number, changes) end

local function config_of(e)
  local info = remote.call("utl", "get_station", e.unit_number) --[[@as table]]
  return info.config
end

function PlaceRound.run(check)
  local s = game.create_surface("utl-selftest-r55")
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 5)
  s.force_generate_chunk_requests()
  local force = game.forces["player"]
  local n = 0
  local function stop(direction, tags)
    n = n + 1
    local x, y = -110 + n * 20, 1
    local vertical = direction == 0 or direction == 8
    local side = (direction == 0 or direction == 4) and 2 or -2
    for i = -8, 8, 2 do
      s.create_entity({ name = "straight-rail", position = vertical and { x, y + i } or { x + i, y }, direction = vertical and 0 or 4, force = force })
    end
    local position = vertical and { x + side, y } or { x, y + side }
    if tags then
      local ghost = s.create_entity({ name = "entity-ghost", inner_name = "utl-train-stop", position = position, direction = direction, force = force }) --[[@as LuaEntity]]
      ghost.tags = tags
      local _, revived = ghost.revive({ raise_revive = true })
      return revived --[[@as LuaEntity]]
    end
    return s.create_entity({ name = "utl-train-stop", position = position, direction = direction, force = force, raise_built = true }) --[[@as LuaEntity]]
  end

  local first
  for _, direction in ipairs({ 0, 4, 8, 12 }) do
    local e = stop(direction)
    first = first or e
    set(e, { mode = "station", provide = true, request = false, output = true })
    local fine, info = at(e, 1)
    check("R55 richtung " .. direction .. ": ohne umstellen wie bisher", fine, info)
    local output = outputs(e)[1]
    local pole = s.create_entity({ name = "small-electric-pole", position = { output.position.x + 3, output.position.y + 3 }, force = force }) --[[@as LuaEntity]]
    local wire = output.get_wire_connector(W.circuit_green, true)
    wire.connect_to(pole.get_wire_connector(W.circuit_green, true))
    for _, place in ipairs({ 2, 3, 1, 3 }) do
      set(e, { output_place = place })
      fine, info = at(e, place)
      check("R55 richtung " .. direction .. ": platz " .. place, fine, info)
      check("R55 richtung " .. direction .. ": kabel bleibt (" .. place .. ")", output.valid and wire.valid and wire.connection_count == 1)
    end
  end

  -- occupied: stays where it is; once the place is free, it moves up at the next switch
  set(first, { output_place = 1 })
  local p = first.position
  local box = s.create_entity({ name = "wooden-chest", position = { p.x + 0.5, p.y + 1.5 }, force = force }) --[[@as LuaEntity]]
  set(first, { output_place = 2 })
  local fine, info = at(first, 1)
  check("R55 platz belegt: ausgabe bleibt stehen", fine and box.valid, info)
  set(first, { output = false })
  check("R55 schalter aus: ausgabe weg", #outputs(first) == 0)
  set(first, { output = true })
  fine, info = at(first, 1)
  check("R55 belegt beim anlegen: gewohnter platz", fine, info)
  box.destroy()
  set(first, { provide_threshold = 7 })
  fine, info = at(first, 2)
  check("R55 platz wieder frei: rückt nach", fine, info)

  -- change the role: depot output at the same place
  set(first, { mode = "depot" })
  fine, info = at(first, 2, DEPOT)
  check("R55 depot-ausgabe am gewählten platz", fine, info)

  -- blueprint: the ghost of the output including its wire is already at the new place
  local e = stop(0)
  set(e, { mode = "station", provide = true, request = false, output = true })
  local ghost = s.create_entity({ name = "entity-ghost", inner_name = OUT, position = { e.position.x - 0.5, e.position.y + 1.5 }, force = force }) --[[@as LuaEntity]]
  local pole = s.create_entity({ name = "small-electric-pole", position = { e.position.x + 5, e.position.y + 5 }, force = force }) --[[@as LuaEntity]]
  ghost.get_wire_connector(W.circuit_red, true).connect_to(pole.get_wire_connector(W.circuit_red, true))
  set(e, { output_place = 3 })
  fine, info = at(e, 3)
  check("R55 geist am neuen platz übernommen", fine and not ghost.valid, info)
  check("R55 kabel des geists bleibt", pole.get_wire_connector(W.circuit_red, true).connection_count == 1)

  local far = stop(0)
  set(far, { mode = "station", provide = true, request = false, output = true })
  local out = outputs(far)[1]
  local pole2 = s.create_entity({ name = "small-electric-pole", position = { far.position.x + 8.5, far.position.y - 1.5 }, force = force }) --[[@as LuaEntity]]
  local w = out.get_wire_connector(W.circuit_green, true)
  w.connect_to(pole2.get_wire_connector(W.circuit_green, true))
  set(far, { output_place = 3 })
  check("R55 kabel bleibt auch über der reichweite", at(far, 3) and w.valid and w.connection_count == 1)

  -- blueprint with settings: the train stop wants place 3, the ghost of the output is still at the usual place
  local config = config_of(far)
  n = n + 1
  local x = -110 + n * 20
  n = n - 1
  -- the train stop snaps in at x + 3
  local old = s.create_entity({ name = "entity-ghost", inner_name = OUT, position = { x + 3 + 1.5, 1.5 }, force = force }) --[[@as LuaEntity]]
  local pole3 = s.create_entity({ name = "small-electric-pole", position = { x + 7.5, 4.5 }, force = force }) --[[@as LuaEntity]]
  old.get_wire_connector(W.circuit_red, true).connect_to(pole3.get_wire_connector(W.circuit_red, true))
  local copy = stop(0, { utl = config })
  remote.call("utl", "configure_station", copy.unit_number, {})
  fine, info = at(copy, 3)
  check("R55 blaupause: platz kommt mit, geist am alten platz rückt nach", fine and not old.valid, info)
  check("R55 blaupause: kabel kommt mit", pole3.get_wire_connector(W.circuit_red, true).connection_count == 1)

  -- value is capped
  set(e, { output_place = 99 })
  check("R55 wert auf 1 bis 3 begrenzt", config_of(e).output_place == 3)
end

return PlaceRound
