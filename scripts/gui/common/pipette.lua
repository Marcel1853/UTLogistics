--- Pipette (Q) für eigene GUI-Felder: gibt dem Spieler die Ware eines Signals in die Hand. Nur für Felder,
--- die Factorio selbst nicht pipettiert (gesperrte Auswahlknöpfe) – sonst passiert es doppelt.
local Pipette = {}

--- `signal` = SignalFilter bzw. SignalID ({ type?, name, quality? }). Liefert true, wenn es geklappt hat;
--- virtuelle Signale, Parameter-Platzhalter und entfernte Waren liefern false.
function Pipette.signal(player, signal)
  if not (player and signal and signal.name) then return false end
  local kind = signal.type or "item" -- Factorio lässt type bei Waren weg
  local proto = (kind == "item" and prototypes.item[signal.name]) or (kind == "fluid" and prototypes.fluid[signal.name]) or nil
  if not proto or (kind == "item" and proto.parameter) then return false end -- Platzhalter sind keine Ware
  return player.pipette(proto, signal.quality or "normal", true)
end

return Pipette
