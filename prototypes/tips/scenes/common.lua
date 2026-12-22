-- Shared parts of the Tips & tricks scenes (init code as text, runs in the simulation with
-- UTL active; tools/tipstest runs the same text in a normal world).
-- Layout: horizontal rail, depot in the middle, provider on the right (chest → inserter → wagon),
-- requester on the left (wagon → inserter → chest that destroys everything). Train: locomotive – wagon – locomotive.

local COMMON = [[
local s = game.surfaces[1]
local force = game.forces.player
local W = defines.wire_connector_id
force.bulk_inserter_capacity_bonus = 11 -- fast loading/unloading so that the scene stays short
if game.simulation then
  game.simulation.camera_position = { 0, 1 }
  game.simulation.camera_zoom = 0.75
end
-- AREA and LINES can be set before COMMON (several rail lines, larger section)
AREA = AREA or { { -42, -14 }, { 42, 16 } }
LINES = LINES or { 1 }
for _, e in pairs(s.find_entities_filtered({ area = AREA })) do
  if e.type ~= "character" then e.destroy() end
end
s.build_checkerboard(AREA)
for _, line in ipairs(LINES) do
  for x = -37, 37, 2 do s.create_entity({ name = "straight-rail", position = { x, line }, direction = 4, force = force }) end
end

local function stop(name, x, east, vanilla, line)
  line = line or 1
  local e = s.create_entity({ name = vanilla and "train-stop" or "utl-train-stop", position = { x, line + (east and 2 or -2) },
    direction = east and 4 or 12, force = force, raise_built = true })
  e.backer_name = name
  return e
end

-- combinator for a normal train stop: output connected by wire to the train stop
local function combinator(st, dx)
  local c = s.create_entity({ name = "utl-station-combinator", position = { st.position.x + dx, st.position.y }, direction = 4,
    force = force, raise_built = true })
  c.get_wire_connector(W.combinator_output_green, true).connect_to(st.get_wire_connector(W.circuit_green, true))
  return c
end

-- Inserters at the wagon position; `load` = chest → wagon, otherwise wagon → chest (destroys everything
-- except coal, with `store` a steel chest that fills up). `item` is a name or a list of names.
-- Chests connected by wire to `target` (train stop or combinator input).
local function equip(xs, y, load, item, target, store, line)
  line = line or 1
  local chest_y = y + (y > line and 1 or -1)
  local first
  for n, x in ipairs(xs) do
    local inserter = s.create_entity({ name = "bulk-inserter", position = { x, y }, direction = load == (y > line) and 8 or 0,
      force = force })
    if not load then
      -- Unloading: never take coal – if a locomotive is in front of the inserter (start, depot), it would
      -- otherwise pull out its fuel
      inserter.use_filters = true
      inserter.inserter_filter_mode = "blacklist"
      inserter.set_filter(1, { name = "coal" })
    end
    local chest = s.create_entity({ name = store and "steel-chest" or "infinity-chest", position = { x, chest_y }, force = force })
    if load then
      -- several items: one chest each (from a mixed chest an inserter would only take one kind)
      local names = type(item) == "table" and item or { item }
      chest.infinity_container_filters = { { index = 1, name = names[(n - 1) % #names + 1], count = 1000, mode = "at-least" } }
    elseif not store then
      chest.remove_unfiltered_items = true
    end
    if first then
      first.get_wire_connector(W.circuit_green, true).connect_to(chest.get_wire_connector(W.circuit_green, true))
    else
      first = chest
    end
  end
  if target then
    -- wire reach is limited: a pole in the middle passes the signal on
    local tp = target.owner.position
    local relay = s.create_entity({ name = "medium-electric-pole",
      position = { math.floor((first.position.x + tp.x) / 2) + 0.5, chest_y + (y > line and 1 or -1) }, force = force })
    first.get_wire_connector(W.circuit_green, true).connect_to(relay.get_wire_connector(W.circuit_green, true))
    relay.get_wire_connector(W.circuit_green, true).connect_to(target)
  end
  local pole_y = chest_y + (y > line and 1 or -1)
  s.create_entity({ name = "medium-electric-pole", position = { xs[1] - 1, pole_y }, force = force })
  local eei = s.create_entity({ name = "electric-energy-interface", position = { xs[1] - 1, pole_y + (y > line and 2 or -2) },
    force = force })
  eei.power_production = 100000
  eei.electric_buffer_size = 1000000
end

-- Display panel with an explanation above it. A display panel only knows fixed text, and the language of the
-- player is not known yet while building – so rendering.draw_text draws the text from
-- the locale file (utl-sign.<key>), that way it appears correctly in every language.
local function sign(x, y, key, icon, param)
  if not s.can_place_entity({ name = "display-panel", position = { x, y }, force = force }) then return nil end
  local panel = s.create_entity({ name = "display-panel", position = { x, y }, force = force })
  if not panel then return nil end
  if icon then panel.display_panel_icon = icon end
  rendering.draw_text({ text = { "utl-sign." .. key, param }, surface = s, target = { x, y - 0.6 },
    color = { 1, 1, 1 }, scale = 1, scale_with_zoom = true, font = "default-bold", alignment = "center",
    vertical_alignment = "bottom", use_rich_text = true })
  return panel
end

-- Test player with a camera; `steps` = { { seconds, function }, … } runs as a loop (story library
-- from the game, as in the vanilla tips); with `once` only once.
local function show(steps, once)
  if not game.simulation then return end
  require("__core__/lualib/story")
  player = game.simulation.create_test_player({ name = "UTL" })
  player.teleport({ 0, 6 })
  game.simulation.camera_player = player
  game.simulation.camera_position = { 0, 1 }
  game.simulation.camera_alt_info = true
  game.simulation.camera_player_cursor_position = player.position
  if not steps then return end
  local story = { { name = "start", condition = story_elapsed_check(1) } }
  for _, step in ipairs(steps) do
    story[#story + 1] = { condition = step[3] or story_elapsed_check(step[1]), action = step[2] }
  end
  if not once then
    story[#story + 1] = { condition = story_elapsed_check(1), action = function() story_jump_to(storage.story, "start") end }
  end
  tip_story_init({ story })
end

local function close() remote.call("utl", "close_windows", player.index) end

local function train(x, coal, coal_back, line)
  line = line or 1
  -- every part 7 tiles behind the actual position of the previous one (Factorio adjusts wagons
  -- on horizontal rails when placing them) – then they couple by themselves
  local l1 = s.create_entity({ name = "locomotive", position = { x, line }, direction = 4, force = force })
  local wagon = s.create_entity({ name = "cargo-wagon", position = { l1.position.x - 7, line }, direction = 4, force = force })
  local l2 = s.create_entity({ name = "locomotive", position = { wagon.position.x - 7, line }, direction = 12, force = force })
  l1.insert({ name = "coal", count = coal })
  l2.insert({ name = "coal", count = coal_back or coal })
  local schedule = l1.train.get_schedule()
  schedule.add_record({ station = DEPOT_NAME or "Depot", wait_conditions = { { type = "inactivity", ticks = 120 } } })
  schedule.go_to_station(1)
  return l1.train
end
]]

local SIMPLE = [[
local depot = stop("Depot", -3, true, VANILLA)
local provider = stop("Anbieter", 29, true, VANILLA)
local requester = stop("Abnehmer", -29, false, VANILLA)
d_unit, p_unit, r_unit = depot.unit_number, provider.unit_number, requester.unit_number
local p_target = provider.get_wire_connector(W.circuit_green, true)
local r_target = requester.get_wire_connector(W.circuit_green, true)
if VANILLA then
  local dc, pc, rc = combinator(depot, -3), combinator(provider, -3), combinator(requester, 3)
  d_unit, p_unit, r_unit = dc.unit_number, pc.unit_number, rc.unit_number
  p_target = pc.get_wire_connector(W.combinator_input_green, true)
  r_target = rc.get_wire_connector(W.combinator_input_green, true)
end
equip({ 18.5, 20.5 }, 2.5, true, "iron-plate", p_target)
equip({ -18.5, -20.5 }, -0.5, false, nil, r_target)
remote.call("utl", "configure_station", d_unit, { mode = "depot" })
remote.call("utl", "configure_station", p_unit, { mode = "station", provide = true, request = false, provide_threshold = 100 })
remote.call("utl", "configure_station", r_unit, { mode = "station", provide = false, request = true, request_threshold = 100 })
remote.call("utl", "set_request", r_unit, 1, { type = "item", name = "iron-plate" }, 200)
]]

local FUEL = [[
local fuel = stop("Tankstelle", 13, true, false)
remote.call("utl", "configure_station", fuel.unit_number, { mode = "fuel" })
s.create_entity({ name = "bulk-inserter", position = { 10.5, 2.5 }, direction = 8, force = force })
local coal = s.create_entity({ name = "infinity-chest", position = { 10.5, 3.5 }, force = force })
coal.infinity_container_filters = { { index = 1, name = "coal", count = 50, mode = "at-least" } }
s.create_entity({ name = "medium-electric-pole", position = { 9.5, 4.5 }, force = force })
local eei = s.create_entity({ name = "electric-energy-interface", position = { 9.5, 6.5 }, force = force })
eei.power_production = 100000
eei.electric_buffer_size = 1000000
-- rear locomotive: is at the fuel station at x ≈ -4; the inserter at -1.5 only reaches it there
-- (at the start and in the depot there is no locomotive next to it)
s.create_entity({ name = "bulk-inserter", position = { -1.5, 2.5 }, direction = 8, force = force })
local coal_back = s.create_entity({ name = "infinity-chest", position = { -1.5, 3.5 }, force = force })
coal_back.infinity_container_filters = { { index = 1, name = "coal", count = 50, mode = "at-least" } }
s.create_entity({ name = "medium-electric-pole", position = { -0.5, 4.5 }, force = force })
local eei_back = s.create_entity({ name = "electric-energy-interface", position = { 1, 6 }, force = force })
eei_back.power_production = 100000
eei_back.electric_buffer_size = 1000000
]]

local CLEANUP = [[
local cleanup = stop("Cleanup", 13, true, false)
c_unit = cleanup.unit_number
remote.call("utl", "configure_station", c_unit, { mode = "cleanup" })
equip({ 3.5 }, 2.5, false, nil, nil)
]]

local CLEANUP_RETURN = [[
-- The job output needs "UTL: Loading control"; nothing is researched in the tips world.
force.technologies["utl-loading-control"].researched = true
local cleanup = stop("Cleanup", 13, true, false)
c_unit = cleanup.unit_number
-- small provide threshold: the rest in the cleanup is only a few hundred plates
remote.call("utl", "configure_station", c_unit, { mode = "cleanup", cleanup = { offer = "first" }, provide_threshold = 50 })
remote.call("utl", "set_request", r_unit, 1, { type = "item", name = "copper-plate" }, 200)
local LOADING = { type = "virtual", name = "utl-loading" }
local function switched(x, direction, comparator)
  local e = s.create_entity({ name = "bulk-inserter", position = { x, 2.5 }, direction = direction, force = force })
  local cb = e.get_or_create_control_behavior()
  cb.circuit_enable_disable = true
  cb.circuit_condition = { first_signal = LOADING, comparator = comparator, constant = 0 }
  return e, cb
end
local unloader = switched(1.5, 0, "=")                -- greift vom Wagen (Norden)
local loader, loader_cb = switched(3.5, 8, ">")        -- takes from the chest (south)
loader_cb.circuit_set_filters = true                  -- only the ordered item (copper)
s.create_entity({ name = "bulk-inserter", position = { 2.5, 3.5 }, direction = 12, force = force }) -- chest → chest
-- wires only reach 9 tiles: chests → pole → pole in between → train stop
local pole = s.create_entity({ name = "medium-electric-pole", position = { 2.5, 4.5 }, force = force })
local relay = s.create_entity({ name = "medium-electric-pole", position = { 8.5, 4.5 }, force = force })
local G = W.circuit_green
local target = pole.get_wire_connector(G, true)
for _, x in ipairs({ 1.5, 3.5 }) do
  local chest = s.create_entity({ name = "steel-chest", position = { x, 3.5 }, force = force })
  chest.get_wire_connector(G, true).connect_to(target)
  target = chest.get_wire_connector(G, true)
end
pole.get_wire_connector(G, true).connect_to(relay.get_wire_connector(G, true))
relay.get_wire_connector(G, true).connect_to(cleanup.get_wire_connector(G, true))
local eei = s.create_entity({ name = "electric-energy-interface", position = { 2.5, 6.5 }, force = force })
eei.power_production = 100000
eei.electric_buffer_size = 1000000
-- UTL creates the output a moment after configuring: then red to both inserters
local R = defines.wire_connector_id.circuit_red
local wired = false
script.on_nth_tick(41, function()
  if not wired then
    local output = s.find_entities_filtered({ name = "utl-station-output", position = cleanup.position, radius = 5 })[1]
    if not output then return end
    output.get_wire_connector(R, true).connect_to(relay.get_wire_connector(R, true))
    relay.get_wire_connector(R, true).connect_to(pole.get_wire_connector(R, true))
    pole.get_wire_connector(R, true).connect_to(loader.get_wire_connector(R, true))
    loader.get_wire_connector(R, true).connect_to(unloader.get_wire_connector(R, true))
    wired = true
    if game.simulation then script.on_nth_tick(41, nil) end
  elseif not game.simulation then
    -- only for tools/tipstest: what does the train leave the cleanup with, and what is in the chests afterwards?
    for _, d in pairs(remote.call("utl", "get_deliveries")) do
      if d.provider == c_unit and d.state == "to_requester" and not logged_cleanup then
        logged_cleanup = true
        local t = game.train_manager.get_train_by_id(d.train_id)
        log("[TIPS] cleanup_return erstes abfahrt ladung " .. serpent.line(t and t.get_contents()))
      end
    end
    if not logged_stock and game.tick > 3600 then
      logged_stock = true
      local n = {}
      for _, c in pairs(s.find_entities_filtered({ name = "steel-chest", area = { { 0, 3 }, { 5, 4 } } })) do
        for _, it in pairs(c.get_inventory(defines.inventory.chest).get_contents()) do n[#n + 1] = it.name .. " " .. it.count end
      end
      log("[TIPS] cleanup_return erstes kisten nach 60 s: " .. table.concat(n, ", "))
    end
  end
end)
]]

-- All roles side by side (names visible via the Alt view); the cleanup is only there to be shown.
local ROLES = [[
local cleanup = stop("Cleanup", 5, false, false)
remote.call("utl", "configure_station", cleanup.unit_number, { mode = "cleanup" })
-- Storage only for showing (needs "UTL: Storage"; nothing is researched in the tips world). Minimum 0:
-- it requests nothing – without inserters a train would otherwise get stuck there while unloading.
force.technologies["utl-storage"].researched = true
local lager = stop("Lager", -13, false, false)
remote.call("utl", "configure_station", lager.unit_number, { mode = "storage", storage = { accept_leftover = false,
  limits = { { signal = { type = "item", name = "iron-plate" }, min = 0, max = 600 } } } })
]]

-- Two items, requester with steel chests: target stock 400 per item, after that no train goes any more.
local REQUESTS = [[
local depot = stop("Depot", -3, true, false)
local provider = stop("Anbieter", 29, true, false)
local requester = stop("Abnehmer", -29, false, false)
r_unit = requester.unit_number
equip({ 18.5, 20.5 }, 2.5, true, { "iron-plate", "copper-plate" }, provider.get_wire_connector(W.circuit_green, true))
equip({ -18.5, -20.5 }, -0.5, false, nil, requester.get_wire_connector(W.circuit_green, true), true)
remote.call("utl", "configure_station", depot.unit_number, { mode = "depot" })
remote.call("utl", "configure_station", provider.unit_number, { mode = "station", provide = true, request = false, provide_threshold = 100 })
remote.call("utl", "configure_station", r_unit, { mode = "station", provide = false, request = true, request_threshold = 100 })
remote.call("utl", "set_request", r_unit, 1, { type = "item", name = "iron-plate" }, 400)
remote.call("utl", "set_request", r_unit, 2, { type = "item", name = "copper-plate" }, 400)
]]

-- Normal train stop "Depot" without a role: the train moves to the real depot by itself.
local DEPOTS = [[
stop("Depot", -15, true, true)
]]

-- Second requester without settings; Shift + right click / left click transfers them.
local COPY = [[
local second = stop("Abnehmer 2", -9, false, false)
second_unit = second.unit_number
equip({ 0.5, 2.5 }, -0.5, false, nil, second.get_wire_connector(W.circuit_green, true))
]]

-- signs at depot, provider and requester of the basic line
local ROLE_SIGNS = [[
local STOP = { type = "item", name = "utl-train-stop" }
sign(-3, 6, "depot", STOP)
sign(22, 8, "provider", { type = "item", name = "iron-plate" })
sign(-16.5, -4.5, "requester", { type = "item", name = "iron-plate" })
]]

-- `parts.pre` runs BEFORE the shared part (AREA and LINES can be set there).
local function scene(parts)
  return "local VANILLA = " .. tostring(parts.vanilla or false) .. "\n" .. (parts.pre or "")
    .. COMMON .. table.concat(parts, "\n")
end

-- Show a window: wait 2 s, open it, leave it open for 10 s, close it
local function window(open)
  return "show({ { 2, function() " .. open .. " end }, { 10, close } })\n"
end


return {
  SIMPLE = SIMPLE, FUEL = FUEL, CLEANUP = CLEANUP, CLEANUP_RETURN = CLEANUP_RETURN, ROLES = ROLES, REQUESTS = REQUESTS,
  DEPOTS = DEPOTS, COPY = COPY, ROLE_SIGNS = ROLE_SIGNS, scene = scene, window = window,
}
