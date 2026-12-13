--- Own signals are not stock (GitHub #25). If the job output is on the same wire as the chests, the station would
--- read its own job as cargo: while loading that would cancel the reservation and the next train would be promised
--- cargo that is not there; while unloading the demand would rise. The same goes for the contents of the train if the
--- train stop puts them on the wire (switch "Read train contents"). Both are subtracted again here – per wire through
--- which they really arrive. Factorio outputs the train contents on red **and** green: they were counted even with the
--- chests on only one wire, and twice with both colours at the train stop.
local Util = require("scripts.lib.util")
local Input = require("scripts.stations.input")

local OwnSignals = {}

local WIRES = { defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green }

--- Through how many wires do the signals of `source` arrive at the input of the station (0–2)?
local function wires_shared(station, source)
  local count = 0
  for i = 1, 2 do
    local input = Input.network_id(station, i)
    if input then
      for j = 1, 2 do
        local network = source.get_circuit_network(WIRES[j])
        if network and network.network_id == input then count = count + 1 end
      end
    end
  end
  return count
end

--- What the job output is really sending right now: what was written is only on the wire one tick later.
local function sent_goods(station)
  if station.output_tick == game.tick then return station.output_before end
  return station.output_goods
end

--- `net` = { [item] = amount } of the signals read, is modified. `leaving` (optional) = train that is leaving in this
--- tick: it is no longer at the train stop, but its contents are still on the wire until the next tick.
function OwnSignals.subtract(station, net, leaving)
  local goods, output = sent_goods(station), station.output
  if goods and next(goods) ~= nil and output and output.valid then
    local times = wires_shared(station, output)
    if times > 0 then
      for key, amount in pairs(goods) do net[key] = (net[key] or 0) - times * amount end
    end
  end
  local stop = station.stop
  local behavior = stop and stop.valid and stop.get_control_behavior()
  if not (behavior and behavior.read_from_train) then return end
  local train = leaving and leaving.valid and leaving or stop.get_stopped_train()
  local times = train and wires_shared(station, stop) or 0
  if not train or times == 0 then return end
  for _, stack in pairs(train.get_contents()) do
    local key = Util.signal_key({ type = "item", name = stack.name, quality = stack.quality })
    if key then net[key] = (net[key] or 0) - times * stack.count end
  end
  for name, amount in pairs(train.get_fluid_contents()) do
    local key = Util.signal_key({ type = "fluid", name = name })
    if key then net[key] = (net[key] or 0) - times * math.floor(amount) end
  end
end

return OwnSignals
