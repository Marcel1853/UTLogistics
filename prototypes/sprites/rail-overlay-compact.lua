-- Rail parts of the vanilla train stop for the look "UTL compact": only sections of the vanilla graphics
-- (train-stop-ground.png, one 386 × 377 field per direction). The mast base (triangle) and the box in front of it
-- belong to the vanilla mast and would float in the air next to our model – they are left out. Where a vanilla cable
-- ran to the mast, the section reaches up to the cable duct of the model.
local FILE = "__base__/graphics/entity/train-stop/train-stop-ground.png"
local W, H = 386, 377
local BASE_SHIFT_Y = -0.75 / 32 -- as in the vanilla train stop

-- sections { x, y, width, height } in the field of the direction
local CUTS = {
  north = { { 0, 0, 132, 377 } },
  east = { { 0, 0, 386, 130 }, { 200, 130, 70, 35 } },
  south = { { 256, 0, 130, 377 } },
  west = { { 0, 276, 386, 101 }, { 86, 212, 33, 64 } },
}

local result = {}
for index, direction in ipairs({ "north", "east", "south", "west" }) do
  local layers = {}
  for _, cut in ipairs(CUTS[direction]) do
    local x, y, w, h = cut[1], cut[2], cut[3], cut[4]
    layers[#layers + 1] = {
      filename = FILE,
      x = (index - 1) * W + x,
      y = y,
      width = w,
      height = h,
      -- centre of the section relative to the centre of the field, 64 pixels per tile (scale 0.5)
      shift = { (x + w / 2 - W / 2) / 64, (y + h / 2 - H / 2) / 64 + BASE_SHIFT_Y },
      scale = 0.5,
    }
  end
  result[direction] = { layers = layers }
end
return result
