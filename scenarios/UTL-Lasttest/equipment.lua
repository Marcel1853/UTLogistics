--- Inserters, chests, pumps and power at a train stop of the load test (called by builder.lua).
--- `ctx` = { surface, force, stats } of the build in progress.
local Equipment = {}

local W = defines.wire_connector_id

local function add(p, v, k) return { p[1] + v[1] * k, p[2] + v[2] * k } end
local function xy(position) return { position.x, position.y } end

--- Direction (16 steps) of a unit vector. By comparison, not by text: Lua calculates with
--- floating point numbers, -0 would be written as "-0".
local function direction_of(v)
  if v[2] < 0 then return 0 elseif v[1] > 0 then return 4 elseif v[2] > 0 then return 8 end
  return 12
end
Equipment.direction_of = direction_of

local ctx

local function entity(name, pos, extra)
  local spec = extra or {}
  spec.name, spec.position, spec.force = name, pos, ctx.force
  local e = ctx.surface.create_entity(spec)
  if e then ctx.stats.equipment = ctx.stats.equipment + 1 end
  return e
end

local function connect(a, b, id_a, id_b)
  if not (a and b) then return false end
  local ok = a.get_wire_connector(id_a or W.circuit_green, true).connect_to(b.get_wire_connector(id_b or id_a or W.circuit_green, true))
  if not ok then ctx.stats.wires_failed = ctx.stats.wires_failed + 1 end
  return ok
end

--- Pump, tank and infinity pipe at a fluid wagon (centre `center` on the rail axis).
--- Loading: pipe (supply) → tank → pump → wagon; unloading: wagon → pump → tank → pipe (empties).
--- The tank connection on the rail side is one tile next to its centre (determined in the game).
local function near_offset(r)
  if r[2] == 1 then return { 1, 0 } elseif r[2] == -1 then return { -1, 0 } elseif r[1] == 1 then return { 0, 1 } end
  return { 0, -1 }
end

local function fluid_equip(center, a, r, loads, fluid)
  local at = add(center, a, -0.5)
  local off = near_offset(r)
  local tank_pos = add(add(at, r, 4.5), off, 1)
  entity("pump", add(at, r, 2), { direction = direction_of(loads and { -r[1], -r[2] } or r) })
  local tank = entity("storage-tank", tank_pos)
  local pipe = entity("infinity-pipe", add(add(tank_pos, r, 2), off, 1))
  if pipe then
    pipe.set_infinity_pipe_filter({ name = fluid, percentage = loads and 1 or 0, mode = loads and "at-least" or "exactly" })
  end
  return tank
end

--- Inserter controlled by the job output (red wire).
local LOADING = { type = "virtual", name = "utl-loading" }
local function switched(pos, grab, comparator)
  local inserter = entity("bulk-inserter", pos, { direction = direction_of(grab) })
  if inserter then
    local behavior = inserter.get_or_create_control_behavior()
    behavior.circuit_enable_disable = true
    behavior.circuit_condition = { first_signal = LOADING, comparator = comparator, constant = 0 }
  end
  return inserter
end

