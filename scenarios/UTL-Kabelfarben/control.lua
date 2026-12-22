--- Scenario "UTL-Kabelfarben": which wire colours of a train stop count as stock? Since Factorio 2.1 a train stop can
--- be set to read only one colour and to send to only one colour. The scenario goes through seven settings at a provider
--- and a requester and compares what UTL sees with what is in the chests. After that the player can click the settings.
--- The player can also set them at the train stop: "Circuit connection", checkboxes R and G at input and output.
local World = require("__UTLogistics__/scenarios/UTL-Kabelfarben/world")
local Panel = require("__UTLogistics__/scenarios/UTL-Kabelfarben/panel")
local Sandbox = require("__UTLogistics__/scripts/lib/sandbox")

local RED, GREEN, BOTH = { red = true, green = false }, { red = false, green = true }, { red = true, green = true }
-- { key of the text (utl-farben.row-…), reads, sends to }
local SETTINGS = {
  { "standard", BOTH, BOTH },
  { "send-red", BOTH, RED },
  { "send-green", BOTH, GREEN },
  { "read-red", RED, BOTH },
  { "read-green", GREEN, BOTH },
  { "read-green-send-red", GREEN, RED },
  { "read-red-send-green", RED, GREEN },
}
local FIRST_WAIT = 12 * 60 -- the trains drive up to the train stops first
local STEP = 5 * 60 -- this long every setting is shown

local ROWS = {}
for i, setting in ipairs(SETTINGS) do ROWS[i] = setting[1] end

local function apply(i)
  World.set_colours(storage.demo.provider, SETTINGS[i][2], SETTINGS[i][3])
  World.set_colours(storage.demo.requester, SETTINGS[i][2], SETTINGS[i][3])
end

local function enter(player)
  local demo = storage.demo
  player.teleport(demo.surface.find_non_colliding_position("character", demo.start, 10, 0.5) or demo.start, demo.surface)
  player.cheat_mode = true
  Panel.create(player, ROWS)
end

local function setup()
  script.on_nth_tick(1, nil)
  local force = game.forces["player"]
  force.research_all_technologies()
  storage.demo = World.build()
  storage.demo.step, storage.demo.next = 1, game.tick + FIRST_WAIT
  apply(1)
  force.chart(storage.demo.surface, { { -40, -15 }, { 40, 35 } })
  for _, player in pairs(game.players) do enter(player) end
end

--- What UTL sees and what it should see; nil if a train stop has been removed.
local function measure()
  local demo = storage.demo
  local reads = World.colours(demo.provider)
  local reads_requester = World.colours(demo.requester)
  if not (reads and reads_requester) then return nil end
  local provider = remote.call("utl", "get_station", demo.provider.stop.unit_number) --[[@as table?]]
  local requester = remote.call("utl", "get_station", demo.requester.stop.unit_number) --[[@as table?]]
  if not (provider and requester) then return nil end
  return {
    offers = provider.provide[World.KEY] or 0, offers_expected = World.stock(demo.provider, reads),
    requests = requester.request[World.KEY] or 0,
    requests_expected = math.max(World.WANTED - World.stock(demo.requester, reads_requester), 0),
  }
end

-- twice per second: labels and window, every few seconds the next setting
local function tick()
  local demo = storage.demo
  if not demo then return end
  local m = measure()
  if not m then return end
  demo.provider.label.text = { "utl-farben.label-provider", Panel.value(m.offers, m.offers_expected) }
  demo.requester.label.text = { "utl-farben.label-requester", Panel.value(m.requests, m.requests_expected) }
  local reads, sends = World.colours(demo.provider)
  Panel.now(reads, sends, m)
  if not demo.step or game.tick < demo.next then return end
  Panel.result(demo.step, m)
  log(("[FARBEN] %s offers %d/%d requests %d/%d"):format(ROWS[demo.step], m.offers, m.offers_expected, m.requests, m.requests_expected))
  demo.next = game.tick + STEP
  if demo.step < #SETTINGS then
    demo.step = demo.step + 1
    apply(demo.step)
  else
    demo.step = nil -- finished: from now on the player decides
    apply(1)
  end
end

-- mod update: research new technologies as well, all players in cheat mode
script.on_configuration_changed(Sandbox.refresh)
script.on_init(function() script.on_nth_tick(1, setup) end)
script.on_load(function()
  if not storage.demo then script.on_nth_tick(1, setup) end
end)
script.on_nth_tick(30, tick)

script.on_event(defines.events.on_player_created, function(event)
  local player = game.get_player(event.player_index)
  if player and storage.demo then enter(player) end
end)

script.on_event(defines.events.on_gui_click, function(event)
  local clicked = storage.demo and Panel.on_click(event)
  if not clicked then return end
  if clicked == "replay" then
    storage.demo.step, storage.demo.next = 1, game.tick + STEP
    apply(1)
  else
    storage.demo.step = nil
    apply(clicked)
  end
end)
