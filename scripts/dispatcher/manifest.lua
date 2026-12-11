--- Ladeliste einer Fahrt: Laderaum, was mitfährt und ob die Fahrt die Mindestladung erreicht
--- (Auswahl von Anfrage, Anbieter und Zug: select.lua).
local Deliveries = require("scripts.deliveries.deliveries")
local Reader = require("scripts.stations.reader")
local Fields = require("scripts.stations.fields")
local Util = require("scripts.lib.util")
local Space = require("scripts.dispatcher.load-space")

local Manifest = {}

local stack_size = Util.stack_size

--- Rückweg-Sperre: Blieb Ware an diesem Abnehmer als Rest übrig, liefert kein Cleanup sie ihm
--- eine Weile zurück – sonst pendelt dieselbe Ware Abnehmer → Cleanup → Abnehmer.
local RETURN_BLOCK = 5 * 60 * 60
function Manifest.blocked(provider, requester_unit, key)
  local mode = provider.config.mode
  if mode ~= "cleanup" and mode ~= "storage" then return false end -- Lager nimmt ebenfalls Restladung an
  if mode == "cleanup" and not storage.cfg.cleanup_offer then return true end -- Kartenschalter
  local by_key = storage.dispatch.return_block[requester_unit]
  local since = by_key and by_key[key]
  if not since then return false end
  if game.tick - since < RETURN_BLOCK then return true end
  by_key[key] = nil -- abgelaufen
  if next(by_key) == nil then storage.dispatch.return_block[requester_unit] = nil end
  return false
end

--- Laderaum eines Zugs für eine Ware: Items in Slots × Stackgröße (ohne gesperrte Slots),
--- Flüssigkeiten in der Summe der Tanks. 0 = passt nicht (Güterzug ↔ Flüssigkeitszug).
function Manifest.capacity_of(record, key, locked)
  local size = stack_size(key)
  if size then return math.max(0, record.slots - record.wagons * locked) * size end
  return record.fluid
end

--- Weitere Waren, die ein aktiver Anbieter gleich mitgeben darf: beim Lager das, was es auffüllen
--- will, beim Cleanup alles, was es annimmt (soviel der Anbieter hat).
local function extra_for_active(request, provider)
  local r = request.station
  if r.config.roles.storage then return r.fill or {} end
  local extra = {}
  for key, amount in pairs(provider.provide) do
    local kind, name = Util.split_key(key)
    if Fields.cleanup_accepts(r.config, kind, name) then extra[key] = amount end
  end
  return extra
end

--- Ladeliste: die angefragte Ware plus – bei Items – weitere Waren, die derselbe Anbieter hat und
--- derselbe Abnehmer braucht, solange Slots frei sind (wenige Züge, volle Ladungen). Gesperrte Slots
--- gelten je Ware. Zweiter Wert true: Eine weitere Ware passte nur ihretwegen nicht mehr dazu.
function Manifest.build(request, provider, record, amount)
  local manifest = { [request.key] = amount }
  local size = stack_size(request.key)
  if not size then return manifest end -- Flüssigkeit: ein Wagen je Sorte, keine Mischung
  local p, r = provider.station, request.station
  local locked = p.config.locked_slots
  local packed = false
  local r_cfg = r.config
  local wanted_list = r.request
  if request.only_active then wanted_list = extra_for_active(request, p) end
  for key, wanted in pairs(wanted_list) do
    if Space.free_slots(record.slots, record.wagons, manifest, key, 0) <= 0 then break end
    local size2 = stack_size(key)
    local offered = p.provide[key]
    if key ~= request.key and size2 and offered and not Manifest.blocked(p, r.unit, key) then
      -- Cleanup nimmt alles an: was schon unterwegs ist, zählt dort nicht gegen
      local push = request.only_active and not r_cfg.roles.storage
      local need = push and wanted or wanted - Deliveries.incoming(r.unit, key)
      local available = offered - Deliveries.outgoing(p.unit, key)
      -- Lager: Mindest und Höchst sind die Schwellen, die allgemeine Bedarfs-Schwelle gilt nicht
      -- (sonst käme eine zweite Ware nie mit, solange sie unter 1000 liegt); ebenso beim Leeren
      local minimum = (r_cfg.roles.storage or push) and 1
        or Reader.threshold(r_cfg.request_threshold, r_cfg.request_stack_threshold, key)
      local free = math.max(0, Space.free_slots(record.slots, record.wagons, manifest, key, locked))
      if free == 0 and need >= minimum and available > 0 then packed = true end
      local take = math.min(need, available, free * size2)
      if take > 0 and (take >= minimum or take == free * size2) and need >= minimum then
        manifest[key] = take
      end
    end
  end
  return manifest, packed
end

--- Mindestladung: Ist die ganze Ladeliste (alle Waren, die der Anbieter mitgibt) mindestens so viel Prozent
--- des Laderaums? Items nach Slots, Flüssigkeit nach Tankinhalt. Drei getrennte Prüfungen, jede für sich:
---   * Kartenwert „Mindestladung je Fahrt“ (wie bisher, unverändert),
---   * eigener Wert des Anbieters (`provide_min_load`),
---   * eigener Wert des Abnehmers (`request_min_load`).
--- 0 heißt jeweils: diese Prüfung ist aus. `packed` (aus `Manifest.build`): Weitere Waren passen wegen der
--- gesperrten Slots nicht mehr dazu – voller wird dieser Zug nicht, also fahren statt ewig warten.
function Manifest.full_enough(record, manifest, p_cfg, r_cfg, packed)
  if packed then return true end
  local map = storage.cfg.min_load_percent or 0
  local provider = p_cfg.provide_min_load or 0
  local requester = r_cfg and r_cfg.request_min_load or 0
  if map <= 0 and provider <= 0 and requester <= 0 then return true end
  local fluid_used = 0
  for key, amount in pairs(manifest) do
    if not stack_size(key) then fluid_used = fluid_used + amount end
  end
  local filled = Space.filled_percent(record.slots, record.wagons, manifest, p_cfg.locked_slots)
  if record.fluid and record.fluid > 0 then filled = math.max(filled, fluid_used * 100 / record.fluid) end
  if map > 0 and filled < map then return false end             -- Kartenwert
  if provider > 0 and filled < provider then return false end   -- eigener Wert des Anbieters
  if requester > 0 and filled < requester then return false end -- eigener Wert des Abnehmers
  return true
end

return Manifest
