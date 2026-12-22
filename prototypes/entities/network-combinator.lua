-- UTL network combinator: copy of the constant combinator, amber. Outputs the state of a
-- UTL network as signals (stock, storage stock, shortage or train counts); the values are set by
-- the script (scripts/readout/), UTL replaces the window with its own.
local C = require("prototypes.constants")

local function tint_layers(sprite_def)
  if type(sprite_def) ~= "table" then return end
  if sprite_def.filename or sprite_def.filenames then
    if not sprite_def.draw_as_shadow and not sprite_def.draw_as_glow and not sprite_def.draw_as_light then
      sprite_def.tint = C.network_tint
    end
    return
  end
  for _, child in pairs(sprite_def) do
    tint_layers(child)
  end
end

local entity = table.deepcopy(data.raw["constant-combinator"]["constant-combinator"])
entity.name = C.network_combinator
entity.icon = nil
entity.icons = { { icon = "__base__/graphics/icons/constant-combinator.png", tint = C.network_tint } }
entity.minable = { mining_time = 0.1, result = C.network_combinator }
entity.fast_replaceable_group = nil
entity.next_upgrade = nil

-- Only tint graphics fields (keys end with "sprites"), no sounds.
for key, value in pairs(entity) do
  if type(key) == "string" and key:sub(-7) == "sprites" then
    tint_layers(value)
  end
end

data:extend({ entity })
