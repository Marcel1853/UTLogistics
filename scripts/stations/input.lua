--- Liest die Eingangssignale einer Station – egal ob UTL-Combinator oder UTL-Haltestelle.
local Util = require("scripts.lib.util")

local Input = {}

local W = defines.wire_connector_id

--- Anschlüsse je Stationsart: Combinator = Eingangsseite, Haltestelle = ihr Schaltnetz.
local CONNECTORS = {
  combinator = { W.combinator_input_red, W.combinator_input_green },
  stop = { W.circuit_red, W.circuit_green },
}

--- Alle Signale (rot + grün zusammen) oder nil.
function Input.read(station)
  local entity = station.entity
  if not entity.valid then return nil end
  local c = CONNECTORS[station.kind]
  return entity.get_signals(c[1], c[2])
end

--- Nummer des Netzes am roten (1) bzw. grünen (2) Eingang, nil ohne Kabel.
function Input.network_id(station, index)
  local network = station.entity.get_circuit_network(CONNECTORS[station.kind][index])
  return network and network.network_id
end

--- Menge einer Ware (Schlüssel) je Kabel: rot, grün. Für /utl-log: hängt dieselbe Kiste an beiden Farben, zählt sie
--- doppelt – hier sieht man es.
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

--- Hängt überhaupt ein Kabel (rot oder grün) am Eingang? Für den Hinweis im Stationsfenster.
function Input.wired(station)
  local entity = station.entity
  if not entity.valid then return false end
  for _, connector in ipairs(CONNECTORS[station.kind]) do
    if entity.get_circuit_network(connector) then return true end
  end
  return false
end

return Input
