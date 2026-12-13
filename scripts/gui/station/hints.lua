--- Kurze Hilfen im Stationsfenster, unter der Zustandszeile (Plan 2026-12-06):
---   * „Nächster Schritt“ – höchstens eine Zeile, solange etwas Grundlegendes fehlt (kein Kabel, keine Anforderung,
---     keine Rolle, kein Depot im Netz, Depot ohne Zug). Abschaltbar je Spieler: „UTL: Hilfen anzeigen“.
---   * „Warum kommt kein Zug?“ – höchstens drei Zeilen mit dem letzten Grund des Dispatchers je wartender Ware
---     (scripts/dispatcher/why.lua). Immer an: erklärt den Zustand, wie die Alarme.
--- Alles verschwindet, sobald es passt.
local Util = require("scripts.lib.util")
local Why = require("scripts.dispatcher.why")
local Networks = require("scripts.stations.networks")
local Input = require("scripts.stations.input")
local Deliveries = require("scripts.deliveries.deliveries")

local Hints = {}

local MAX_WHY = 3
local WIDTH = 370
local HINT_COLOR = { 1, 0.85, 0.45 }
local WHY_COLOR = { 0.85, 0.85, 0.85 }

local function label(parent, color)
  local l = parent.add({ type = "label", visible = false })
  l.style.single_line = false
  l.style.maximal_width = WIDTH
  l.style.font_color = color
  return l
end

function Hints.build(parent)
  local flow = parent.add({ type = "flow", direction = "vertical" })
  flow.style.vertical_spacing = 2
  flow.style.left_margin = 4
  local refs = { hint = label(flow, HINT_COLOR), why = {} }
  for i = 1, MAX_WHY do refs.why[i] = label(flow, WHY_COLOR) end
  return refs
end

--- Symbol einer Ware als Rich-Text.
local function icon(key)
  local kind, name, quality = Util.split_key(key)
  if kind == "fluid" then return "[fluid=" .. name .. "]" end
  if quality and quality ~= "normal" then return "[item=" .. name .. ",quality=" .. quality .. "]" end
  return "[item=" .. name .. "]"
end

--- Gibt es auf diesem Ort ein Depot in einem Netz, das dieser Station hilft?
local function depot_in_network(station, stop)
  local place = Networks.place_of(stop)
  local network = station.config.network
  for _, other in pairs(storage.stations.by_unit) do
    local cfg, s = other.config, other.stop
    if cfg.roles.depot and s and s.valid and Networks.place_of(s) == place
      and Networks.related(place, cfg.network, network) then
      return true
    end
  end
  return false
end

--- Gehört überhaupt ein Zug zu diesem Depot (auch wenn er gerade unterwegs ist)?
local function has_home_train(stop)
  for _, home in pairs(storage.trains.home) do
    if home.stop == stop and home.train and home.train.valid then return true end
  end
  return false
end

--- Erster passender „nächster Schritt“ oder nil.
local function next_step(station)
  local stop, cfg = station.stop, station.config
  if not (stop and stop.valid) then return nil end -- sagt schon die Zustandszeile
  local roles = cfg.roles
  if station.output_blocked then return { "utl-gui.output-blocked" } end
  if cfg.mode == "station" and not (cfg.provide or cfg.request) then return { "utl-gui.hint-role" } end
  -- Anbieter, Abnehmer und Lager lesen die Kiste über das Kabel: ohne Kabel hält UTL einen Abnehmer für leer und
  -- schickt immer wieder Züge (Marcel, 06.12.: Hinweis fehlte bei einem Abnehmer)
  if (roles.provider or roles.requester or roles.storage) and not Input.wired(station) then
    return { "utl-gui.hint-wire" }
  end
  if roles.requester and not roles.storage and next(cfg.requests) == nil then return { "utl-gui.hint-request" } end
  if (roles.provider or roles.requester) and not depot_in_network(station, stop) then
    return { "utl-gui.hint-no-depot", cfg.network }
  end
  if roles.depot and stop.trains_count == 0 and not stop.get_stopped_train() and not has_home_train(stop) then
    return { "utl-gui.hint-depot-train" }
  end
  return nil
end

local function reason_text(entry)
  local r = entry.reason
  if r == "below" then return { "utl-gui.why-below", entry.a or "?", tostring(entry.b or 0), tostring(entry.c or 0) } end
  if r == "unreachable" then return { "utl-gui.why-unreachable", entry.a or "?" } end
  if r == "no_train" or r == "no_provider" then return { "utl-gui.why-" .. r, entry.a or "default" } end
  return { "utl-gui.why-" .. r }
end

-- auch für das Fenster „Fehler melden“ (scripts/gui/report/checks.lua)
Hints.icon = icon
Hints.reason_text = reason_text
Hints.next_step = next_step

function Hints.refresh(refs, station, player)
  local show = not player or player.mod_settings["utl-show-hints"].value
  local step = show and next_step(station) or nil
  refs.hint.visible = step ~= nil
  if step then refs.hint.caption = step end

  local shown = 0
  if station.config.roles.requester then
    for _, entry in ipairs(Why.list(station)) do
      -- schon ein Zug mit dieser Ware unterwegs: dann wartet sie nicht mehr
      if shown < MAX_WHY and Deliveries.incoming(station.unit, entry.key) <= 0 then
        shown = shown + 1
        refs.why[shown].caption = { "utl-gui.why", icon(entry.key), reason_text(entry) }
        refs.why[shown].visible = true
      end
    end
  end
  for i = shown + 1, MAX_WHY do refs.why[i].visible = false end
end

return Hints
