--- Reads the input signals of a station – no matter whether UTL combinator or UTL train stop.
local Util = require("scripts.lib.util")

local Input = {}

local W = defines.wire_connector_id

--- Connectors per kind of station: combinator = input side, train stop = its circuit network.
local CONNECTORS = {
  combinator = { W.combinator_input_red, W.combinator_input_green },
  stop = { W.circuit_red, W.circuit_green },
}

--- All signals (red + green together) or nil.
function Input.read(station)
  local entity = station.entity
  if not entity.valid then return nil end
  local c = CONNECTORS[station.kind]
  return entity.get_signals(c[1], c[2])
end

--- Number of the network at the red (1) or green (2) input, nil without a wire.
function Input.network_id(station, index)
  local network = station.entity.get_circuit_network(CONNECTORS[station.kind][index])
  return network and network.network_id
end

--- Amount of an item (key) per wire: red, green. For /utl-log: if the same chest is connected to both colours, it
--- counts twice – this shows it.
function Input.per_wire(station, key)
  local entity = station.entity
  if not entity.valid then return 0, 0 end
  local counts = {}
  for i, connector in ipairs(CONNECTORS[station.kind]) do
    counts[i] = 0
    for _, s in pairs(entity.get_signals(connector) or {}) do
      if Util.signal_key(s.signal) == key then counts[i] = counts[i] + s.count end
    end
  end
  return counts[1], counts[2]
end

--- Is there any wire (red or green) at the input? For the hint in the station window.
function Input.wired(station)
  local entity = station.entity
  if not entity.valid then return false end
  for _, connector in ipairs(CONNECTORS[station.kind]) do
    if entity.get_circuit_network(connector) then return true end
  end
  return false
end

return Input
