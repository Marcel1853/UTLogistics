--- Open UTL combinators out of reach as well. Factorio opens train stops from any
--- distance, combinators only within reach – there UTL takes over the click. Within
--- reach and in the map view the game opens them itself (on_gui_opened), then nothing happens here.
local C = require("scripts.core.constants")
local Events = require("scripts.core.events")
local Registry = require("scripts.stations.registry")
local StationWindow = require("scripts.gui.station.window")
local Readouts = require("scripts.readout.readouts")
local ReadoutWindow = require("scripts.gui.readout.window")

-- Entity → open. Another entity with a UTL window only needs an entry here.
local OPENERS = {
  [C.station_combinator] = function(player, entity)
    local station = Registry.get_or_add(entity)
    if station then StationWindow.open(player, station) end
  end,
  [C.network_combinator] = function(player, entity)
    local entry = Readouts.get(entity.unit_number) or Readouts.add(entity)
    if entry then ReadoutWindow.open(player, entry) end
  end,
}

Events.on("utl-open-distant", function(event)
  if event.in_gui then return end
  local player = game.get_player(event.player_index)
  local entity = player and player.selected
  if not (player and entity and entity.valid) then return end
  local open = OPENERS[entity.name]
  if not open then return end
  -- with something in the hand (wire, blueprint, item) the click does not mean "open"
  if not player.is_cursor_empty() or entity.force ~= player.force or player.can_reach_entity(entity) then return end
  open(player, entity)
end)
