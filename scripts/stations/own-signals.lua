--- Eigene Signale sind kein Bestand (GitHub #25). Hängt die Auftrags-Ausgabe am selben Kabel wie die Kisten, läse die
--- Station ihren eigenen Auftrag als Ware mit: Beim Laden höbe das die Reservierung auf und der nächste Zug bekäme Ware
--- zugesagt, die gar nicht da ist; beim Entladen stiege der Bedarf. Dasselbe gilt für den Inhalt des Zugs, wenn die
--- Haltestelle ihn ans Kabel gibt (Schalter „Zuginhalt lesen“). Beides wird hier wieder abgezogen – je Kabel, über das
--- es wirklich ankommt. Den Zuginhalt gibt Factorio auf Rot **und** Grün aus: Schon mit den Kisten an nur einem Kabel
--- zählte er mit, mit beiden Farben an der Haltestelle doppelt.
local Util = require("scripts.lib.util")
local Input = require("scripts.stations.input")

local OwnSignals = {}

local WIRES = { defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green }

--- Über wie viele Kabel kommen die Signale von `source` am Eingang der Station an (0–2)?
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

--- Was die Auftrags-Ausgabe gerade wirklich sendet: Geschriebenes liegt erst einen Tick später am Kabel.
local function sent_goods(station)
  if station.output_tick == game.tick then return station.output_before end
  return station.output_goods
end

--- `net` = { [Ware] = Menge } der gelesenen Signale, wird verändert. `leaving` (optional) = Zug, der in diesem Tick
--- abfährt: Er steht nicht mehr an der Haltestelle, sein Inhalt liegt aber noch bis zum nächsten Tick am Kabel.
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
