--- Choosing trains with add-ons (register_train_filter): if a station with an add-on role is involved
--- in a trip, every registered add-on may see the candidates once per dispatch and return a
--- list of allowed train IDs in the preferred order. Without an add-on role or without a filter
--- this costs nothing (no remote.call).
local Addons = require("scripts.api.addons")

local TrainFilter = {}

--- `best` = list { record, amount, distance } (best first). Returns the filtered list.
function TrainFilter.apply(best, provider, requester, key)
  if not (provider.config.addon_role or requester.config.addon_role) then return best end
  local filters = Addons.list("filters")
  if not filters[1] or not best[1] then return best end
  for _, entry in ipairs(filters) do
    local ids, by_id = {}, {}
    for i, candidate in ipairs(best) do
      ids[i] = candidate.record.id
      by_id[candidate.record.id] = candidate
    end
    local ok, allowed = Addons.call(entry.mod, entry.interface, entry.build, ids, {
      provider = provider.unit, requester = requester.unit, key = key,
      provider_role = provider.config.addon_role, requester_role = requester.config.addon_role,
    })
    if ok and type(allowed) == "table" then
      local kept = {}
      for _, id in ipairs(allowed) do
        local candidate = by_id[id]
        if candidate then
          kept[#kept + 1] = candidate
          by_id[id] = nil -- each ID only once
        end
      end
      best = kept
    end
  end
  return best
end

return TrainFilter
