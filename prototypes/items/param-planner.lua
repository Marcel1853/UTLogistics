-- Parameter planner: selection tool like the blueprint planner. Drag an area → window: what should be asked
-- when placing → finished blueprint in the cursor. When placing it, UTL asks for the
-- values in a small window (scripts/parameter/). Available via the button in the shortcut bar.

-- UTL logo (from thumbnail.png) with the game's parameter mark at the bottom right
local ICONS = {
  { icon = "__UTLogistics__/graphics/icons/utl-logo.png", icon_size = 64 },
  { icon = "__base__/graphics/icons/parameter/parameter-0.png", icon_size = 64, scale = 0.25, shift = { 8, 8 } },
}
local SELECT = { border_color = { r = 0.3, g = 0.75, b = 1 }, cursor_box_type = "copy", mode = { "blueprint", "any-entity" },
  ignore_cannot_select_tiles = true } -- 2.1: "blueprint" no longer includes entities/tiles

data:extend({
  {
    type = "selection-tool",
    name = "utl-param-planner",
    icons = ICONS,
    flags = { "only-in-cursor", "not-stackable", "spawnable" },
    subgroup = "tool",
    order = "z[utl]-a[param-planner]",
    stack_size = 1,
    select = SELECT,
    alt_select = SELECT,
  },
  {
    type = "shortcut",
    name = "utl-param-planner",
    action = "spawn-item",
    item_to_spawn = "utl-param-planner",
    icons = ICONS,
    small_icons = ICONS,
    order = "u[utl]-c[param-planner]",
  },
})
