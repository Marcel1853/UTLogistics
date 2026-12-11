--- Ladeliste beim Einfahren senken (Kartenwert „utl-trim-load“, Standard aus; GitHub #20): Hat der Anbieter weniger, als
--- bestellt ist (z. B. weil der Zug davor durch volle Greifarme mehr mitnahm), wartet der Zug sonst lange auf den Rest.
--- Einmal je Ankunft wird jede Ware auf „im Zug + am Anbieter vorhanden“ gesenkt; den Rest bestellt der Abnehmer neu.
---
--- Grenzen: Wenigstens eine Ware muss die Bedarfs-Schwelle des Abnehmers noch erreichen, und die Mindestladung muss
--- stimmen – sonst bleibt alles, wie es ist, und der Zug wartet wie ohne diese Einstellung. Nicht bei zwei Anbietern
--- (die Anteile je Halt stehen fest).
local Deliveries = require("scripts.deliveries.deliveries")
local Reservations = require("scripts.deliveries.reservations")
local Manifest = require("scripts.dispatcher.manifest")
local Registry = require("scripts.stations.registry")
local Reader = require("scripts.stations.reader")
local Depot = require("scripts.trains.depot")
local Schedule = require("scripts.trains.schedule")
local Replan = require("scripts.trains.wagon-replan")
local TeamConfig = require("scripts.core.team-config")
local Log = require("scripts.lib.log")

local Trim = {}

--- Neue Ladeliste oder nil, wenn nichts zu senken ist bzw. die Fahrt sich dann nicht mehr lohnte.
local function trimmed(delivery, provider, requester)
  local stock = Reader.stock(provider)
  local manifest, changed, worth = {}, false, false
  local cfg = requester.config
  for key, amount in pairs(delivery.manifest) do
    local have = math.min(amount, Deliveries.loaded(delivery.train, key) + math.max(0, stock[key] or 0))
    if have < amount then changed = true end
    if have > 0 then manifest[key] = have end
    local minimum = cfg.roles.storage and 1 or Reader.threshold(cfg.request_threshold, cfg.request_stack_threshold, key)
    if have > 0 and have >= math.min(minimum, amount) then worth = true end
  end
  if not (changed and worth) then return nil end
  local slots, wagons, fluid = Depot.measure(delivery.train)
  if not Manifest.full_enough({ slots = slots, wagons = wagons, fluid = fluid }, manifest, provider.config, cfg) then return nil end
  return manifest
end

--- Zug steht am Anbieter und beginnt zu laden.
function Trim.on_arrival(delivery)
  if not storage.cfg.trim_load or delivery.second or delivery.provider_released then return end
  local provider, requester = Registry.get(delivery.provider), Registry.get(delivery.requester)
  if not (provider and requester and provider.stop and provider.stop.valid) then return end
  local manifest = trimmed(delivery, provider, requester)
  if not manifest then return end
  local force = delivery.train.front_stock and delivery.train.front_stock.force
  local timeouts = { load = TeamConfig.get(force, "load_timeout"), unload = TeamConfig.get(force, "unload_timeout"),
    mode = TeamConfig.get(force, "timeout_mode") }
  if not Schedule.update_loading(delivery.train, provider.stop, manifest, timeouts) then return end
  Reservations.lower(delivery, manifest)
  Replan.apply(delivery, provider.config.locked_slots)
  if Log.on() then Log.debug("Lieferung " .. delivery.id .. ": Ladeliste an den Bestand angepasst: " .. serpent.line(manifest)) end
end

return Trim
