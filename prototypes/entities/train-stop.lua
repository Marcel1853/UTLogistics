-- UTL train stop: normal train stop with UTL logic. Connect chests directly to the
-- train stop. Same replaceable group as the vanilla stop, so existing stops
-- can simply be built over.
local C = require("prototypes.constants")

local entity = table.deepcopy(data.raw["train-stop"]["train-stop"])
entity.name = C.train_stop
entity.icon = nil
entity.icons = { { icon = "__base__/graphics/icons/train-stop.png", tint = C.tint } }
entity.minable = { mining_time = 0.2, result = C.train_stop }
entity.color = C.stop_color
entity.next_upgrade = nil

-- Look (startup setting): own 3D model instead of the vanilla graphics. The boom is in
-- top_animations so that trains pass below it. The vanilla lamps (light1/light2) would be next to the
-- lamps of the model and are left out. The vanilla parts at the rail (rail_overlay_animations) stay, but without the
-- mast base of the vanilla train stop.
if settings.startup["utl-stop-style"].value == "utl" then
  local sprites = require("prototypes.sprites.utl-train-stop")
  entity.animations = sprites.animations
  entity.top_animations = sprites.top_animations
  entity.light1 = nil
  entity.light2 = nil
  -- signal wires are attached to the terminals on the control cabinet of the model; the vanilla connection box would be at the rail
  local connector = {}
  for i, points in ipairs(sprites.circuit_wire_connection_points) do connector[i] = { points = points } end
  entity.circuit_connector = connector
  entity.rail_overlay_animations = require("prototypes.sprites.rail-overlay-compact")
  -- space the model needs in windows and tooltips (measured from the pictures, plus a small margin): it is up to two
  -- tiles higher than the vanilla stop, with the vanilla values its boom is cut off
  entity.drawing_boxes = {
    north = { { -3.1, -4.1 }, { 0.8, 1.1 } },
    east = { { -1.75, -6.4 }, { 1.75, 0.8 } },
    south = { { -0.8, -4.1 }, { 3.1, 1.1 } },
    west = { { -1.75, -4.0 }, { 1.75, 2.75 } }, -- with the parts at the rail below it
  }
end

data:extend({ entity })
