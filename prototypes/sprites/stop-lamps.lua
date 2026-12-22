-- Coloured lamps of the train stops (0.0.19, startup setting "utl-station-lamps"): the two lamps on top of
-- the train stop are controlled by the game itself (yellow/red), no mod can change their colour. So UTL
-- draws tinted lamps over them at runtime (scripts/stations/lamps.lua). Shape, position and size
-- come from light1/light2 of the vanilla train stop; the images are white versions of the yellow
-- lamps (graphics/entity/stop-lamps/) so that every colour can be tinted cleanly.
-- Always defined, even if the setting is off: otherwise a save with drawn lamps refers to missing
-- sprites on load (the lamps are then removed in on_configuration_changed).

local base = data.raw["train-stop"]["train-stop"]
local DIR = "__UTLogistics__/graphics/entity/stop-lamps/"
local sprites = {}
for n, light in ipairs({ base.light1, base.light2 }) do
  for _, direction in ipairs({ "north", "east", "south", "west" }) do
    local picture = light and light.picture and light.picture[direction]
    if picture and picture.filename then
      local sprite = table.deepcopy(picture)
      sprite.type = "sprite"
      sprite.name = "utl-stop-lamp-" .. direction .. "-" .. n
      sprite.filename = DIR .. picture.filename:match("[^/]+$")
      sprite.draw_as_glow = true
      sprites[#sprites + 1] = sprite
    end
  end
end
data:extend(sprites)
