-- Settings combinator: invisible constant combinator on every station. Requests, role and values of the
-- station are in sections that are switched off (they put nothing on the wire). That way Factorio
-- recognises blueprint parameters in it and asks for them when placing; UTL then reads the
-- chosen values back (scripts/stations/settings-combinator.lua).
--
-- Invisible, not clickable, collides with nothing (lies on the train stop), no wire.
local C = require("prototypes.constants")

local EMPTY = { filename = "__core__/graphics/empty.png", size = 1, priority = "extra-high" }
local EMPTY4 = { north = EMPTY, east = EMPTY, south = EMPTY, west = EMPTY }

local entity = table.deepcopy(data.raw["constant-combinator"]["constant-combinator"])
entity.name = C.station_settings
entity.icon = nil
entity.icons = { { icon = "__base__/graphics/icons/constant-combinator.png", tint = C.tint } }
entity.minable = nil
entity.next_upgrade = nil
entity.fast_replaceable_group = nil
entity.selection_box = nil
entity.collision_box = { { -0.1, -0.1 }, { 0.1, 0.1 } }
entity.collision_mask = { layers = {} }
entity.sprites = EMPTY4
entity.activity_led_sprites = EMPTY4
entity.circuit_wire_max_distance = 0
entity.draw_circuit_wires = false
entity.draw_copper_wires = false
entity.hidden = true
entity.hidden_in_factoriopedia = true
-- rotatable: otherwise blueprints with UTL train stops cannot be rotated
entity.flags = { "player-creation", "not-deconstructable", "placeable-off-grid",
  "not-selectable-in-game", "not-on-map", "not-flammable" }
-- as with the output: it only gets into blueprints with an item (prototypes/entities/station-output.lua);
-- count 0: the blueprint does not ask for the item (otherwise it would be listed as missing)
entity.placeable_by = { item = entity.name, count = 0 }

data:extend({
  entity,
  {
    type = "item",
    name = entity.name,
    icons = entity.icons,
    hidden = true,
    hidden_in_factoriopedia = true,
    flags = { "only-in-cursor" },
    subgroup = "circuit-network",
    order = "z[utl]-" .. entity.name,
    place_result = entity.name,
    stack_size = 1,
  },
})
