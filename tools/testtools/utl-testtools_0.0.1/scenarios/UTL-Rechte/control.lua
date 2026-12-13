--- Scenario "UTL-Rechte" (graphical test of the manager tab "Permissions", tools/testtools.sh UTL-Rechte):
--- one track with three UTL train stops in two networks ("Nord", "Süd") on Nauvis. The tool mod runs the
--- sequence (control.lua, rechte()) as soon as the train stop "RECHTE-A" is there.
local function build()
  local surface = game.surfaces["nauvis"]
  local force = game.forces["player"]
  force.technologies["utl-networks-1"].researched = true -- linking needs a limit ≥ 1
  surface.request_to_generate_chunks({ 0, 0 }, 3)
  surface.force_generate_chunk_requests()
  local area = { { -20, -50 }, { 20, 50 } }
  for _, entity in pairs(surface.find_entities_filtered({ area = area })) do
    if entity.valid and entity.type ~= "character" then entity.destroy() end
  end
  local tiles = {}
  for x = -20, 20 do for y = -50, 50 do tiles[#tiles + 1] = { name = "concrete", position = { x, y } } end end
  surface.set_tiles(tiles)
  for y = -40, 40, 2 do
    surface.create_entity({ name = "straight-rail", position = { 1, y }, direction = defines.direction.north, force = force })
  end
  local function stop(name, y, network, mode)
    local e = surface.create_entity({ name = "utl-train-stop", position = { 3, y }, direction = defines.direction.north,
      force = force, raise_built = true })
    e.backer_name = name
    remote.call("utl", "configure_station", e.unit_number, { mode = mode, network = network })
    return e
  end
  stop("RECHTE-A", -30, "Nord", "depot")
  stop("RECHTE-B", 0, "Nord", "station")
  stop("RECHTE-C", 30, "Süd", "station")
end

script.on_init(build)
