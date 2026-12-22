local C = require("prototypes.constants")

local RED, GREEN = "automation-science-pack", "logistic-science-pack"
local BLUE, PURPLE = "chemical-science-pack", "production-science-pack"
local YELLOW = "utility-science-pack"

-- Start of UTL in two steps: first the station combinator (turns a normal train stop into a UTL station), then the UTL
-- train stop, whose recipe needs the combinator. The combinator is the cheap way in; the train stop costs more and
-- needs chemical science.
local function start(name, icon, recipe, prerequisites, count, packs)
  local ingredients = {}
  for _, pack in ipairs(packs) do ingredients[#ingredients + 1] = { pack, 1 } end
  return {
    type = "technology",
    name = name,
    icons = { { icon = icon, icon_size = 256, tint = C.tint } },
    effects = { { type = "unlock-recipe", recipe = recipe } },
    prerequisites = prerequisites,
    unit = { count = count, ingredients = ingredients, time = 30 },
  }
end

data:extend({
  start("utl-station-combinator", "__base__/graphics/technology/circuit-network.png", C.station_combinator,
    { "automated-rail-transportation", "circuit-network" }, 75, { RED, GREEN }),
  start("utl-train-logistics", "__base__/graphics/technology/automated-rail-transportation.png", C.train_stop,
    { "utl-station-combinator", "chemical-science-pack" }, 150, { RED, GREEN, BLUE }),
})

-- Further technologies: loading control (wagon filters + job output) and extra networks in three
-- levels. The script checks the effect (scripts/core/unlocks.lua); only the description is here.
-- With the map setting "UTL features need research" = off all are available immediately.
local function upgrade(name, icon, prerequisites, count, packs, effect)
  local ingredients = {}
  for _, pack in ipairs(packs) do ingredients[#ingredients + 1] = { pack, 1 } end
  return {
    type = "technology",
    name = name,
    icons = { { icon = icon, icon_size = 256, tint = C.tint } },
    -- If the name ends with "-<number>", Factorio otherwise looks for the translation without the number
    -- (technology-name.utl-networks) – so set the texts explicitly.
    localised_name = { "technology-name." .. name },
    localised_description = { "technology-description." .. name },
    effects = { { type = "nothing", effect_description = effect } },
    prerequisites = prerequisites,
    unit = { count = count, ingredients = ingredients, time = 30 },
  }
end

local RAIL_ICON = "__base__/graphics/technology/automated-rail-transportation.png"
local CIRCUIT_ICON = "__base__/graphics/technology/circuit-network.png"

data:extend({
  upgrade("utl-loading-control", CIRCUIT_ICON, { "utl-train-logistics" }, 150, { RED, GREEN },
    { "utl-tech-effect.loading-control" }),
  -- storage (advanced players): station type "Storage"
  upgrade("utl-storage", CIRCUIT_ICON, { "utl-loading-control", "chemical-science-pack" }, 200,
    { RED, GREEN, BLUE }, { "utl-tech-effect.storage" }),
  -- more items per storage: 8 → 12 → 16 → 20 (effect in scripts/core/unlocks.lua)
  upgrade("utl-storage-2", CIRCUIT_ICON, { "utl-storage" }, 250, { RED, GREEN, BLUE },
    { "utl-tech-effect.storage-slots", "12" }),
  upgrade("utl-storage-3", CIRCUIT_ICON, { "utl-storage-2", "production-science-pack" }, 400,
    { RED, GREEN, BLUE, PURPLE }, { "utl-tech-effect.storage-slots", "16" }),
  upgrade("utl-storage-4", CIRCUIT_ICON, { "utl-storage-3", "utility-science-pack" }, 500,
    { RED, GREEN, BLUE, PURPLE, YELLOW }, { "utl-tech-effect.storage-slots", "20" }),
  upgrade("utl-networks-1", RAIL_ICON, { "utl-train-logistics" }, 100, { RED, GREEN },
    { "utl-tech-effect.networks", "1" }),
  upgrade("utl-networks-2", RAIL_ICON, { "utl-networks-1", "chemical-science-pack" }, 200, { RED, GREEN, BLUE },
    { "utl-tech-effect.networks", "2" }),
  upgrade("utl-networks-3", RAIL_ICON, { "utl-networks-2", "production-science-pack" }, 300,
    { RED, GREEN, BLUE, PURPLE }, { "utl-tech-effect.networks", "3" }),
})

-- Network combinator: outputs the state of a network as signals (stock, storage, shortage, trains).
-- A real entity, hence unlock-recipe instead of "nothing". Blue science: the recipe needs
-- advanced circuits (plastic, so oil).
local readout = upgrade("utl-network-combinator", CIRCUIT_ICON, { "utl-loading-control", "chemical-science-pack" }, 150,
  { RED, GREEN, BLUE }, nil)
readout.effects = { { type = "unlock-recipe", recipe = C.network_combinator } }
data:extend({ readout })
