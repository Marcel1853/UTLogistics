--- Scenario "UTL-Planeten-Test": the network from "UTL-Netzverbund" (2 × 2 city blocks, 8 trains,
--- star iron + copper + coal, stone alone) on Nauvis, Vulcanus and Gleba. All stations and
--- depots have the same names everywhere: to check the planet selection in the UTL Manager.
--- Needs Space Age. A scenario cannot be hidden without Space Age – then it builds
--- nothing and only says so.
--- Aquilo (trains freeze without heating) and Fulgora (lightning) are left out on purpose.
--- It is built in the first tick – scenario scripts run before the mods.
local Verbund = require("__UTLogistics__/scenarios/UTL-Netzverbund/netzverbund")
local Sandbox = require("__UTLogistics__/scripts/lib/sandbox")

local AREA = { { -40, -40 }, { 808, 808 } } -- building area of the network (2 × 224 + margin) with a reserve
local PLANETS = { "nauvis", "vulcanus", "gleba" }

--- Surfaces that are built on.
local function surfaces()
  local list = {}
  for _, name in ipairs(PLANETS) do
    local planet = game.planets[name]
    if planet then list[#list + 1] = planet.surface or planet.create_surface() end
  end
  return list
end

--- Make room: lab tiles, remove everything except players, no enemies nearby.
--- On another planet the lab tiles have no effect when the surface is created
--- (the surface has the map settings of the planet), and clearing the rocks over
--- 848 × 848 tiles takes forever. So delete the chunks there and generate them again with lab tiles;
--- on Nauvis it is only cleared because the player stands there.
--- Get rid of enemies: peaceful mode is not enough – on Vulcanus demolishers come from their
--- territories, and chunks generated later bring new enemies. So: do not create enemies any
--- more, remove existing ones and clear the territories of the chunks.
local function no_enemies(surface, area)
  for _, e in pairs(surface.find_entities_filtered({ force = "enemy", area = area })) do
    if e.valid then e.destroy() end
  end
end

local function clear_territories(surface)
  local chunks = {}
  for chunk in surface.get_chunks() do chunks[#chunks + 1] = { x = chunk.x, y = chunk.y } end
  if #chunks > 0 then surface.clear_territory_for_chunks(chunks) end
end

local function clear(surface)
  log("[PLANETEN] " .. surface.name .. ": Gelände vorbereiten …")
  surface.generate_with_lab_tiles = true
  surface.always_day = true
  surface.peaceful_mode = true
  surface.no_enemies_mode = true
  if surface.name ~= "nauvis" then
    for chunk in surface.get_chunks() do
      surface.delete_chunk({ x = chunk.x, y = chunk.y })
    end
    surface.request_to_generate_chunks({ 384, 384 }, 14)
    surface.force_generate_chunk_requests()
    no_enemies(surface)
    clear_territories(surface)
    log("[PLANETEN] " .. surface.name .. ": Platz ist frei (leer erzeugt)")
    return
  end

  surface.request_to_generate_chunks({ 384, 384 }, 14)
  surface.force_generate_chunk_requests()
  local tiles = {}
  for x = AREA[1][1], AREA[2][1] - 1 do
    for y = AREA[1][2], AREA[2][2] - 1 do
      tiles[#tiles + 1] = { name = (x + y) % 2 == 0 and "lab-dark-1" or "lab-dark-2", position = { x, y } }
    end
  end
  surface.set_tiles(tiles, true, false, false, false)
  -- only what is in the way (trees, rocks, cliffs), not every little thing
  for _, e in pairs(surface.find_entities_filtered({ area = AREA,
    type = { "tree", "simple-entity", "cliff", "fish", "plant", "unit", "unit-spawner", "turret" } })) do
    if e.valid then e.destroy() end
  end
  for _, e in pairs(surface.find_entities_filtered({ force = "enemy", position = { 384, 384 }, radius = 1500 })) do
    if e.valid then e.destroy() end
  end
  log("[PLANETEN] " .. surface.name .. ": Platz ist frei")
end

local function place(player)
  if storage.no_space_age then
    player.print({ "utl-planeten-test.needs-space-age" })
    return
  end
  local surface = game.surfaces["nauvis"]
  if not storage.start then return end
  player.teleport(surface.find_non_colliding_position("character", storage.start, 20, 1) or storage.start, surface)
  player.cheat_mode = true
  player.print({ "utl-planeten-test.welcome", table.concat(storage.names or {}, ", ") })
end

local function setup()
  script.on_nth_tick(1, nil)
  if not script.active_mods["space-age"] then
    storage.no_space_age = true
    for _, player in pairs(game.players) do place(player) end
    return
  end
  local force = game.forces["player"]
  force.research_all_technologies() -- test: everything researched (the planets too)
  game.map_settings.enemy_expansion.enabled = false
  storage.names = {}
  for _, surface in ipairs(surfaces()) do
    clear(surface)
    local built = Verbund.setup(surface.name)
    force.chart(surface, AREA)
    storage.names[#storage.names + 1] = surface.name
    if surface.name == "nauvis" then storage.start = built.start end
    log(("[PLANETEN] %s: %d Stationen, %d Züge"):format(surface.name, #built.stations, #built.trains))
  end
  for _, player in pairs(game.players) do place(player) end
end

-- mod update: research new technologies as well, all players in cheat mode
script.on_configuration_changed(Sandbox.refresh)
script.on_init(function() script.on_nth_tick(1, setup) end)
script.on_load(function()
  if not storage.start and not storage.no_space_age then script.on_nth_tick(1, setup) end
end)
-- chunks generated later (player drives around, radar) also without enemies and without a territory
script.on_event(defines.events.on_chunk_generated, function(event)
  local surface = event.surface
  if not (storage.start and surface.valid and surface.no_enemies_mode) then return end
  no_enemies(surface, event.area)
  surface.clear_territory_for_chunks({ event.position })
end)

script.on_event(defines.events.on_player_created, function(event)
  local player = game.get_player(event.player_index)
  if player then place(player) end
end)
