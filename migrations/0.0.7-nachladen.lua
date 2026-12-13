--- Top up (0.0.7): add the index "deliveries per requester". Runs once per save,
--- before on_configuration_changed – so check whether the tables exist yet.
local deliveries = storage.deliveries
if not deliveries then return end

local by_requester = deliveries.by_requester or {}
for id, delivery in pairs(deliveries.active or {}) do
  local unit = delivery.requester
  if unit then
    local set = by_requester[unit]
    if not set then
      set = {}
      by_requester[unit] = set
    end
    set[id] = true
  end
end
deliveries.by_requester = by_requester
