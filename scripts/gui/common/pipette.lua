--- Pipette (Q) für alle UTL-Fenster: Jedes Feld, das im Tag `utl_ware` seinen Waren-Schlüssel trägt
--- ("art|name|qualität"), gibt diese Ware in die Hand. Slots aus Widgets.add_slot haben den Tag immer.
--- Auswahlknöpfe, die das Spiel selbst pipettiert (nicht gesperrt), bekommen ihn nicht – sonst doppelt.
local Events = require("scripts.core.events")
local Util = require("scripts.lib.util")

local Pipette = {}

--- Tooltip-Zeile „Q: Ware in die Hand nehmen“ (mit der Taste, die der Spieler eingestellt hat).
Pipette.hint = { "utl-gui.pipette-hint" }

--- Ware in die Hand geben. Liefert true, wenn es geklappt hat; virtuelle Signale, Parameter-Platzhalter
--- und entfernte Waren liefern false.
function Pipette.ware(player, key)
  if not (player and key) then return false end
  local kind, name, quality = Util.split_key(key)
  local proto = (kind == "item" and prototypes.item[name]) or (kind == "fluid" and prototypes.fluid[name]) or nil
  if not proto or (kind == "item" and proto.parameter) then return false end -- Platzhalter sind keine Ware
  return player.pipette(proto, quality or "normal", true)
end

--- Tastendruck über einem GUI-Feld. Liefert true, wenn etwas in die Hand kam.
function Pipette.on_key(event)
  local element = event.element
  if not (element and element.valid) then return false end
  local key = element.tags.utl_ware
  if type(key) ~= "string" then return false end
  return Pipette.ware(game.get_player(event.player_index), key)
end

Events.on("utl-pipette", Pipette.on_key)

return Pipette
