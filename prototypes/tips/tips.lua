-- Tips & tricks: own category with example scenes. UTL itself runs in the scenes
-- (mods = { "UTLogistics", "flib" }) – the train is really dispatched, loaded and unloaded.
local code = require("prototypes.tips.simulation-code")

local function simulation(init)
  return { init = init, mods = { "UTLogistics", "flib" }, init_update_count = 60 }
end

local unlock = { type = "research", technology = "utl-station-combinator" }

-- Visible right away: a trigger alone (research) does not work if the technology was already researched
-- before the mod update – then the tips would stay hidden forever. The trigger still
-- suggests them as soon as the research is finished.
local function item(name, order, scene, extra)
  local entry = { type = "tips-and-tricks-item", name = name, category = "utl", order = order, indent = 1,
    trigger = unlock, starting_status = "unlocked", simulation = scene and simulation(code[scene]) }
  for key, value in pairs(extra or {}) do entry[key] = value end
  return entry
end

-- Only how to use the mod – no tips about building rails. Every entry has a scene.
data:extend({
  { type = "tips-and-tricks-item-category", name = "utl", order = "f-[trains]-z[utl]" },
  item("utl-overview", "a", "basic", { is_title = true, indent = 0 }),
  -- "New in UTL": the most important points of the current version, linked from the update notice in the chat
  item("utl-news", "a1", nil, { tag = "[virtual-signal=signal-star]" }),
  -- basics: setting up a train stop
  item("utl-train-stop", "b1", "stop_window", { tag = "[item=utl-train-stop]" }),
  item("utl-combinator", "b2", "combinator", { tag = "[item=utl-station-combinator]" }),
  item("utl-roles", "b3", "roles", { tag = "[item=locomotive]" }),
  item("utl-requests", "b4", "requests", { tag = "[virtual-signal=utl-request-threshold]" }),
  item("utl-values", "b5", "values", { tag = "[virtual-signal=signal-info]" }),
  item("utl-copy", "b6", "copy", { tag = "[item=blueprint]" }),
  -- special stations
  item("utl-depots", "c1", "depots", { tag = "[virtual-signal=utl-trains-free]" }),
  item("utl-fuel", "c2", "fuel", { tag = "[item=coal]" }),
  item("utl-cleanup", "c3", "cleanup", { tag = "[virtual-signal=utl-cleanup-all-items]" }),
  item("utl-cleanup-return", "c4", "cleanup_return", { indent = 2, tag = "[virtual-signal=signal-recycle]" }),
  item("utl-storage", "c5", "storage", { tag = "[item=steel-chest]" }),
  -- networks
  item("utl-networks", "d1", "networks", { tag = "[virtual-signal=utl-network]" }),
  item("utl-network-links", "d2", "links", { indent = 2, tag = "[virtual-signal=utl-trains-borrowed]" }),
  item("utl-network-combinator", "d3", "network_combinator", { indent = 2, tag = "[item=utl-network-combinator]" }),
  -- overview
  item("utl-manager", "e1", "manager", { tag = "[img=utility/search]" }),
  item("utl-manager-networks", "e2", "manager_networks", { indent = 2, tag = "[item=radar]" }),
  item("utl-manager-inventory", "e3", "manager_inventory", { indent = 2, tag = "[item=iron-chest]" }),
})
