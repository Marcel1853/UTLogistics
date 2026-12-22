--- Scenario "UTL-Beispiele": small network for trying things out instead of measuring.
--- It is built in the first tick – scenario scripts run before the mods, whose storage is cleared
--- when the mod starts.
local Build = require("__UTLogistics__/scenarios/UTL-Beispiele/build")
local place_signs = require("__UTLogistics__/scenarios/UTL-Beispiele/signs")
local Panel = require("__UTLogistics__/scenarios/UTL-Beispiele/panel")
local place_readout = require("__UTLogistics__/scenarios/UTL-Beispiele/readout")
local Sandbox = require("__UTLogistics__/scripts/lib/sandbox")

local function place(player)
  local surface = game.surfaces["utl-beispiele"]
  if not (surface and storage.start) then return end
  player.teleport(surface.find_non_colliding_position("character", storage.start, 20, 1) or storage.start, surface)
  player.cheat_mode = true -- for trying things out: everything available, build instantly
  player.print({ "utl-beispiele.welcome" })
  Panel.create(player)
end

--- Second step: connect pumps to the job outputs (see Build.wire).
local function wire()
  script.on_nth_tick(30, nil)
  if storage.made and not storage.wired then
    storage.wired = true
    log(("[BEISPIELE] %d Pumpen an der Auftrags-Ausgabe"):format(Build.wire(storage.made)))
  end
end

local function setup()
  script.on_nth_tick(1, nil)
  local made = Build.run()
  storage.made = made
  script.on_nth_tick(30, wire)
  storage.start = made.start
  storage.area = made.area
  local force = game.forces["player"]
  force.chart(made.surface, made.area)
  force.research_all_technologies() -- practice network: everything researched
  local signs = place_signs(made.stops)
  local readout = place_readout(made.surface, made.start)
  log(("[BEISPIELE] gebaut: Züge %s/%s, %d Objekte nicht gesetzt, %d Anzeigefelder, Netz-Kombinator %s")
    :format(tostring(made.train ~= nil), tostring(made.fluid_train ~= nil), made.failed, signs, tostring(readout)))
  for _, player in pairs(game.players) do place(player) end
end

-- mod update: research new technologies as well, all players in cheat mode
script.on_configuration_changed(Sandbox.refresh)
script.on_init(function() script.on_nth_tick(1, setup) end)
script.on_load(function()
  -- After loading, the registered intervals are gone: register what is still open again.
  if not storage.start then
    script.on_nth_tick(1, setup)
  elseif not storage.wired then
    script.on_nth_tick(30, wire)
  end
end)
script.on_event(defines.events.on_player_created, function(event)
  local player = game.get_player(event.player_index)
  if player then place(player) end
end)

-- explanation window: refresh once per second, the button switches the tracked train
script.on_nth_tick(60, Panel.tick)
script.on_event(defines.events.on_gui_click, Panel.on_click)
