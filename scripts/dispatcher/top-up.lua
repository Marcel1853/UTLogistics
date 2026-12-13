--- Top up (map value "utl-top-up", off by default): if the demand of a requester grows while
--- a train for it is still on its way to the provider or loading there, the amount is added to the
--- **running** manifest instead of a second trip. That saves trains but makes the stay at the
--- provider longer – so it can be switched off and is off by default.
---
--- Conditions: the same delivery (so the same provider), the provider still has the item available,
--- there is room in the train, and the amount is worthwhile (threshold of the requester). Items may be
--- added, fluids only of the same kind – a fluid wagon holds only one.
local Pause = require("scripts.dispatcher.pause")
local Deliveries = require("scripts.deliveries.deliveries")
local Trail = require("scripts.deliveries.trail")
local Registry = require("scripts.stations.registry")
local Depot = require("scripts.trains.depot")
local Schedule = require("scripts.trains.schedule")
local Filters = require("scripts.trains.wagon-filters")
local Replan = require("scripts.trains.wagon-replan")
local TeamConfig = require("scripts.core.team-config")
local Unlocks = require("scripts.core.unlocks")
local Util = require("scripts.lib.util")
local Space = require("scripts.dispatcher.load-space")
local Log = require("scripts.lib.log")

local TopUp = {}

--- Deliveries that can still be loaded.
local function open_state(delivery)
  -- not with two providers (the shares per stop are fixed)
  return (delivery.state == "to_provider" or delivery.state == "loading") and not delivery.provider_released
    and not delivery.second
end

--- How much more of `key` fits into the train?
local function free_for(delivery, key, locked)
  local train, manifest = delivery.train, delivery.manifest
  local slots, wagons, fluid = Depot.measure(train)
  local size = Util.stack_size(key)
  if size and delivery.state == "loading" and delivery.filters then
    return Replan.room(delivery, key, locked) * size -- based on what is already in the wagon (GitHub #19)
  elseif size then
    local free = Space.free_slots(slots, wagons, manifest, key, locked)
    return free > 0 and free * size or 0
  end
  -- fluid: only the same kind, and only what fits into the tanks
  local used_fluid = 0
  for other, amount in pairs(manifest) do
    if not Util.stack_size(other) then
      if other ~= key then return 0 end
      used_fluid = used_fluid + amount
    end
  end
  return math.max(0, fluid - used_fluid)
end

--- Does the running delivery match this request?
local function candidate(delivery, request)
  if not open_state(delivery) then return nil end
  local train = delivery.train
  if not (train and train.valid) then return nil end
  local provider = Registry.get(delivery.provider)
  local stop = provider and provider.stop
  if not (provider and stop and stop.valid and provider.config.roles.provider) or Pause.station(provider) then return nil end
  local available = (provider.provide[request.key] or 0) - Deliveries.outgoing(delivery.provider, request.key)
  if available <= 0 then return nil end
  return provider, available
end

--- Try to put the demand of a request onto a running delivery.
--- Returns true if it was topped up (then the request does not need a new train).
function TopUp.try(request)
  if not storage.cfg.top_up then return false end
  local ids = Deliveries.to_requester(request.station.unit)
  if not ids then return false end

  for id in pairs(ids) do
    local delivery = storage.deliveries.active[id]
    if delivery then
      local provider, available = candidate(delivery, request)
      if provider then
        local locked = provider.config.locked_slots
        local room = free_for(delivery, request.key, locked)
        local take = math.min(request.need, available, room)
        -- No tiny amounts: either it is worthwhile or it makes the train full.
        if take > 0 and (take >= request.minimum or take == room) then
          Deliveries.book_top_up(delivery, request.key, take)
          local force = delivery.train.front_stock and delivery.train.front_stock.force
          local timeouts = { load = TeamConfig.get(force, "load_timeout"),
            unload = TeamConfig.get(force, "unload_timeout"), mode = TeamConfig.get(force, "timeout_mode") }
          if not Schedule.update_loading(delivery.train, provider.stop, delivery.manifest, timeouts) then
            -- Stop no longer in the schedule (interrupt, changed by hand): undo the booking.
            Deliveries.undo_top_up(delivery, request.key, take)
            return false
          end
          Trail.add(delivery, "topped up by", { [request.key] = take })
          -- adjust the wagon filters to the new manifest
          if delivery.state == "loading" then
            Replan.apply(delivery, locked)
            Replan.check(delivery)
          elseif provider.config.filter_load and Unlocks.loading(Unlocks.force_of(provider)) then
            Filters.clear(delivery)
            Filters.apply(delivery, locked)
          end
          Log.debug("Topped up: delivery " .. delivery.id .. " + " .. take .. " " .. request.key)
          return true
        end
      end
    end
  end
  return false
end

return TopUp
