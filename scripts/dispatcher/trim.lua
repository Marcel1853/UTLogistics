--- Lower the manifest on arrival (map value "utl-trim-load", off by default; GitHub #20): if the provider has less than
--- was ordered (e.g. because the previous train took more due to full inserter hands), the train would wait a long time
--- for the rest. Once per arrival every item is lowered to "in the train + in stock at the provider"; the requester orders the rest again.
---
--- Limits: at least one item must still reach the request threshold of the requester, and the minimum load must be
--- met – otherwise everything stays as it is and the train waits as without this setting. Not with two providers
--- (the shares per stop are fixed).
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

--- New manifest or nil if there is nothing to lower or the trip would no longer be worthwhile.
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

--- Train is at the provider and starts loading.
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
  if Log.on() then Log.debug("Delivery " .. delivery.id .. ": manifest lowered to the stock: " .. serpent.line(manifest)) end
end

return Trim
