--- Reads the input signals of a station – no matter whether UTL combinator or UTL train stop.
local Util = require("scripts.lib.util")

local Input = {}

local W = defines.wire_connector_id

--- Connectors per kind of station: combinator = input side, train stop = its circuit network.
local CONNECTORS = {
  combinator = { W.combinator_input_red, W.combinator_input_green },
  stop = { W.circuit_red, W.circuit_green },
}

--- Connectors the station really reads: red, green (nil = turned off). Since Factorio 2.1 a train stop can
--- be set to read only one wire colour (R/G in its circuit window); the other colour does not count then.
local function inputs(station)
  local c = CONNECTORS[station.kind]
  if station.kind ~= "stop" then return c[1], c[2] end
  local behavior = station.entity.get_control_behavior()
  local networks = behavior and behavior.input_networks
  if not networks then return c[1], c[2] end
  return networks.red ~= false and c[1] or nil, networks.green ~= false and c[2] or nil
end

--- All signals (red + green together) or nil.
function Input.read(station)
  local entity = station.entity
  if not entity.valid then return nil end
  local red, green = inputs(station)
  if red and green then return entity.get_signals(red, green) end
  local only = red or green
  return only and entity.get_signals(only) or nil
end

--- Numbers of the networks at the red and green input, nil without a wire or if the colour is not read.
function Input.network_ids(station)
  local entity = station.entity
  local red, green = inputs(station)
  local a = red and entity.get_circuit_network(red)
  local b = green and entity.get_circuit_network(green)
  return a and a.network_id or nil, b and b.network_id or nil
end

--- Amount of an item (key) per wire: red, green. For /utl-log: if the same chest is connected to both colours, it
--- counts twice – this shows it.
function Input.per_wire(station, key)
  local entity = station.entity
  if not entity.valid then return 0, 0 end
  local function count(connector)
    local sum = 0
    for _, s in pairs(connector and entity.get_signals(connector) or {}) do
      if Util.signal_key(s.signal) == key then sum = sum + s.count end
    end
    return sum
  end
  local red, green = inputs(station)
  return count(red), count(green)
end

--- Is there any wire at an input that is read? For the hint in the station window.
function Input.wired(station)
  if not station.entity.valid then return false end
  local red, green = Input.network_ids(station)
  return red ~= nil or green ~= nil
end

return Input
