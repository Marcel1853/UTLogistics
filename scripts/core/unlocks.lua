--- What a force has unlocked. With the map setting "UTL features need research" = off
--- everything is available; otherwise the technologies count (prototypes/technologies).
--- Only reads `force.technologies` – cheap, no cache needed.
local Config = require("scripts.core.config")

local Unlocks = {}

Unlocks.MAX_NETWORKS = 3
Unlocks.LOADING_TECH = "utl-loading-control"
Unlocks.NETWORK_TECHS = { "utl-networks-1", "utl-networks-2", "utl-networks-3" }
-- Items per storage station: base level (utl-storage) and the technologies II–IV
Unlocks.STORAGE_SLOTS = { 8, 12, 16, 20 }
Unlocks.STORAGE_SLOT_TECHS = { "utl-storage-2", "utl-storage-3", "utl-storage-4" }

local function research_required()
  local cfg = Config.get()
  return not cfg or cfg.research_required ~= false
end

local function researched(force, name)
  local tech = force and force.valid and force.technologies[name]
  return tech ~= nil and tech.researched
end

--- How many partners may a network of this force have (0 … 3)?
function Unlocks.networks_limit(force)
  if not research_required() then return Unlocks.MAX_NETWORKS end
  local limit = 0
  for i, name in ipairs(Unlocks.NETWORK_TECHS) do
    if researched(force, name) then limit = i end
  end
  return limit
end

Unlocks.STORAGE_TECH = "utl-storage"

--- Storage unlocked?
function Unlocks.storage(force)
  return not research_required() or researched(force, Unlocks.STORAGE_TECH)
end

--- How many items may a storage station of this force have (8 … 20)?
function Unlocks.storage_slots(force)
  local slots = Unlocks.STORAGE_SLOTS
  if not research_required() then return slots[#slots] end
  local count = slots[1]
  for i, name in ipairs(Unlocks.STORAGE_SLOT_TECHS) do
    if researched(force, name) then count = slots[i + 1] end
  end
  return count
end

--- Wagon filters and job output unlocked?
function Unlocks.loading(force)
  return not research_required() or researched(force, Unlocks.LOADING_TECH)
end

--- Force of a station (signal source or train stop).
function Unlocks.force_of(station)
  local entity = station and (station.entity or station.stop)
  return entity and entity.valid and entity.force or nil
end

return Unlocks
