--- Scenario "UTL-Netzverbund": 2 × 2 city blocks with four networks – to see how linked
--- networks help each other. Rails, sidings and stations are built by the builder of the load test.
---
---   * Star "Eisen" (iron): centre with a depot (4 trains), fuel station and cleanup.
---     Partner "Kupfer" (copper) has no depot of its own – the iron trains do its jobs.
---     Partner "Kohle" (coal) has a depot of its own (2 trains); they help iron but never copper,
---     because partners do not help each other.
---   * "Stein" (stone) is not linked with anyone: own depot (2 trains), own fuel station.
--- At most one train at a time per requester and more trains than requesters – otherwise, with the
--- constant demand of the infinity chests, UTL would soon report "no free train".
---
--- Every network is in its own part of the map (iron in the middle) so that the ways can be seen.
local Builder = require("__UTLogistics__/scenarios/UTL-Lasttest/builder")
local Signs = require("__UTLogistics__/scripts/lib/signs")

local Verbund = {}

Verbund.SURFACE = "utl-netzverbund"

-- Stations per network; `anchor` = map point around which the stations of the network are (map 448 × 448).
local NETS = {
  { name = "Eisen", item = "iron-plate", anchor = { 224, 224 }, depots = 4, providers = 1, requesters = 2,
    fuel = 1, cleanup = 1 },
  { name = "Kupfer", item = "copper-plate", anchor = { 60, 60 }, depots = 0, providers = 1, requesters = 2 },
  { name = "Kohle", item = "coal", anchor = { 390, 60 }, depots = 2, providers = 1, requesters = 2 },
  { name = "Stein", item = "stone", anchor = { 224, 440 }, depots = 2, providers = 1, requesters = 1, fuel = 1 },
}
Verbund.LINKS = { { "Eisen", "Kupfer" }, { "Eisen", "Kohle" } }

--- List of the stations, each with network and wanted place.
local function wanted()
  local list = {}
  for _, net in ipairs(NETS) do
    local function add(kind, label, count, extra)
      for k = 1, count or 0 do
        local spec = { kind = kind, network = net.name, anchor = net.anchor, item = net.item,
          name = net.name .. " · " .. label .. ((count > 1 and kind ~= "depot") and (" " .. k) or "") }
        for key, value in pairs(extra or {}) do spec[key] = value end
        list[#list + 1] = spec
      end
    end
    add("depot", "Depot", net.depots, { cars = 2, item = nil })
    add("provider", "Anbieter", net.providers)
    add("requester", "Abnehmer", net.requesters)
    add("fuel", "Tankstelle", net.fuel, { item = nil })
    add("cleanup", "Cleanup", net.cleanup, { item = nil })
  end
  return list
end

--- Assign places: every station to the free place closest to its network.
local function assign(places)
  local specs = {}
  for _, spec in ipairs(wanted()) do
    local best, best_d
    for j, place in ipairs(places) do
      if not specs[j] then
        local dx, dy = place.pa[1] - spec.anchor[1], place.pa[2] - spec.anchor[2]
        local d = dx * dx + dy * dy
        if not best_d or d < best_d then best, best_d = j, d end
      end
    end
    if best then specs[best] = spec end
  end
  return specs
end

local CFG = { grid = 2, depots = {}, assign = assign }

local function configure(spec)
  local unit = (spec.combinator_entity or spec.stop).unit_number
  local net = { network = spec.network }
  if spec.kind == "depot" then
    remote.call("utl", "configure_station", unit, { mode = "depot" })
  elseif spec.kind == "fuel" then
    remote.call("utl", "configure_station", unit, { mode = "fuel" })
  elseif spec.kind == "cleanup" then
    remote.call("utl", "configure_station", unit, { mode = "cleanup" })
  elseif spec.kind == "provider" then
    remote.call("utl", "configure_station", unit, { mode = "station", provide = true, request = false, max_trains = 2 })
  elseif spec.kind == "requester" then
    remote.call("utl", "configure_station", unit,
      { mode = "station", provide = false, request = true, request_threshold = 500, max_trains = 1 })
    remote.call("utl", "set_request", unit, 1, { type = "item", name = spec.item }, 4000)
  end
  remote.call("utl", "configure_station", unit, net)
end

-- Explanations (utl-sign.verbund-…): one per network, depots have their own.
-- vector to the right per direction of travel of the train stop (display panel between siding and main track)
local RIGHT = { [0] = { 1, 0 }, [4] = { 0, 1 }, [8] = { -1, 0 }, [12] = { 0, -1 } }

local function sign(spec, placed)
  local group = spec.network .. (spec.kind == "depot" and ":depot" or "")
  if placed[group] then return end -- one sign per network, plus one at the depot
  placed[group] = true
  local stop = spec.stop
  local r = RIGHT[stop.direction] or RIGHT[0]
  local key = "verbund-" .. (spec.kind == "depot" and "depot-" or "") .. string.lower(spec.network)
  Signs.place(stop.surface, { stop.position.x - 5 * r[1], stop.position.y - 5 * r[2] }, key,
    { type = "virtual", name = "utl-network" })
end

--- Build the network, configure the stations, link the stars. Returns the build result.
--- `surface_name` (optional): build on another surface (scenario UTL-Planeten-Test).
function Verbund.setup(surface_name)
  CFG.surface = surface_name or Verbund.SURFACE
  local built = Builder.build(CFG)
  local surface_index = built.surface.index
  local placed = {}
  for _, spec in ipairs(built.stations) do
    configure(spec)
    sign(spec, placed)
  end
  -- Link without the research limit: the scenario researches everything anyway, but in the first tick
  -- the force may still be without research → limit via a researched level III
  local force = game.forces["player"]
  force.technologies["utl-networks-3"].researched = true
  for _, link in ipairs(Verbund.LINKS) do
    local ok = remote.call("utl", "link_networks", surface_index, link[1], link[2])
    log(("[VERBUND] %s ↔ %s: %s"):format(link[1], link[2], tostring(ok)))
  end
  log(("[VERBUND] gebaut: %d Stationen, %d Züge, Gleise %d (%d fehlgeschlagen), Signale %d (%d fehlgeschlagen), Kabel fehlgeschlagen %d")
    :format(#built.stations, #built.trains, built.stats.rails, built.stats.failed, built.stats.signals,
      built.stats.signals_failed, built.stats.wires_failed))
  log(("[VERBUND] %d Anzeigefelder"):format(built.surface.count_entities_filtered({ name = "display-panel" })))
  -- start at the iron depot
  for _, spec in ipairs(built.stations) do
    if spec.network == "Eisen" and spec.kind == "depot" then
      built.start = { x = spec.stop.position.x, y = spec.stop.position.y - 6 }
      break
    end
  end
  return built
end

return Verbund
