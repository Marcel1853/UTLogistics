--- UTL-Kombinatoren auch außerhalb der Reichweite öffnen (Wunsch Marcel, 11.12.2026). Haltestellen öffnet
--- Factorio aus jeder Entfernung, Kombinatoren nur in Reichweite – dort übernimmt UTL den Klick. In
--- Reichweite und in der Kartenansicht öffnet das Spiel selbst (on_gui_opened), dann passiert hier nichts.
local C = require("scripts.core.constants")
local Events = require("scripts.core.events")
local Registry = require("scripts.stations.registry")
local StationWindow = require("scripts.gui.station.window")
local Readouts = require("scripts.readout.readouts")
local ReadoutWindow = require("scripts.gui.readout.window")

-- Bauteil → Öffnen. Ein weiteres Bauteil mit UTL-Fenster braucht hier nur einen Eintrag.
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
  -- mit etwas in der Hand (Kabel, Blaupause, Ware) ist der Klick kein Öffnen
  if not player.is_cursor_empty() or entity.force ~= player.force or player.can_reach_entity(entity) then return end
  open(player, entity)
end)
