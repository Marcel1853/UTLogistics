--- Pipette (Q) for all UTL windows: every field that carries its item key in the tag `utl_ware`
--- ("kind|name|quality") puts this item into the hand. Slots from Widgets.add_slot always have the tag.
--- Choose buttons that the game pipettes itself (not locked) do not get it – otherwise it would happen twice.
local Events = require("scripts.core.events")
local Util = require("scripts.lib.util")

local Pipette = {}

--- Tooltip line "Q: take the item into the hand" (with the key the player has set).
Pipette.hint = { "utl-gui.pipette-hint" }

--- Put an item into the hand. Returns true if it worked; virtual signals, parameter placeholders
--- and removed items return false.
function Pipette.ware(player, key)
  if not (player and key) then return false end
  local kind, name, quality = Util.split_key(key)
  local proto = (kind == "item" and prototypes.item[name]) or (kind == "fluid" and prototypes.fluid[name]) or nil
  if not proto or (kind == "item" and proto.parameter) then return false end -- placeholders are not cargo
  return player.pipette(proto, quality or "normal", true)
end

--- Key press over a GUI field. Returns true if something was put into the hand.
function Pipette.on_key(event)
  local element = event.element
  if not (element and element.valid) then return false end
  local key = element.tags.utl_ware
  if type(key) ~= "string" then return false end
  return Pipette.ware(game.get_player(event.player_index), key)
end

Events.on("utl-pipette", Pipette.on_key)

return Pipette
