--- Scenario "UTL-Nachladen": layout and everything that can be seen in the world.
--- One city block with a depot (1 train, 2 wagons), provider (iron), requester, fuel station and cleanup
--- (so that you can watch for longer without the train running out of fuel). Plus display panels
--- with explanations and floating texts: the manifest above the train, the demand above the requester.
---
--- There are **iron chests** at the requester (you see what arrives). Behind them a circuit empties the
--- chests into a chest that destroys items – but only when no round is running and there have been items in them
--- for 20 s: a counter (decider with feedback) counts while there is iron in the chests and the
--- signal R (round running) is 0; from T > 1200 on the emptying inserters work.
local Builder = require("__UTLogistics__/scenarios/UTL-Lasttest/builder")
local Signs = require("__UTLogistics__/scripts/lib/signs")

local World = {}

local W = defines.wire_connector_id
World.EMPTY_DELAY = 20 * 60 -- this long after the round the items stay visible in the chests

World.SURFACE = "utl-nachladen"
World.KEY = "item|iron-plate|normal"

local STATIONS = {
  { kind = "depot", name = "Depot", network = "Demo", cars = 2 },
  { kind = "provider", name = "Anbieter", network = "Demo", item = "iron-plate" },
  { kind = "requester", name = "Abnehmer", network = "Demo", item = "iron-plate" },
  { kind = "fuel", name = "Tankstelle", network = "Demo" },
  { kind = "cleanup", name = "Cleanup", network = "Demo" },
}

