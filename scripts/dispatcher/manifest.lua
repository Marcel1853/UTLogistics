--- Manifest of a trip: cargo space, what goes along and whether the trip reaches the minimum load
--- (selection of request, provider and train: select.lua).
local Deliveries = require("scripts.deliveries.deliveries")
local Reader = require("scripts.stations.reader")
local Fields = require("scripts.stations.fields")
local Util = require("scripts.lib.util")
local Space = require("scripts.dispatcher.load-space")

local Manifest = {}

local stack_size = Util.stack_size

--- Return lock: if an item was left over at this requester, no cleanup delivers it back there
--- for a while – otherwise the same cargo goes back and forth requester → cleanup → requester.
local RETURN_BLOCK = 5 * 60 * 60
function Manifest.blocked(provider, requester_unit, key)
  local mode = provider.config.mode
  if mode ~= "cleanup" and mode ~= "storage" then return false end -- storage accepts leftover cargo too
  if mode == "cleanup" and not storage.cfg.cleanup_offer then return true end -- map switch
  local by_key = storage.dispatch.return_block[requester_unit]
  local since = by_key and by_key[key]
  if not since then return false end
  if game.tick - since < RETURN_BLOCK then return true end
  by_key[key] = nil -- expired
  if next(by_key) == nil then storage.dispatch.return_block[requester_unit] = nil end
  return false
end

--- Cargo space of a train for an item: items in slots × stack size (without locked slots),
--- fluids as the sum of the tanks. 0 = does not fit (cargo train ↔ fluid train).
function Manifest.capacity_of(record, key, locked)
  local size = stack_size(key)
  if size then return math.max(0, record.slots - record.wagons * locked) * size end
  return record.fluid
end

--- Further items an active provider may send along: for storage what it wants to fill up,
--- for cleanup everything it accepts (as much as the provider has).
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

--- Manifest: the requested item plus – for items – further items that the same provider has and
--- the same requester needs, as long as slots are free (few trains, full loads). Locked slots
--- apply per item. Second value true: another item did not fit any more only because of them.
function Manifest.build(request, provider, record, amount)
  local manifest = { [request.key] = amount }
  local size = stack_size(request.key)
  if not size then return manifest end -- fluid: one wagon per kind, no mixing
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
      -- cleanup accepts everything: what is already on the way does not count against it there
      local push = request.only_active and not r_cfg.roles.storage
      local need = push and wanted or wanted - Deliveries.incoming(r.unit, key)
      local available = offered - Deliveries.outgoing(p.unit, key)
      -- storage: minimum and maximum are the thresholds, the general request threshold does not apply
      -- (otherwise a second item would never come along while it is below 1000); same when emptying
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

--- Minimum load: is the whole manifest (all items the provider sends along) at least this many percent
--- of the cargo space? Items by slots, fluid by tank content. Three separate checks, each on its own:
---   * map value "Minimum load per trip",
---   * own value of the provider (`provide_min_load`),
---   * own value of the requester (`request_min_load`).
--- 0 means in each case: this check is off. `packed` (from `Manifest.build`): further items do not fit any
--- more because of the locked slots – this train will not get any fuller, so go instead of waiting forever.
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
  if map > 0 and filled < map then return false end             -- map value
  if provider > 0 and filled < provider then return false end   -- own value of the provider
  if requester > 0 and filled < requester then return false end -- own value of the requester
  return true
end

return Manifest
