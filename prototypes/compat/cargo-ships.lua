-- Cargo Ships: a UTL port, built from the port of the
-- installed mod. Nothing is copied – the graphics come from cargo-ships-graphics
-- (LGPL v3), which Cargo Ships always brings along. Without Cargo Ships there is no UTL port.
if not mods["cargo-ships"] then return end
local port = data.raw["train-stop"]["port"]
local port_item = data.raw["item"]["port"]
if not (port and port_item) then return end

local C = require("prototypes.constants")

-- icon of the port with the UTL tint (port icon: icon + icon_size or icons)
local function tinted_icons(source)
  if source.icons then
    local icons = table.deepcopy(source.icons)
    for _, layer in pairs(icons) do layer.tint = C.tint end
    return icons
  end
  return { { icon = source.icon, icon_size = source.icon_size, tint = C.tint } }
end

local entity = table.deepcopy(port)
entity.name = C.utl_port
entity.icons = tinted_icons(port)
entity.icon, entity.icon_size = nil, nil
entity.minable = { mining_time = 1, result = C.utl_port }
entity.color = C.stop_color
entity.next_upgrade = nil

local item = table.deepcopy(port_item)
item.name = C.utl_port
item.icons = tinted_icons(port_item)
item.icon, item.icon_size = nil, nil
item.place_result = C.utl_port
item.order = (port_item.order or "") .. "-u[utl-port]"

local recipe = {
  type = "recipe",
  name = C.utl_port,
  enabled = false,
  ingredients = {
    { type = "item", name = "port", amount = 1 },
    { type = "item", name = "electronic-circuit", amount = 10 },
    { type = "item", name = "steel-plate", amount = 5 },
    { type = "item", name = "copper-cable", amount = 10 },
  },
  results = { { type = "item", name = C.utl_port, amount = 1 } },
}

data:extend({ entity, item, recipe })

local SWAP_ICONS = {
  { icon = "__base__/graphics/icons/rail.png", icon_size = 64, scale = 0.32, shift = { -6, -6 } },
  { icon = "__cargo-ships-graphics__/graphics/icons/water_rail.png", icon_size = 64, scale = 0.32, shift = { 6, 6 } },
  { icon = "__base__/graphics/icons/arrows/signal-rightwards-leftwards-arrow.png", icon_size = 64, scale = 0.2,
    shift = { 8, -8 } },
}

-- button "Blueprint: rail ↔ waterway" (scripts/compat/cargo-ships.lua); icon from the
-- installed graphics mod (reference, not a copy)
data:extend({
  {
    type = "shortcut",
    name = "utl-blueprint-water",
    action = "lua",
    -- rail at the top left, double arrow at the top right, waterway (blue arrow of Cargo Ships) at the bottom right
    icons = SWAP_ICONS,
    small_icons = SWAP_ICONS,
    order = "u[utl]-b[blueprint-water]",
  },
})

-- Unlocked with the technology that also brings the port of Cargo Ships (before that the ingredient
-- "port" is missing); without it with "Unified Train Logistics" like the UTL train stop
local tech = data.raw["technology"]["automated_water_transport"] or data.raw["technology"]["utl-train-logistics"]
if tech then
  tech.effects = tech.effects or {}
  table.insert(tech.effects, { type = "unlock-recipe", recipe = C.utl_port })
end