--- Spread the three stations evenly over the places of the block.
local function assign(places)
  local specs = {}
  local step = math.max(1, math.floor(#places / #STATIONS))
  for i, spec in ipairs(STATIONS) do specs[1 + (i - 1) * step] = spec end
  return specs
end

-- vector to the right per direction of travel of the train stop (display panel between siding and main track)
local RIGHT = { [0] = { 1, 0 }, [4] = { 0, 1 }, [8] = { -1, 0 }, [12] = { 0, -1 } }

local function sign(stop, key)
  local r = RIGHT[stop.direction] or RIGHT[0]
  Signs.place(stop.surface, { stop.position.x - 5 * r[1], stop.position.y - 5 * r[2] }, key,
    { type = "item", name = "iron-plate" })
end

--- Floating text that follows `target` (entity or position).
local function label(surface, target, text, color)
  return rendering.draw_text({
    text = text, surface = surface, target = target, color = color or { 1, 1, 1 },
    scale = 3, font = "default-large-bold", alignment = "center", vertical_alignment = "bottom",
    -- grows and shrinks with the world: it stays small in the small camera in the window
    use_rich_text = true, scale_with_zoom = false,
  })
end

local function signal(name) return { type = "virtual", name = name } end

--- Free place for `name` near `near` (or nil).
local function place(surface, name, near, extra)
  local position = surface.find_non_colliding_position(name, near, 8, 0.5)
  if not position then return nil end
  local spec = extra or {}
  spec.name, spec.position, spec.force = name, position, "player"
  return surface.create_entity(spec)
end

--- Requester: replace the destroying chests of the builder with iron chests, behind each an
--- inserter into a chest that destroys items, plus the timer circuit. Returns chests and switch "R".
local function rebuild_requester(surface, stop, combinator)
  local p = stop.position
  -- The chests of the requester are connected by green wire to its train stop or to the input of its
  -- combinator. Recognise them by that – the cleanup also has destroying chests, but without a wire.
  local ids = {}
  local net = stop.get_circuit_network(W.circuit_green)
  if net then ids[net.network_id] = true end
  if combinator and combinator.valid then
    local input = combinator.get_circuit_network(W.combinator_input_green)
    if input then ids[input.network_id] = true end
  end
  local old = {}
  for _, chest in pairs(surface.find_entities_filtered({ name = "infinity-chest",
    area = { { p.x - 40, p.y - 40 }, { p.x + 40, p.y + 40 } } })) do
    local chest_net = chest.get_circuit_network(W.circuit_green)
    if chest.remove_unfiltered_items and chest_net and ids[chest_net.network_id] then old[#old + 1] = chest end
  end
  local chests, voids = {}, {}
  for _, chest in ipairs(old) do
    local pos = chest.position
    local feeder = surface.find_entities_filtered({ type = "inserter", position = pos, radius = 1.2 })[1]
    -- remember the lines to the outside (train stop or combinator) before the chest is gone
    local outside = {}
    for _, conn in pairs(chest.get_wire_connector(W.circuit_green, true).connections) do
      if conn.target.owner.name ~= "infinity-chest" then outside[#outside + 1] = conn.target end
    end
    chest.destroy()
    local new = surface.create_entity({ name = "iron-chest", position = pos, force = "player" })
    if new then
      for _, target in ipairs(outside) do new.get_wire_connector(W.circuit_green, true).connect_to(target) end
      chests[#chests + 1] = new
      if feeder then
        -- direction rail → chest; the emptying inserter is one tile further out
        local r = { pos.x - feeder.position.x, pos.y - feeder.position.y }
        local ins = surface.create_entity({ name = "bulk-inserter", position = { pos.x + r[1], pos.y + r[2] },
          direction = feeder.direction, force = "player" })
        local void = surface.create_entity({ name = "infinity-chest", position = { pos.x + 2 * r[1], pos.y + 2 * r[2] },
          force = "player" })
        if void then void.remove_unfiltered_items = true end
        if ins then
          local cb = ins.get_or_create_control_behavior() --[[@as LuaInserterControlBehavior]]
          cb.circuit_enable_disable = true
          cb.circuit_condition = { first_signal = signal("signal-T"), comparator = ">", constant = World.EMPTY_DELAY }
          voids[#voids + 1] = ins
        end
      end
    end
  end
  -- connect the chests with each other (green): that way the station reads all of them together
  table.sort(chests, function(a, b)
    if a.position.x ~= b.position.x then return a.position.x < b.position.x end
    return a.position.y < b.position.y
  end)
  for i = 2, #chests do
    chests[i - 1].get_wire_connector(W.circuit_green, true).connect_to(chests[i].get_wire_connector(W.circuit_green, true))
  end
  if #chests == 0 or #voids == 0 then return chests, nil end

  -- timer circuit behind the last chest
  local last = chests[#chests].position
  local away = { voids[#voids].position.x - last.x, voids[#voids].position.y - last.y }
  local base = { last.x + 4 * away[1], last.y + 4 * away[2] }
  local counter = place(surface, "decider-combinator", base)
  local one = place(surface, "constant-combinator", base)
  local round = place(surface, "constant-combinator", base)
  if not (counter and one and round) then return chests, nil end
  one.get_control_behavior().get_section(1).set_slot(1, { value = { type = "virtual", name = "signal-T", quality = "normal" }, min = 1 })
  round.get_control_behavior().get_section(1).set_slot(1, { value = { type = "virtual", name = "signal-R", quality = "normal" }, min = 1 })
  local dcb = counter.get_control_behavior() --[[@as LuaDeciderCombinatorControlBehavior]]
  dcb.parameters = {
    conditions = {
      { first_signal = { type = "item", name = "iron-plate" }, comparator = ">", constant = 0,
        first_signal_networks = { red = false, green = true } },
      { first_signal = signal("signal-R"), comparator = "=", constant = 0, compare_type = "and",
        first_signal_networks = { red = true, green = false } },
    },
    outputs = { { signal = signal("signal-T"), copy_count_from_input = true, networks = { red = true, green = false } } },
  }
  local input_red = counter.get_wire_connector(W.combinator_input_red, true)
  local output_red = counter.get_wire_connector(W.combinator_output_red, true)
  counter.get_wire_connector(W.combinator_input_green, true).connect_to(chests[#chests].get_wire_connector(W.circuit_green, true))
  one.get_wire_connector(W.circuit_red, true).connect_to(input_red)
  round.get_wire_connector(W.circuit_red, true).connect_to(input_red)
  output_red.connect_to(input_red) -- feedback: counts up by 1 every tick
  -- emptying inserters in a chain to the counter (nearest first)
  table.sort(voids, function(a, b)
    local da = (a.position.x - counter.position.x) ^ 2 + (a.position.y - counter.position.y) ^ 2
    local db = (b.position.x - counter.position.x) ^ 2 + (b.position.y - counter.position.y) ^ 2
    return da < db
  end)
  local previous = output_red
  for _, ins in ipairs(voids) do
    local connector = ins.get_wire_connector(W.circuit_red, true)
    previous.connect_to(connector)
    previous = connector
  end
  Signs.place(surface, { base[1] + 3 * away[1], base[2] + 3 * away[2] }, "demo-circuit",
    { type = "virtual", name = "signal-T" })
  return chests, round.get_control_behavior()
end

--- Build and configure everything. Returns the parts the sequence needs.
function World.build()
  local built = Builder.build({ surface = World.SURFACE, grid = 1, depots = {}, assign = assign })
  local result = { surface = built.surface, area = built.areas[1] }
  for _, spec in ipairs(built.stations) do
    local unit = (spec.combinator_entity or spec.stop).unit_number
    if spec.kind == "depot" then
      remote.call("utl", "configure_station", unit, { mode = "depot", network = "Demo" })
      sign(spec.stop, "demo-depot")
      result.depot = spec.stop
    elseif spec.kind == "provider" then
      remote.call("utl", "configure_station", unit,
        { mode = "station", provide = true, request = false, network = "Demo" })
      sign(spec.stop, "demo-provider")
      result.provider = spec.stop
    elseif spec.kind == "requester" then
      remote.call("utl", "configure_station", unit,
        { mode = "station", provide = false, request = true, network = "Demo", request_threshold = 100, max_trains = 1 })
      sign(spec.stop, "demo-requester")
      result.requester, result.requester_unit = spec.stop, unit
      result.chests, result.round_switch = rebuild_requester(result.surface, spec.stop, spec.combinator_entity)
    elseif spec.kind == "fuel" then
      remote.call("utl", "configure_station", unit, { mode = "fuel", network = "Demo" })
      sign(spec.stop, "demo-fuel")
    elseif spec.kind == "cleanup" then
      remote.call("utl", "configure_station", unit, { mode = "cleanup", network = "Demo" })
      sign(spec.stop, "demo-cleanup")
    end
  end
  local train = built.trains[1]
  result.locomotive = train and train.front_stock
  -- floating texts: the manifest above the locomotive, the demand above the requester
  if result.locomotive then
    result.train_label = label(result.surface, { entity = result.locomotive, offset = { 0, -3 } },
      { "utl-demo.train-idle" })
  end
  result.need_label = label(result.surface, { entity = result.requester, offset = { 0, -3 } },
    { "utl-demo.need", 0 })
  return result
end

--- Iron in the chests of the requester.
function World.stock(chests)
  local n = 0
  for _, chest in pairs(chests or {}) do
    if chest.valid then n = n + chest.get_item_count("iron-plate") end
  end
  return n
end

--- Signal "round running" on/off (while it is on, the chests stay full).
function World.set_round(switch, running)
  if switch and switch.valid then switch.enabled = running end
end

return World
