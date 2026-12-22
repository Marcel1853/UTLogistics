--- Additional signals of add-ons for the network combinators of a network (interface
--- set_network_signals). The add-on sets them when something changes on its side; every network combinator
--- of this network (with "linked networks" also of the star) outputs them in addition in every mode.
--- storage.addon_signals["<place>|<network>"][mod] = { [key] = amount } (place = surface + team).
local AddonSignals = {}

local function data()
  storage.addon_signals = storage.addon_signals or {}
  return storage.addon_signals
end

--- Set the signals of a mod for a network; `values` = { [key] = amount } or nil to delete.
function AddonSignals.set(place, network, mod, values)
  local key = place .. "|" .. network
  local by_net = data()[key] or {}
  by_net[mod] = values and next(values) and values or nil
  data()[key] = next(by_net) and by_net or nil
end

function AddonSignals.get(place, network)
  return data()[place .. "|" .. network]
end

--- Add to `values` (in Output.compute); `add` = its helper function.
function AddonSignals.add_into(values, place, names, add)
  local all = storage.addon_signals
  if not all or next(all) == nil then return end -- no add-on: nothing to do
  for _, name in ipairs(names) do
    local by_net = all[place .. "|" .. name]
    if by_net then
      for _, signals in pairs(by_net) do
        for key, amount in pairs(signals) do add(values, key, amount) end
      end
    end
  end
end

--- Delete entries of removed mods (api/addons-cleanup.lua).
function AddonSignals.forget_missing()
  for key, by_net in pairs(data()) do
    for mod in pairs(by_net) do
      if not script.active_mods[mod] then by_net[mod] = nil end
    end
    if next(by_net) == nil then storage.addon_signals[key] = nil end
  end
end

return AddonSignals
