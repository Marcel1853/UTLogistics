--- Anteile einer Lieferung je Ladehalt (zweiter Anbieter: Kartenwert „utl-multi-pickup“).
local Shares = {}

--- Anteil des ersten Anbieters: Gesamtmenge minus Anteil des zweiten.
function Shares.first(delivery)
  local second = delivery.second
  if not second then return delivery.manifest end
  local share = {}
  for key, amount in pairs(delivery.manifest) do
    local rest = amount - (second.manifest[key] or 0)
    if rest > 0 then share[key] = rest end
  end
  return share
end

--- Was an dem Ladehalt geladen wird, an dem der Zug gerade steht.
function Shares.current(delivery)
  if delivery.leg == 2 and delivery.second then return delivery.second.manifest end
  return Shares.first(delivery)
end

return Shares
