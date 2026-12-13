--- Scenario "UTL-Netzverbund": four networks on 2 × 2 city blocks, two of them as partners of the
--- network "Eisen" (see netzverbund.lua). It is built in the first tick – scenario scripts run
--- before the mods, whose storage is cleared when the mod starts.
local Verbund = require("__UTLogistics__/scenarios/UTL-Netzverbund/netzverbund")
local Panel = require("__UTLogistics__/scenarios/UTL-Netzverbund/panel")
local Sandbox = require("__UTLogistics__/scripts/lib/sandbox")

local function place(player)
  local surface = game.surfaces[Verbund.SURFACE]
  if not (surface and storage.start) then return end
  player.teleport(surface.find_non_colliding_position("character", storage.start, 20, 1) or storage.start, surface)
  player.cheat_mode = true -- for trying things out: everything available, build instantly
  player.print({ "utl-netzverbund.welcome" })
  Panel.create(player)
end

local function setup()
  script.on_nth_tick(1, nil)
  local force = game.forces["player"]
  force.research_all_technologies() -- practice network: everything researched
  local built = Verbund.setup()
  storage.start = built.start
  for _, area in ipairs(built.areas) do force.chart(built.surface, area) end
  for _, player in pairs(game.players) do place(player) end
end

-- mod update: research new technologies as well, all players in cheat mode
script.on_configuration_changed(Sandbox.refresh)
script.on_init(function() script.on_nth_tick(1, setup) end)
script.on_load(function()
  if not storage.start then script.on_nth_tick(1, setup) end
end)
script.on_event(defines.events.on_player_created, function(event)
  local player = game.get_player(event.player_index)
  if player then place(player) end
end)

-- explanation window: refresh once per second, the button jumps to the next trip
script.on_nth_tick(60, function() Panel.tick() end)
script.on_event(defines.events.on_gui_click, Panel.on_click)
