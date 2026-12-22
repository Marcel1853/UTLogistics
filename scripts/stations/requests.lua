--- Requests that are entered directly into slots in the station window.
--- They work like a constant combinator with negative values at the input – only without wiring.
local Util = require("scripts.lib.util")

local Requests = {}

Requests.slot_count = 20

--- Rebuilds the lookup table [key] = amount (after every change in the window).
function Requests.rebuild_map(cfg)
  local map = {}
  for _, request in pairs(cfg.requests) do
    local proto = request.signal.type ~= "fluid" and prototypes.item[request.signal.name]
    -- placeholders (blueprint parameters parameter-0 … 9) are not cargo
    local key = not (proto and proto.parameter) and Util.signal_key(request.signal)
    if key and request.count > 0 then map[key] = (map[key] or 0) + request.count end
  end
  cfg.request_map = map
end

function Requests.set(cfg, slot, signal, count)
  if signal then
    cfg.requests[slot] = { signal = signal, count = type(count) == "number" and Util.clamp_signal(count) or 0 } -- ends up in the settings combinator
  else
    cfg.requests[slot] = nil
  end
  Requests.rebuild_map(cfg)
end

return Requests
