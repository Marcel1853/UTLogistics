-- Self-test R60 (GitHub #28): small rest at an active provider, three separate lines on one surface:
--   a) the rest is below the request threshold: it still goes first, then the normal provider delivers,
--   b) the active provider has its own minimum load: the rest stays, but it does not block the normal provider,
--   c) storage above its minimum: the rest only goes there after the stock has been unchanged for 5 minutes.
local Rest = {}

local W = defines.wire_connector_id
local CARGO = defines.inventory.cargo_wagon
local IRON = "item|iron-plate|normal"
local REST_TICKS = 5 * 3600

local function line(s, force, net, y, storage)
  for x = -85, 85, 2 do s.create_entity({ name = "straight-rail", position = { x, y }, direction = 4, force = force }) end
  local function stop(name, x, east, changes, stock)
    local e = s.create_entity({ name = "utl-train-stop", position = { x, y + (east and 2 or -2) }, direction = east and 4 or 12,
      force = force, raise_built = true }) --[[@as LuaEntity]]
    e.backer_name = net .. "-" .. name
    local chest
    if stock then
      chest = s.create_entity({ name = "steel-chest", position = { x - 4.5, y + (east and 5.5 or -5.5) }, force = force }) --[[@as LuaEntity]]
      chest.insert({ name = "iron-plate", count = stock })
      chest.get_wire_connector(W.circuit_green, true).connect_to(e.get_wire_connector(W.circuit_green, true))
    end
    changes.network = net
    remote.call("utl", "configure_station", e.unit_number, changes)
    return e, chest
  end
  stop("Depot", 10, true, { mode = "depot" })
  local active, chest = stop("Aktiv", 60, true, { mode = "station", provide = true, request = false, active_provider = true,
    provide_threshold = 1, provide_min_load = net == "R60b" and 50 or 0 }, 50)
  local normal, target
  if storage then
    target = stop("Lager", -60, false, { mode = "storage", storage = { accept_leftover = false, limits = {
      { signal = { type = "item", name = "iron-plate" }, min = 100, max = 1500 } } } }, 500)
  else
    normal = stop("Normal", 35, true, { mode = "station", provide = true, request = false }, 4000)
    target = stop("Abnehmer", -60, false, { mode = "station", provide = false, request = true, request_threshold = 1000 })
  end
  local l1 = s.create_entity({ name = "locomotive", position = { 4, y }, direction = 4, force = force }) --[[@as LuaEntity]]
  local wagon = s.create_entity({ name = "cargo-wagon", position = { -3, y }, direction = 4, force = force })
  local l2 = s.create_entity({ name = "locomotive", position = { -10, y }, direction = 12, force = force }) --[[@as LuaEntity]]
  l1.insert({ name = "coal", count = 150 })
  l2.insert({ name = "coal", count = 150 })
  local schedule = l1.train.get_schedule()
  schedule.add_record({ station = net .. "-Depot", wait_conditions = { { type = "inactivity", ticks = 120 } } })
  schedule.go_to_station(1)
  l1.train.manual_mode = false
  return { active = active, normal = normal, target = target, chest = chest, loco = l1, wagon = wagon, seen = {}, list = {} }
end

function Rest.build()
  local s = game.create_surface("utl-selftest-r60")
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 40 }, 4)
  s.force_generate_chunk_requests()
  local force = game.forces["player"]
  return { start = game.tick, a = line(s, force, "R60a", 1), b = line(s, force, "R60b", 41), c = line(s, force, "R60c", 81, true) }
end

--- Notes every new delivery of the line; loads and unloads by script.
local function follow(l)
  for id, d in pairs(remote.call("utl", "get_deliveries")) do
    if d.requester == l.target.unit_number then
      id = d.id or id
      if not l.seen[id] then
        l.seen[id] = true
        l.list[#l.list + 1] = { provider = d.provider, amount = d.manifest[IRON], tick = game.tick }
      end
      local inv = l.wagon.get_inventory(CARGO)
      if d.state == "loading" and l.loaded ~= id then
        l.loaded = id
        inv.insert({ name = "iron-plate", count = d.manifest[IRON] })
        if d.provider == l.active.unit_number then l.chest.clear_items_inside() end
      elseif d.state == "unloading" then
        inv.clear()
      end
    end
  end
end

--- Returns true when R60 is finished. `ready` = the rounds that switch the minimum load and the second provider of the
--- whole map are finished; only then the requesters order.
function Rest.watch(r, check, ready)
  if not r or r.done then return true end
  if not r.ordered then
    if not ready then return false end
    r.ordered = game.tick
    for _, l in ipairs({ r.a, r.b }) do
      remote.call("utl", "set_request", l.target.unit_number, 1, { type = "item", name = "iron-plate" }, 2000)
    end
  end
  follow(r.a); follow(r.b); follow(r.c)
  local a1, a2, b1, c1 = r.a.list[1], r.a.list[2], r.b.list[1], r.c.list[1]
  if not (a1 and a2 and b1 and c1) and game.tick - math.max(r.start + REST_TICKS, r.ordered) < 8000 then return false end
  r.done = true
  check("R60a rest des aktiven anbieters geht zuerst", a1 ~= nil and a1.provider == r.a.active.unit_number and a1.amount == 50,
    serpent.line(a1))
  check("R60a danach liefert der normale anbieter", a2 ~= nil and a2.provider == r.a.normal.unit_number and a2.amount >= 1000,
    serpent.line(a2))
  check("R60b rest unter der mindestladung blockiert nicht", b1 ~= nil and b1.provider == r.b.normal.unit_number, serpent.line(b1))
  check("R60c rest geht nach 5 minuten ruhe ins lager", c1 ~= nil and c1.amount == 50 and c1.tick - r.start >= REST_TICKS,
    serpent.line({ c1, r.start }))
  for _, l in ipairs({ r.a, r.b, r.c }) do l.loco.train.manual_mode = true end
  return true
end

return Rest
