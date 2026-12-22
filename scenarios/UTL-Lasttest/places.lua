--- Station places of the load test grid and which station goes to which place (called by
--- builder.lua). Pure calculation, builds nothing – so track and station building know the same places.
local Places = {}

local BLOCK = 224 -- grid size of the city blocks (as in builder.lua)

--- Providers and requesters (assign() spreads fuel stations, cleanup and storage over the map separately).
local function layout(cfg)
  local stations = {}
  for _, item in ipairs(cfg.items) do
    for k = 1, cfg.providers_per_item do stations[#stations + 1] = { kind = "provider", item = item, name = "Anbieter " .. item .. " " .. k } end
    for k = 1, cfg.requesters_per_item do
      local spec = { kind = "requester", item = item, name = "Abnehmer " .. item .. " " .. k }
      -- every third one with steel chests and an outflow via an SR latch (stays full for a while)
      spec.latch = k % 3 == 0
      -- some only for trains of one length (parts = locomotive + wagons); which one depends on the network of the
      -- place (see exact_length)
      spec.exact = ({ [2] = 1, [4] = 2, [5] = 3, [7] = 4 })[k] -- 1st–4th length of the allowed ones
      stations[#stations + 1] = spec
    end
  end
  for _, fluid in ipairs(cfg.fluids or {}) do
    for k = 1, cfg.providers_per_fluid do stations[#stations + 1] = { kind = "provider", item = fluid, name = "Anbieter " .. fluid .. " " .. k } end
    for k = 1, cfg.requesters_per_fluid do stations[#stations + 1] = { kind = "requester", item = fluid, name = "Abnehmer " .. fluid .. " " .. k } end
  end
  return stations
end

--- `count` places spread evenly over the map: a grid of target points, per point the nearest
--- free place (`used` remembers occupied places).
local function spread(places, count, used, span, columns)
  local picked = {}
  if count <= 0 then return picked end
  local k = columns or math.ceil(math.sqrt(count))
  local rows = math.ceil(count / k)
  for i = 0, count - 1 do
    local tx = (i % k + 0.5) / k * span
    local ty = (math.floor(i / k) + 0.5) / rows * span
    local best, best_d
    for j, place in ipairs(places) do
      if not used[j] then
        local dx, dy = place.pa[1] - tx, place.pa[2] - ty
        local d = dx * dx + dy * dy
        if not best_d or d < best_d then best, best_d = j, d end
      end
    end
    if best then
      used[best] = true
      picked[#picked + 1] = best
    end
  end
  return picked
end

--- Fixed train length (min = max) for a requester: only lengths whose trains reach its network
--- (`cfg.lengths[network]`, the network follows from the column of the place as in lasttest.lua).
local function exact_length(cfg, spec, place)
  local column = math.floor(place.pa[1] / BLOCK)
  local net = cfg.networks[#cfg.networks].name
  for _, n in ipairs(cfg.networks) do
    if column <= n.to then net = n.name break end
  end
  local allowed = cfg.lengths and cfg.lengths[net]
  if not allowed then return end
  local length = allowed[(spec.exact - 1) % #allowed + 1]
  spec.min_length, spec.max_length = length, length
  spec.name = spec.name .. (" (nur %d Teile)"):format(length)
end

--- Assign a station to every place: fuel stations and cleanup spread in a grid, providers and
--- requesters scattered over the remaining places with a fixed step (not row by row, otherwise
--- all providers would be in the north); the remaining places become requesters.
function Places.assign(cfg, places, span)
  local specs, used = {}, {}
  for _, j in ipairs(spread(places, cfg.fuel, used, span)) do specs[j] = { kind = "fuel", name = "Tankstelle" } end
  -- cleanup: the first ones, one per fluid, with pumps (only this fluid), the others for all items
  for n, j in ipairs(spread(places, cfg.cleanup, used, span)) do
    local fluid = (cfg.fluids or {})[n]
    specs[j] = fluid and { kind = "cleanup", item = fluid, name = "Cleanup " .. fluid } or { kind = "cleanup", name = "Cleanup", offer = cfg.cleanup_offer }
  end
  -- storage: one per item, 4 × 2 over the map (between the rows of the fuel stations)
  for n, j in ipairs(spread(places, cfg.storage or 0, used, span, 4)) do
    local item = cfg.items[(n - 1) % #cfg.items + 1]
    specs[j] = { kind = "storage", item = item, name = "Lager " .. item }
  end
  local free = {}
  for j = 1, #places do if not used[j] then free[#free + 1] = j end end
  local list = layout(cfg)
  local counters = {}
  local extra = 0
  while #list < #free do
    extra = extra + 1
    local item = cfg.items[((extra - 1) % #cfg.items) + 1]
    counters[item] = (counters[item] or cfg.requesters_per_item) + 1
    list[#list + 1] = { kind = "requester", item = item, name = "Abnehmer " .. item .. " " .. counters[item] }
  end
  local total = #free
  local function gcd(x, y) while y ~= 0 do x, y = y, x % y end return x end
  local step = math.max(1, math.floor(total * 0.618))
  while total > 1 and gcd(step, total) ~= 1 do step = step + 1 end
  for i = 0, total - 1 do specs[free[(i * step) % total + 1]] = list[i + 1] end
  for j, spec in pairs(specs) do
    if spec.exact then exact_length(cfg, spec, places[j]) end
  end
  return specs
end

--- Yard inside the block with its corner at (X, Y): entrance from the northern outer track of the
--- west corridor (right curve to the east), diagonal ladder of switches to YARD_TRACKS parallel
--- depot tracks, diagonal collecting track, exit into the southern outer track of the east corridor.

--- All station places of the grid (n × n blocks): two per corridor section (one per outer side).
--- Vertical: rail x+35 to the south (station to the west), x+61 to the north (to the east).
--- Horizontal: rail y+35 to the west (to the north), y+61 to the east (to the south).
function Places.slots(n, skip, ox, oy)
  local list = {}
  ox, oy = ox or 0, oy or 0
  local function add_slot(o, pa)
    local key = o .. ":" .. pa[1] .. ":" .. pa[2]
    if not skip[key] then list[#list + 1] = { o = o, pa = pa } end
  end
  for k = 0, n do
    for l = 0, n - 1 do
      local x, y0 = BLOCK * k + ox, BLOCK * l + oy
      add_slot("S", { x + 35, y0 + 81 })
      add_slot("N", { x + 61, y0 + 239 })
      local y, x0 = BLOCK * k + oy, BLOCK * l + ox
      add_slot("W", { x0 + 239, y + 35 })
      add_slot("E", { x0 + 81, y + 61 })
    end
  end
  -- sort row by row: consecutive stations are close to each other
  table.sort(list, function(a, b)
    local ra, rb = math.floor(a.pa[2] / BLOCK), math.floor(b.pa[2] / BLOCK)
    if ra ~= rb then return ra < rb end
    if a.pa[1] ~= b.pa[1] then return a.pa[1] < b.pa[1] end
    return a.pa[2] < b.pa[2]
  end)
  return list
end


return Places
