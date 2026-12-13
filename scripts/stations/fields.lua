--- Alle Zahlenwerte einer Station an einer Stelle: Gruppe, Symbol, Standard, Grenzen.
--- Fenster, Standardwerte, Migration und Remote-API lesen nur diese Liste.
local Config = require("scripts.core.config")
local Util = require("scripts.lib.util")

local Fields = {}

--- Gruppen in Anzeige-Reihenfolge. `visible(cfg)` entscheidet, ob der Abschnitt erscheint. `options`: steht im
--- Reiter „Optionen“ (gui/station/panel-options.lua) statt bei den Werten.
Fields.groups = {
  {
    name = "common",
    visible = function() return true end,
    fields = {
      { key = "min_train_length", signal = "utl-min-train-length", default = 0, min = 0 },
      { key = "max_train_length", signal = "utl-max-train-length", default = 0, min = 0 },
      { key = "max_trains", signal = "utl-max-trains", default = 0, min = 0 },
    },
  },
  {
    name = "options",
    options = true,
    visible = function() return true end,
    fields = {
      -- Platz der Auftrags-/Depot-Ausgabe (output-place.lua): Auswahlpunkte unter dem Schalter `output`
      { key = "output_place", signal = "utl-output-place", default = 1, min = 1, max = 3, below = "output" },
    },
    toggles = {
      -- am Depot heißt derselbe Schalter „Depot-Ausgabe“ (eigenes Bauteil, eigene Signale)
      { key = "output", signal = "utl-station-output", setting = "station_output", research = "utl-loading-control",
        rebuild = true,
        depot = { label = "depot-output", signal = "utl-depot-output" } },
      -- pausiert: keine neuen Lieferungen von/zu dieser Station, Züge eines pausierten Depots bleiben stehen (GitHub #10)
      { key = "paused", signal = "utl-station-paused" },
    },
  },
  {
    name = "provider",
    visible = function(cfg) return cfg.roles.provider end,
    fields = {
      { key = "provide_threshold", signal = "utl-provide-threshold", setting = "default_provide_threshold", min = 1 },
      { key = "provide_stack_threshold", signal = "utl-provide-stack-threshold", default = 0, min = 0 },
      { key = "provide_priority", signal = "utl-provide-priority", default = 0 },
      { key = "locked_slots", signal = "utl-locked-slots", default = 0, min = 0 },
      -- eigene Mindestladung in % des Laderaums für Züge, die hier laden (0 = aus); getrennt vom Kartenwert
      { key = "provide_min_load", signal = "utl-provide-min-load", default = 0, min = 0, max = 100 },
    },
    -- Schalter (ja/nein) unter den Zahlen desselben Abschnitts
    toggles = {
      { key = "filter_load", signal = "utl-filter-load", setting = "wagon_filters", research = "utl-loading-control" },
    },
  },
  {
    name = "requester",
    visible = function(cfg) return cfg.roles.requester end,
    fields = {
      { key = "request_threshold", signal = "utl-request-threshold", setting = "default_request_threshold", min = 1 },
      { key = "request_stack_threshold", signal = "utl-request-stack-threshold", default = 0, min = 0 },
      { key = "request_priority", signal = "utl-request-priority", default = 0 },
      -- eigene Mindestladung in % des Laderaums für Lieferungen hierher (0 = aus); getrennt vom Kartenwert
      { key = "request_min_load", signal = "utl-request-min-load", default = 0, min = 0, max = 100 },
    },
  },
  {
    name = "fuel",
    visible = function(cfg) return cfg.roles.fuel end,
    fields = {},
    -- Tankstelle fordert ihren Treibstoff selbst an (Anforderungs-Slots) und/oder gibt welchen ab (GitHub #22);
    -- beides Standard aus
    toggles = {
      { key = "fuel_request", signal = "utl-fuel-request", rebuild = true },
      { key = "fuel_provide", signal = "utl-fuel-provide", rebuild = true },
    },
  },
  {
    name = "depot",
    visible = function(cfg) return cfg.roles.depot end,
    fields = {
      { key = "depot_priority", signal = "utl-depot-priority", default = 0 },
    },
  },
}

Fields.by_key = {}
Fields.toggles = {}
for _, group in ipairs(Fields.groups) do
  for _, field in ipairs(group.fields) do Fields.by_key[field.key] = field end
  for _, toggle in ipairs(group.toggles or {}) do Fields.toggles[toggle.key] = toggle end
end

--- Standardwert eines Schalters: die Map-Einstellung, solange die Station nichts eigenes sagt.
function Fields.toggle_default(toggle)
  if not toggle.setting then return false end
  local cfg = Config.get()
  return cfg and cfg[toggle.setting] == true
end

--- Standardwert eines Feldes (Schwellen kommen aus den Map-Einstellungen).
function Fields.default(field)
  if field.setting then return Config.get()[field.setting] end
  return field.default
end

--- Wert auf die Grenzen des Feldes bringen – und auf den Signalbereich, denn alle Felder landen als Signale im
--- Einstellungs-Kombinator (auch Werte aus Blaupausen-Parametern und der Remote-Schnittstelle).
function Fields.clamp(field, value)
  value = Util.clamp_signal(math.floor(value))
  if field.min and value < field.min then value = field.min end
  if field.max and value > field.max then value = field.max end
  return value
end

--- Fehlende Felder mit Standardwerten auffüllen.
function Fields.fill(cfg)
  for key, field in pairs(Fields.by_key) do
    if cfg[key] == nil then cfg[key] = Fields.default(field) end
  end
  for key, toggle in pairs(Fields.toggles) do
    if cfg[key] == nil then cfg[key] = Fields.toggle_default(toggle) end
  end
  -- Rolle „Aktiver Anbieter“ (wie die aktive Anbieterkiste): alles abgeben, auch ohne Anforderung
  if cfg.active_provider == nil then cfg.active_provider = false end
  cfg.requests = cfg.requests or {}       -- [slot] = { signal = SignalID, count = n }
  -- Slot-Nummern als Zahl: über das Blaupausen-Textformat (JSON) können Lücken-Listen mit
  -- Text-Schlüsseln („3“) zurückkommen
  local function numeric_keys(list)
    if type(list) ~= "table" then return end
    -- erst sammeln, dann umschreiben: neue Schlüssel während `pairs` anlegen bricht mit „invalid key to 'next'“
    -- ab (GitHub-Issue #1, jrivard: Absturz, wenn ein Roboter eine kopierte UTL-Haltestelle baut)
    local moved = {}
    for key, value in pairs(list) do
      local n = type(key) == "string" and tonumber(key)
      if n then
        moved[n] = value
        list[key] = nil -- vorhandenen Schlüssel leeren ist während `pairs` erlaubt
      end
    end
    for n, value in pairs(moved) do list[n] = value end
  end
  numeric_keys(cfg.requests)
  if cfg.storage then numeric_keys(cfg.storage.limits) end
  if cfg.cleanup then
    numeric_keys(cfg.cleanup.items)
    numeric_keys(cfg.cleanup.fluids)
  end
  cfg.request_map = cfg.request_map or {} -- [key] = Menge (abgeleitet)
  -- Zusatznetze („auch in diesen Netzen“); leer = nur das Heimatnetz cfg.network
  -- Cleanup: was hier geleert werden darf. Standard wie früher: alles.
  cfg.cleanup = cfg.cleanup or { all_items = true, all_fluids = true, items = {}, fluids = {} }
  cfg.cleanup.items = cfg.cleanup.items or {}   -- [slot] = Item-Name
  cfg.cleanup.fluids = cfg.cleanup.fluids or {} -- [slot] = Flüssigkeits-Name
  -- Inhalt wieder anbieten: false | "reserve" | "normal" | "first" (Rang als Anbieter)
  if cfg.cleanup.offer == nil then cfg.cleanup.offer = false end
  cfg.cleanup.offer_tier = cfg.cleanup.offer_tier or "reserve" -- gemerkt, auch wenn aus
  -- Lager: je Ware Mindest- und Höchstbestand; Restladung annehmen wie ein Cleanup
  cfg.storage = cfg.storage or {}
  cfg.storage.limits = cfg.storage.limits or {} -- [slot] = { signal = SignalID, min = n, max = n }
  if cfg.storage.accept_leftover == nil then cfg.storage.accept_leftover = true end
end

Fields.storage_slots = 20 -- Höchstzahl; je Force freigeschaltet: Unlocks.storage_slots

--- Rang als Anbieter: 2 = zuerst leeren, 1 = normal (jeder gewöhnliche Anbieter), 0 = Reserve.
--- Wird vor der Anbieter-Priorität verglichen. Aktiver Anbieter = „zuerst leeren“ (wie Vanilla:
--- aktive Kisten werden vor allen anderen geleert).
local OFFER_RANK = { first = 2, normal = 1, reserve = 0 }
function Fields.provider_rank(cfg)
  if cfg.mode == "cleanup" then return OFFER_RANK[cfg.cleanup and cfg.cleanup.offer] or 0 end
  if cfg.mode == "storage" then return 0 end -- je Ware genauer: station.provide_rank (reader.lua)
  if Fields.is_active(cfg) then return 2 end
  return 1
end

--- Aktiver Anbieter? Nur normale Stationen – ein Lager oder Cleanup würde sonst Ware zwischen
--- Lagern hin- und herschieben.
function Fields.is_active(cfg)
  return cfg.active_provider == true and cfg.mode == "station" and cfg.roles and cfg.roles.provider == true
end
Fields.RANK_RESERVE, Fields.RANK_NORMAL = 0, 1

Fields.cleanup_item_slots = 10
Fields.cleanup_fluid_slots = 5

--- Nimmt eine Cleanup-Station diese Ware an? Zweiter Wert: ausdrücklich eingetragen (nicht nur
--- über „Alle Items“/„Alle Flüssigkeiten“) – solche Stationen werden bevorzugt.
function Fields.cleanup_accepts(cfg, kind, name)
  local cleanup = cfg.cleanup
  if not cleanup then return true, false end
  for _, entry in pairs(kind == "fluid" and cleanup.fluids or cleanup.items) do
    if entry == name then return true, true end
  end
  if kind == "fluid" then return cleanup.all_fluids == true, false end
  return cleanup.all_items == true, false
end

return Fields
