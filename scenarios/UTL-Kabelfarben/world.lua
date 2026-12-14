--- Scenario "UTL-Kabelfarben": layout. Two straight rails, at the top a provider, at the bottom a requester. Both have
--- one chest on the red wire, one on the green wire and a train with cargo that stays at the train stop.
local World = {}

local W = defines.wire_connector_id
local ITEM = "iron-plate"
World.KEY = "item|iron-plate|normal"
World.WANTED = 1000 -- this much the requester wants to have

local IN_TRAIN = 100
local CHESTS = {
  red = { connector = W.circuit_red, count = 200, x = 12.5, label_x = -2.2, color = { 1, 0.4, 0.3 } },
  green = { connector = W.circuit_green, count = 600, x = 15.5, label_x = 2.2, color = { 0.4, 1, 0.4 } },
}

local function label(surface, text, target, color, scale)
  return rendering.draw_text({ text = text, surface = surface, target = target, color = color, scale = scale,
    alignment = "center", use_rich_text = true })
end

--- One line: rail, train stop, chests, train. Returns { stop, chests, label }.
local function line(surface, force, name, y, changes)
  for x = -31, 31, 2 do
    surface.create_entity({ name = "straight-rail", position = { x, y }, direction = defines.direction.east, force = force })
  end
  local stop = surface.create_entity({ name = "utl-train-stop", position = { 20, y + 2 },
    direction = defines.direction.east, force = force, raise_built = true }) --[[@as LuaEntity]]
  stop.backer_name = name
  local chests = {}
  for color, spec in pairs(CHESTS) do
    local chest = surface.create_entity({ name = "steel-chest", position = { spec.x, y + 5.5 }, force = force }) --[[@as LuaEntity]]
    chest.insert({ name = ITEM, count = spec.count })
    chest.get_wire_connector(spec.connector, true).connect_to(stop.get_wire_connector(spec.connector, true))
    label(surface, { "utl-farben.chest-" .. color, spec.count }, { spec.x + spec.label_x, y + 6.3 }, spec.color, 1.3)
    chests[color] = chest
  end
  stop.get_or_create_control_behavior().read_from_train = true
  changes.network, changes.output = "Farben", false
  remote.call("utl", "configure_station", stop.unit_number, changes)

  local loco = surface.create_entity({ name = "locomotive", position = { 5, y }, direction = defines.direction.east, force = force }) --[[@as LuaEntity]]
  local wagon = surface.create_entity({ name = "cargo-wagon", position = { -2, y }, direction = defines.direction.east, force = force }) --[[@as LuaEntity]]
  loco.insert({ name = "coal", count = 50 })
  wagon.insert({ name = ITEM, count = IN_TRAIN })
  -- the train only drives up to the train stop and stays there
  loco.train.schedule = { current = 1, records = { { station = name,
    wait_conditions = { { type = "circuit", condition = { first_signal = { type = "virtual", name = "signal-X" }, comparator = ">", constant = 0 } } } } } }
  loco.train.manual_mode = false
  label(surface, { "utl-farben.in-train", IN_TRAIN }, { 8, y - 3 }, { 1, 0.9, 0.5 }, 1.3)
  return { stop = stop, chests = chests, label = label(surface, "", { 21, y - 3.4 }, { 1, 1, 1 }, 1.8) }
end

--- Build everything. Returns surface, provider, requester and the starting point of the players.
function World.build()
  local surface = game.create_surface("utl-kabelfarben")
  surface.generate_with_lab_tiles = true
  surface.always_day = true
  surface.request_to_generate_chunks({ 0, 0 }, 4)
  surface.force_generate_chunk_requests()
  local force = game.forces["player"]
  local provider = line(surface, force, "Anbieter", 1,
    { mode = "station", provide = true, request = false, provide_threshold = 1 })
  local requester = line(surface, force, "Abnehmer", 17,
    { mode = "station", provide = false, request = true, request_threshold = 1 })
  remote.call("utl", "set_request", requester.stop.unit_number, 1, { type = "item", name = ITEM }, World.WANTED)
  return { surface = surface, provider = provider, requester = requester, start = { 11, 10.5 } }
end

--- Set the colours a train stop reads and sends to.
function World.set_colours(line_, reads, sends)
  if not line_.stop.valid then return end
  local behavior = line_.stop.get_or_create_control_behavior()
  behavior.input_networks, behavior.output_networks = reads, sends
end

--- What the train stop reads and sends to: reads, sends ({ red, green } each) or nil if it is gone.
function World.colours(line_)
  if not line_.stop.valid then return nil end
  local behavior = line_.stop.get_or_create_control_behavior()
  return behavior.input_networks, behavior.output_networks
end

--- Iron in the chests whose colour the train stop reads – this is what UTL should see.
function World.stock(line_, reads)
  local sum = 0
  for color, chest in pairs(line_.chests) do
    if reads[color] and chest.valid then sum = sum + chest.get_item_count(ITEM) end
  end
  return sum
end

return World
