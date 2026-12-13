--- Shares of a delivery per loading stop (second provider: map value "utl-multi-pickup").
local Shares = {}

--- Share of the first provider: total minus the share of the second.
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

--- What is loaded at the loading stop where the train is standing right now.
function Shares.current(delivery)
  if delivery.leg == 2 and delivery.second then return delivery.second.manifest end
  return Shares.first(delivery)
end

return Shares
