-- Job output (and depot output, below): small constant combinator next to the train stop that outputs the running
-- delivery (positive at the provider, negative at the requester). The player wires it
-- to filter inserters, pumps or displays.
--
-- UTL places it next to every station itself; it cannot be built, cannot be mined and has no
-- recipe. It only collides with rails, so it fits anywhere next to the platform.
local C = require("prototypes.constants")

local entity = table.deepcopy(data.raw["constant-combinator"]["constant-combinator"])
entity.name = C.station_output
entity.icon = nil
entity.icons = { { icon = "__base__/graphics/icons/constant-combinator.png", tint = C.tint } }
entity.minable = nil
entity.next_upgrade = nil
entity.fast_replaceable_group = nil
entity.selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } }
entity.selection_priority = (entity.selection_priority or 50) + 10
entity.collision_box = { { -0.15, -0.15 }, { 0.15, 0.15 } }
entity.collision_mask = { layers = { rail = true } }
entity.hidden = true
entity.hidden_in_factoriopedia = true
-- rotatable: otherwise blueprints with UTL train stops cannot be rotated
entity.flags = { "player-creation", "not-deconstructable", "placeable-off-grid" }

-- Depot output: the same entity next to depots, with its own name and colour – it does not output
-- jobs but the train in the depot, free trains and trains on their way home.
local depot = table.deepcopy(entity)
depot.name = C.depot_output
depot.icons = { { icon = "__base__/graphics/icons/constant-combinator.png", tint = C.depot_tint } }
-- Own look (always, independent of the train stop setting): control box from Blender with a code colour
-- in the image (job output blue, depot output green), connection points of the signal wires on the insulators of the
-- model. The light of the vanilla combinator would be in a different place and is left out.
local function own_look(e, file)
  local s = require("prototypes.sprites." .. file)
  e.sprites = s.animations
  e.circuit_wire_connection_points = s.circuit_wire_connection_points
  e.activity_led_sprites = nil
end
own_look(entity, "utl-station-output")
own_look(depot, "utl-depot-output")

-- Invisible item without a recipe: Factorio only includes buildings with an item in blueprints. That way
-- the output comes along with its wires; nobody can build the ghost (nobody has the item) – UTL builds it
-- itself as soon as the train stop exists (scripts/stations/output.lua, Output.ensure).
-- Count 0: the blueprint does not ask for the item (otherwise it would be listed as missing).
local items = {}
for _, e in ipairs({ entity, depot }) do
  e.placeable_by = { item = e.name, count = 0 }
  items[#items + 1] = {
    type = "item",
    name = e.name,
    icons = e.icons,
    hidden = true,
    hidden_in_factoriopedia = true,
    flags = { "only-in-cursor" },
    subgroup = "circuit-network",
    order = "z[utl]-" .. e.name,
    place_result = e.name,
    stack_size = 1,
  }
end

data:extend({ entity, depot })
data:extend(items)