--- Station that accepts and gives away (storage, cleanup with offer), as in the scenario UTL-Lager:
--- unloading inserter → steel chest → transfer inserter → steel chest → loading inserter. Unloading at
--- utl-loading = 0, loading at utl-loading > 0. Returns chests and controlled inserters.
local function two_way(center, a, r, out)
  local u = add(center, a, -2.5)
  local l = add(center, a, -0.5)
  out.switched[#out.switched + 1] = switched(add(u, r, 1.5), { -r[1], -r[2] }, "=")
  out.switched[#out.switched + 1] = switched(add(l, r, 1.5), r, ">")
  out.chests[#out.chests + 1] = entity("steel-chest", add(u, r, 2.5))
  entity("fast-inserter", add(add(center, a, -1.5), r, 2.5), { direction = direction_of({ -a[1], -a[2] }) })
  out.chests[#out.chests + 1] = entity("steel-chest", add(l, r, 2.5))
end

--- Outflow behind the chests of a requester, controlled by an SR latch
--- (with limits): one decider, output connected back
--- to its own input with red. From `high` in the station on it outputs signal-check and holds it until
--- only `low` are left. The outflow inserters run at signal-check ≠ 0, limited to
--- `hand` pieces per grab – so the station stays full for a while and then empties bit by bit.
Equipment.LATCH = { high = 2000, low = 200, hand = 2 }
local CHECK = { type = "virtual", name = "signal-check" }

local function latch(first_center, a, r, chests, item)
  local signal = { type = "item", name = item }
  local decider = entity("decider-combinator", add(add(first_center, a, 0.5), r, 4), { direction = direction_of(r) })
  if not decider then return end
  local G, R = { red = false, green = true }, { red = true, green = false }
  decider.get_or_create_control_behavior().parameters = {
    conditions = {
      { first_signal = signal, comparator = "≥", constant = Equipment.LATCH.high, first_signal_networks = G },
      { first_signal = CHECK, comparator = "=", constant = 0, first_signal_networks = R, compare_type = "and" },
      { first_signal = signal, comparator = ">", constant = Equipment.LATCH.low, first_signal_networks = G, compare_type = "or" },
      { first_signal = CHECK, comparator = "≠", constant = 0, first_signal_networks = R, compare_type = "and" },
    },
    outputs = { { signal = CHECK, copy_count_from_input = false, constant = 1 } },
  }
  connect(chests[1], decider, W.circuit_green, W.combinator_input_green)          -- stock
  connect(decider, decider, W.combinator_output_red, W.combinator_input_red)      -- feedback
  local previous, previous_id = decider, W.combinator_output_red --[[@as defines.wire_connector_id]]
  for _, chest in ipairs(chests) do
    local p = chest.position
    local drain = entity("fast-inserter", { p.x + r[1], p.y + r[2] }, { direction = direction_of({ -r[1], -r[2] }) })
    local void = entity("infinity-chest", { p.x + 2 * r[1], p.y + 2 * r[2] })
    if drain and void then
      void.remove_unfiltered_items = true
      drain.inserter_stack_size_override = Equipment.LATCH.hand
      local behavior = drain.get_or_create_control_behavior()
      behavior.circuit_enable_disable = true
      behavior.circuit_condition = { first_signal = CHECK, comparator = "≠", constant = 0 }
      connect(previous, drain, previous_id, W.circuit_red)
      previous, previous_id = drain, W.circuit_red
    end
  end
end

--- Equipment per kind: provider (chest → wagon), requester/cleanup (wagon → chest that destroys
--- everything), fuel (coal → locomotive), storage or cleanup with `spec.offer` (accept and give away).
--- Chests of providers, requesters and storages are wired to the station (green: stock).
--- For controlled stations it returns { poles, inserters } for the red wire of the job output.
function Equipment.equip(c, stop, f, r, spec, signal_target)
  ctx = c
  local kind, item = spec.kind, spec.item
  local a = { -f[1], -f[2] } -- from the head of the train to the back
  local base = add(xy(stop.position), r, -2)
  local fluid = item and prototypes.fluid[item] ~= nil
  local both = kind == "storage" or (kind == "cleanup" and spec.offer)
  local slots = kind == "fuel" and { 0 } or fluid and { 1, 2 } or { 1, 2, 3, 4 }
  if spec.max_length and not fluid then
    -- fixed train length: only as many wagon positions as the train has wagons (visible at the station)
    slots = {}
    for k = 1, spec.max_length - 1 do slots[k] = k end
  end
  local positions = kind == "fuel" and { -1.5, 0.5 } or { -2.5, -0.5, 1.5 }
  local chests = {}
  local out = { chests = chests, switched = {}, poles = {} }
  for _, k in ipairs(slots) do
    local center = add(base, a, 3 + 7 * k)
    out.poles[#out.poles + 1] = entity("medium-electric-pole", add(add(center, r, 3.5), a, -3.5))
    if fluid then
      chests[#chests + 1] = fluid_equip(center, a, r, kind == "provider", item)
    elseif both then
      two_way(center, a, r, out)
    end
    for _, t in ipairs((fluid or both) and {} or positions) do
      local at = add(center, a, t)
      -- Direction of an inserter = the side it takes from (bulk inserters do not allow
      -- freely set pickup/drop positions). Loading: from the chest (right), unloading: from the wagon.
      local loads = kind == "provider" or kind == "fuel"
      local grab = loads and r or { -r[1], -r[2] }
      local inserter = entity("bulk-inserter", add(at, r, 1.5), { direction = direction_of(grab) })
      local chest = entity(spec.latch and "steel-chest" or "infinity-chest", add(at, r, 2.5))
      if inserter and chest then
        if spec.latch then
          -- steel chest: the contents stay until the outflow (latch) takes them
        elseif loads then
          chest.infinity_container_filters = { { index = 1, name = kind == "fuel" and "coal" or item,
            count = kind == "fuel" and 50 or 2000, mode = "at-least" } }
        else
          chest.remove_unfiltered_items = true -- destroys everything that goes in
        end
        chests[#chests + 1] = chest
      end
    end
  end
  local last = add(base, a, 3 + 7 * slots[#slots])
  entity("medium-electric-pole", add(add(last, r, 3.5), a, 3.5))
  local first = add(base, a, 3 + 7 * slots[1])
  local eei = entity("electric-energy-interface", add(add(first, r, 5), a, -4))
  if eei then
    eei.power_production = 200000
    eei.electric_buffer_size = 2000000
  end
  -- Wire the chests in a chain, the first one to the train stop or the combinator input
  -- (example for players: that is how the station reads its stock).
  if (kind == "provider" or kind == "requester" or both) and #chests > 0 then
    for i = 2, #chests do connect(chests[i - 1], chests[i]) end
    local target = signal_target or stop.get_wire_connector(W.circuit_green, true)
    if not chests[1].get_wire_connector(W.circuit_green, true).connect_to(target) then
      ctx.stats.wires_failed = ctx.stats.wires_failed + 1
      ctx.stats.wire_fail_at = (ctx.stats.wire_fail_at or "") .. " " .. stop.backer_name
    end
  end
  if spec.latch and #chests > 0 then latch(add(base, a, 3 + 7 * slots[1]), a, r, chests, item) end
  if both then
    -- red wire: pole to pole, every inserter to the pole of its wagon position
    for i, pole in ipairs(out.poles) do
      if i > 1 then connect(out.poles[i - 1], pole, W.circuit_red) end
      connect(pole, out.switched[2 * i - 1], W.circuit_red)
      connect(pole, out.switched[2 * i], W.circuit_red)
    end
    return out
  end
end

--- Train of a locomotive and `cars` wagons at `front` (head, direction to the back, direction of travel) with
--- a schedule to the depot `depot_name`.
function Equipment.train(c, front, cars, depot_name, wagon)
  local surface, force = c.surface, c.force
  local loco = surface.create_entity({ name = "locomotive", position = front.head, direction = front.dir, force = force })
  if not loco then return nil end
  for i = 1, cars do
    surface.create_entity({ name = wagon or "cargo-wagon", position = add(front.head, front.back, 7 * i),
      direction = front.dir, force = force })
  end
  loco.insert({ name = "coal", count = 150 })
  local schedule = loco.train.get_schedule()
  schedule.add_record({ station = depot_name, wait_conditions = { { type = "inactivity", ticks = 300 } } })
  schedule.go_to_station(1)
  return loco.train
end

return Equipment
