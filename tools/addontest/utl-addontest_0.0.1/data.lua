-- own signal in the matching UTL signal style (docs: wiki "Signal-Symbole")
local style = settings.startup["utl-signal-style"]
local flat = style and style.value == "flat"
data:extend({ {
  type = "virtual-signal",
  name = "utl-addontest-siding",
  icon = flat and "__base__/graphics/icons/signal/signal-stack-size.png" or "__base__/graphics/icons/rail.png",
  icon_size = 64,
  subgroup = "virtual-signal",
  order = "z[utl-addontest]",
} })

-- UTL signals with own icons (docs: wiki "Signal-Symbole"), fluids only for testing:
--   loading: different per style · unloading: only in the flat style · deliveries: the same for both styles
local fluid = function(name) return { { icon = "__base__/graphics/icons/fluid/" .. name .. ".png", icon_size = 64 } } end
local icons = data.raw["mod-data"]["utl-signal-icons"].data
icons["utl-loading"] = { classic = fluid("water"), flat = fluid("crude-oil") }
icons["utl-unloading"] = { flat = fluid("steam") }
icons["utl-deliveries"] = fluid("lubricant")
