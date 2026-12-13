-- Selbsttest R56 (13.12.2026, GitHub #21): Warnung „Ungleich beladen“. Eigene Oberfläche, ein Zug mit zwei Wagen; der Test
-- belädt die Wagen von Hand. Jede Fahrt: 2000 Eisen (20 Slots), danach zählen, wie oft die Station gewarnt hat.
local BalanceRound = {}

local W = defines.wire_connector_id
local CARGO = defines.inventory.cargo_wagon
local LINE = 1
local IRON = "iron-plate"

-- Fahrten: Mengen je Wagen, erwartete Warnungen bis dahin
local TRIPS = {
  { "aus: keine warnung", { 1800, 200 }, 0, off = true },
  { "gleichmäßig", { 1000, 1000 }, 0 },
  { "ein slot unterschied ist erlaubt", { 1050, 950 }, 0 },
  { "filter lässt nicht mehr zu: keine warnung", { 1800, 200 }, 0, limit = 2 },
  { "ungleich", { 1800, 200 }, 1 },
  { "wieder ungleich: keine zweite warnung", { 300, 1700 }, 1 },
  { "gleichmäßig setzt zurück", { 1000, 1000 }, 1 },
  -- Restladung (`pre` liegt schon bei der Ankunft im Wagen): es zählt nur, was hier dazukam
  { "restladung ungleich, hier gleichmäßig geladen: keine warnung", { 750, 750 }, 1, pre = { 500, 0 } },
  { "restladung gleicht aus, hier ungleich geladen", { 0, 1000 }, 2, pre = { 1000, 0 } },
  { "wieder gleichmäßig", { 1000, 1000 }, 2 },
  -- Gesperrte Slots (Rückmeldung in #21): Sie sind für die Ware offen und zählen als freier Platz. Voller Zug: je Wagen
  -- 38 Slots bestellt, 2 gesperrt.
  { "gesperrte slots: nur ein wagen im überlauf", { 4000, 3600 }, 3, locked = 2, order = 7600 },
  { "gesperrte slots: alle wagen im überlauf", { 4000, 4000 }, 3, locked = 2, order = 7600 },
  { "gesperrte slots, halb voller zug: ungleich", { 1200, 800 }, 4, locked = 2 },
  { "gesperrte slots, halb voller zug: gleichmäßig", { 1000, 1000 }, 4, locked = 2 },
  -- zwei Anbieter mit je 1000: jeder wird für sich beurteilt ({ Mengen }, erwartet hier, erwartet beim zweiten)
  { "zwei anbieter: nur der zweite lädt ungleich", { 500, 500 }, 4, two = { 800, 200 }, other = 1 },
  { "zwei anbieter: nur der erste lädt ungleich", { 800, 200 }, 5, two = { 500, 500 }, other = 1 },
}

local function stop(s, force, name, x, east)
  local e = s.create_entity({ name = "utl-train-stop", position = { x, LINE + (east and 2 or -2) }, direction = east and 4 or 12,
    force = force, raise_built = true }) --[[@as LuaEntity]]
  e.backer_name = name
  return e
end

local function map(value) remote.call("utl", "set_map_config", "utl-uneven-alert", value) end
local function request(r, amount)
  remote.call("utl", "set_request", r.req.unit_number, 1, amount and { type = "item", name = IRON } or nil, amount)
end

local function alerts(stop_entity)
  for _, alert in ipairs(remote.call("utl", "get_alerts")) do
    if alert.key == "uneven:" .. stop_entity.unit_number then return alert.count end
  end
  return 0
end

local function supply(source, amount)
  local behavior = source.get_or_create_control_behavior() --[[@as LuaConstantCombinatorControlBehavior]]
  local section = behavior.get_section(1) --[[@as LuaLogisticSection]]
  section.clear_slot(1)
  if amount > 0 then
    section.set_slot(1, { value = { type = "item", name = IRON, quality = "normal", comparator = "=" }, min = amount })
  end
end

local function put(r, amounts)
  for i, wagon in ipairs(r.wagons) do
    if amounts[i] > 0 then
      local n = wagon.get_inventory(CARGO).insert({ name = IRON, count = amounts[i] })
      if n ~= amounts[i] then r.short = n end
    end
  end
end

local function delivery_of(r)
  for _, d in pairs(remote.call("utl", "get_deliveries")) do
    if d.requester == r.req.unit_number then return d end
  end
end

function BalanceRound.build()
  local s = game.create_surface("utl-selftest-r56")
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 4)
  s.force_generate_chunk_requests()
  local force = game.forces["player"]
  for x = -95, 95, 2 do s.create_entity({ name = "straight-rail", position = { x, LINE }, direction = 4, force = force }) end
  local depot = stop(s, force, "R56-Depot", 20, true)
  local prov, req = stop(s, force, "R56-Anbieter", 60, true), stop(s, force, "R56-Abnehmer", -60, false)
  local prov2 = stop(s, force, "R56-Anbieter 2", 74, true)
  local sources = {}
  for i, e in ipairs({ prov, prov2 }) do
    local c = s.create_entity({ name = "constant-combinator", position = { 49.5 + 14 * i, LINE + 5.5 }, force = force }) --[[@as LuaEntity]]
    c.get_wire_connector(W.circuit_green, true).connect_to(e.get_wire_connector(W.circuit_green, true))
    sources[i] = c
  end
  supply(sources[1], 50000)
  local function cfg(e, changes) changes.network = "R56"; remote.call("utl", "configure_station", e.unit_number, changes) end
  cfg(depot, { mode = "depot" })
  for _, e in ipairs({ prov, prov2 }) do cfg(e, { mode = "station", provide = true, request = false, provide_threshold = 1 }) end
  cfg(req, { mode = "station", provide = false, request = true, request_threshold = 100 })
  local front = s.create_entity({ name = "locomotive", position = { 14, LINE }, direction = 4, force = force }) --[[@as LuaEntity]]
  local wagons = {}
  for i = 1, 2 do wagons[i] = s.create_entity({ name = "cargo-wagon", position = { 14 - 7 * i, LINE }, direction = 4, force = force }) end
  local back = s.create_entity({ name = "locomotive", position = { -7, LINE }, direction = 12, force = force }) --[[@as LuaEntity]]
  front.insert({ name = "coal", count = 150 })
  back.insert({ name = "coal", count = 150 })
  local schedule = front.train.get_schedule()
  schedule.add_record({ station = "R56-Depot", wait_conditions = { { type = "inactivity", ticks = 120 } } })
  schedule.go_to_station(1)
  front.train.manual_mode = false
  return { prov = prov, prov2 = prov2, sources = sources, req = req, wagons = wagons, train = front.train, trip = 1, phase = "order", since = game.tick }
end

local function go(r, phase) r.phase, r.since = phase, game.tick end

--- Liefert true, wenn alle Fahrten durch sind.
function BalanceRound.watch(r, check)
  if r.done then return true end
  local trip, d = TRIPS[r.trip], delivery_of(r)
  if not trip or game.tick - r.since > 6000 then
    if trip then check("R56 ablauf", false, "hängt bei " .. trip[1] .. " in " .. r.phase .. " " .. serpent.line(d)) end
    r.done = true
    map(false)
    remote.call("utl", "set_map_config", "utl-multi-pickup", false)
    request(r, nil)
    if r.train.valid then r.train.manual_mode = true end
    return true
  end
  if r.phase == "order" and not d and game.tick - r.since > 60 then
    map(not trip.off)
    if trip.two then remote.call("utl", "set_map_config", "utl-multi-pickup", true) end
    supply(r.sources[1], trip.two and 1000 or 50000)
    supply(r.sources[2], trip.two and 1000 or 0)
    r.loaded, r.short, r.room = {}, nil, nil
    remote.call("utl", "configure_station", r.prov.unit_number, { filter_load = true, locked_slots = trip.locked or 0 })
    request(r, trip.order or 2000)
    go(r, "load")
  elseif r.phase == "load" and trip.pre and not r.loaded.pre and d and d.state == "to_provider" then
    r.loaded.pre = true
    put(r, trip.pre)
  elseif r.phase == "load" and d and d.state == "loading" and r.train.station then
    request(r, nil) -- nur diese eine Fahrt
    local second = r.train.station == r.prov2
    if trip.limit then
      local inventory = r.wagons[2].get_inventory(CARGO)
      for slot = trip.limit + 1, #inventory do inventory.set_filter(slot, "wooden-chest") end
    end
    if not r.loaded[second] then
      r.loaded[second] = true
      -- Gegenprobe: UTL hat die Wagen wirklich gefiltert, beim vollen Zug bis zum letzten Slot
      local inventory = r.wagons[2].get_inventory(CARGO)
      r.room = inventory.is_filtered() and inventory.get_insertable_count(IRON) or 0
      put(r, second and trip.two or trip[2])
    end
  elseif r.phase == "load" and d and d.state == "to_requester" then
    local fine = alerts(r.prov) == trip[3] and alerts(r.prov2) == (trip.other or 0) and not r.short
      and (not trip.two or r.loaded[true] == true) and (not trip.pre or r.loaded.pre == true)
      and (not trip.locked or r.room >= (trip.order and 4000 or 1200))
    check("R56 " .. trip[1], fine, serpent.line({ alerts(r.prov), alerts(r.prov2), zu_wenig = r.short, platz = r.room, r.loaded[true] }))
    go(r, "empty")
  elseif r.phase == "empty" and d and d.state == "unloading" then
    for _, wagon in ipairs(r.wagons) do
      local inventory = wagon.get_inventory(CARGO)
      inventory.clear()
      for slot = 1, #inventory do inventory.set_filter(slot, nil) end
    end
    r.trip = r.trip + 1
    go(r, "order")
  end
  return false
end

return BalanceRound
