--- Pausieren (GitHub #10): Ein Netz oder eine einzelne Station bekommt keine neuen Lieferungen mehr. Laufende
--- Lieferungen fahren zu Ende, danach kommen die Züge ins Depot und bleiben dort, bis wieder eingeschaltet wird –
--- so lässt sich ein Netz leerfahren oder eine Station in Ruhe umbauen.
---   Station: Schalter `paused` im Stationsfenster (stations/fields.lua).
---   Netz:    storage.network_paused["<ort>|<netz>"] = true (Knopf im Manager, Reiter Netzwerke).
---   Alles:   storage.paused_all[force_index] = true (Shortcut) – je Team, nicht für die ganze Karte.
--- Netz und „alles“ pausieren dürfen Admins, Team-Leiter und wem sie das Recht geben (Pause.may, core/rights.lua),
--- damit nicht jeder Mitspieler die Züge anhält; Stationen pausiert, wer das Stationsfenster bedienen darf.
local Networks = require("scripts.stations.networks")
local Rights = require("scripts.core.rights")

local Pause = {}

--- Pause geändert: alle Auftrags-Ausgaben neu schreiben (Signal utl-paused), abgearbeitet im Heartbeat mit Budget.
local function mark_outputs()
  local dirty = storage.deliveries and storage.deliveries.output_dirty
  if not dirty then return end
  for unit in pairs(storage.stations.by_unit) do dirty[unit] = true end
end

local function map()
  storage.network_paused = storage.network_paused or {}
  return storage.network_paused
end

--- Darf dieser Spieler das Netz `network` pausieren (ohne `network`: alles)? Verwalter immer, sonst mit Recht.
function Pause.may(player, network)
  if not (player and player.valid) then return false end
  return Rights.may(player, network and "pause" or "pause_all", network)
end

--- Hat dieses Team alles pausiert (Shortcut)? (0.0.33 speicherte einen Wert für alle: true gilt dann für jedes Team.)
function Pause.all(force_index)
  local all = storage.paused_all
  if all == true then return true end
  return type(all) == "table" and force_index ~= nil and all[force_index] == true
end

function Pause.set_all(force_index, paused)
  if type(storage.paused_all) ~= "table" then storage.paused_all = {} end
  storage.paused_all[force_index] = paused and true or nil
  mark_outputs()
end

--- Ist das Netz `name` an diesem Ort (Oberfläche + Team) pausiert – selbst oder weil das Team alles pausiert hat?
function Pause.network(place, name)
  local _, force_index = Networks.split_place(place)
  return Pause.all(force_index) or map()[place .. "|" .. name] == true
end

--- Nur das Netz selbst (ohne „alles pausiert“), für den Knopf im Reiter Netzwerke.
function Pause.network_only(place, name)
  return map()[place .. "|" .. name] == true
end

function Pause.set_network(place, name, paused)
  map()[place .. "|" .. name] = paused and true or nil
  mark_outputs()
end

--- Pausiert – selbst oder über ihr Netz?
function Pause.station(station)
  if station.config.paused then return true end
  local stop = station.stop
  return stop ~= nil and stop.valid and Pause.network(Networks.place_of(stop), station.config.network)
end

return Pause
