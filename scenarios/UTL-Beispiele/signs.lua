--- Display panels with explanations at the stations of the example scenario (key = position of the
--- train stop in the blueprint, as in build.lua). One panel in front of each train stop.
local Signs = require("__UTLogistics__/scripts/lib/signs")

-- position of the train stop → locale key utl-sign.<key>
local TEXTS = {
  ["65/3"] = "bsp-mixed", ["115/3"] = "bsp-workshop", ["69/19"] = "fuel-low", ["115/19"] = "bsp-copper",
  ["11/41"] = "bsp-depot", ["137/61"] = "bsp-depot2", ["79/83"] = "bsp-tanks", ["33/83"] = "bsp-oil",
  ["33/99"] = "bsp-water", ["83/99"] = "cleanup",
}

-- vector forwards per direction of travel of the train stop
local AHEAD = { [0] = { 0, -1 }, [4] = { 1, 0 }, [8] = { 0, 1 }, [12] = { -1, 0 } }

return function(stops)
  local placed = 0
  for key, text in pairs(TEXTS) do
    local stop = stops[key]
    if stop and stop.valid then
      local f = AHEAD[stop.direction] or AHEAD[0]
      if Signs.place(stop.surface, { stop.position.x + 3 * f[1], stop.position.y + 3 * f[2] }, text,
        { type = "item", name = "utl-train-stop" }) then
        placed = placed + 1
      end
    end
  end
  return placed
end
