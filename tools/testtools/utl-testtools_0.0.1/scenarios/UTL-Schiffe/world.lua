--- Scenario "UTL-Schiffe": the circular track (the same as in "UTL-Beispiele") as a waterway.
--- Water is only below the waterways – so inserters and chests are right on the shore.
--- Signals become buoys, train stops UTL ports; the combinators of the circular track are left out.
local Ring = require("__UTLogistics__/scenarios/UTL-Beispiele/rundkurs")

local World = {}

local RAILS = { S = "straight-rail", A = "curved-rail-a", B = "curved-rail-b", H = "half-diagonal-rail" }
local WATER = { S = "straight-waterway", A = "curved-waterway-a", B = "curved-waterway-b", H = "half-diagonal-waterway" }
local SIGNALS = { G = "buoy", K = "chain_buoy" }

--- Build the circular track. Returns { ports = { ["x/y"] = port }, failed = number }.
function World.build(surface, force)
  local failed = 0
  -- 1. Where is water? Place every piece of rail on land once, remember its area, remove it again.
  local water, tiles = {}, {}
  for _, e in ipairs(Ring) do
    if RAILS[e[1]] then
      local rail = surface.create_entity({ name = RAILS[e[1]], position = { e[2], e[3] }, direction = e[4], force = force })
      if rail then
        local box = rail.bounding_box
        for x = math.floor(box.left_top.x), math.ceil(box.right_bottom.x) - 1 do
          for y = math.floor(box.left_top.y), math.ceil(box.right_bottom.y) - 1 do
            local key = x .. "/" .. y
            if not water[key] then
              water[key] = true
              tiles[#tiles + 1] = { name = "water", position = { x, y } }
            end
          end
        end
        rail.destroy()
      end
    end
  end
  surface.set_tiles(tiles)
  -- 2. First all waterways, then buoys and ports (a buoy without a way slips away otherwise)
  local ports = {}
  for _, only_ways in ipairs({ true, false }) do
    for _, e in ipairs(Ring) do
      local kind = e[1]
      if (WATER[kind] ~= nil) == only_ways then
        local name = WATER[kind] or SIGNALS[kind] or ((kind == "T" or kind == "V") and "utl-port") or nil
        if name then
          local made = surface.create_entity({ name = name, position = { e[2], e[3] }, direction = e[4], force = force,
            raise_built = name == "utl-port" })
          if not made then
            failed = failed + 1
          elseif name == "utl-port" then
            ports[e[2] .. "/" .. e[3]] = made
          end
        end
      end
    end
  end
  return { ports = ports, failed = failed, water = #tiles }
end

return World
