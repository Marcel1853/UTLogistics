--- Settings combinator (`utl-station-settings`): invisible constant combinator on every
--- train stop. It mirrors the settings of the station in two sections that are **switched off**
--- (they put nothing on the wire):
---   1. request slots 1–20 (item and amount),
---   2. role (`utl-role`) and the numeric values that differ from the default (one signal per field from
---      fields.lua) – only changed ones, so that the parameter menu stays clear.
--- Factorio recognises blueprint parameters in it and asks for them when placing (it does not see
--- the UTL tags of the train stop). If the combinator is built from a blueprint, UTL reads the
--- sections back – the chosen values win over the tags.
local C = require("scripts.core.constants")
local Fields = require("scripts.stations.fields")
local Requests = require("scripts.stations.requests")
local Roles = require("scripts.stations.roles")

local Settings = {}

local ROLE_SIGNAL = "utl-role"

-- Role ↔ number (signal utl-role). 0 = station without a task.
local ROLE_OF = {
  { mode = "station", provide = true },
  { mode = "station", provide = true, active = true },
  { mode = "station", request = true },
  { mode = "station", provide = true, request = true },
  { mode = "depot" },
  { mode = "fuel" },
  { mode = "cleanup" },
  { mode = "storage" },
  { mode = "station", provide = true, request = true, active = true },
}

local function role_code(cfg)
  if cfg.mode ~= "station" then
    for code, r in ipairs(ROLE_OF) do
      if r.mode == cfg.mode then return code end
    end
    return 0
  end
  local active = cfg.provide and cfg.active_provider == true
  for code, r in ipairs(ROLE_OF) do
    if r.mode == "station" and (r.provide or false) == (cfg.provide or false)
      and (r.request or false) == (cfg.request or false) and (r.active or false) == (active or false) then
      return code
    end
  end
  return 0
end

local function apply_role(cfg, code)
  local r = ROLE_OF[code]
  if code == 0 then r = { mode = "station" } end
  if not r then return end
  cfg.mode = r.mode
  if r.mode == "station" then
    cfg.provide, cfg.request = r.provide == true, r.request == true
    cfg.active_provider = r.active == true
  end
end

Settings.role_code, Settings.apply_role, Settings.ROLE_COUNT = role_code, apply_role, #ROLE_OF

--- Numeric fields in a fixed order (section 2 after the role).
local FIELD_ORDER, BY_SIGNAL = {}, {}
for _, group in ipairs(Fields.groups) do
  for _, field in ipairs(group.fields) do
    FIELD_ORDER[#FIELD_ORDER + 1] = field
    BY_SIGNAL[field.signal] = field
  end
end

local function virtual(name) return { type = "virtual", name = name, quality = "normal", comparator = "=" } end

--- Content of the two sections as a list { [slot] = LogisticFilter }.
local function wanted(cfg)
  local requests = {}
  for slot = 1, Requests.slot_count do
    local r = cfg.requests[slot]
    if r and r.signal and r.signal.name then
      requests[slot] = { value = { type = r.signal.type or "item", name = r.signal.name,
        quality = r.signal.quality or "normal", comparator = "=" }, min = r.count }
    end
  end
  local values = { { value = virtual(ROLE_SIGNAL), min = role_code(cfg) } }
  for _, field in ipairs(FIELD_ORDER) do
    local value = cfg[field.key]
    if value ~= nil and value ~= Fields.default(field) then
      values[#values + 1] = { value = virtual(field.signal), min = value }
    end
  end
  return requests, values
end

local function signature(requests, values)
  local parts = {}
  for slot = 1, Requests.slot_count do
    local f = requests[slot]
    parts[#parts + 1] = f and (f.value.type .. f.value.name .. f.value.quality .. f.min) or "-"
  end
  for _, f in ipairs(values) do parts[#parts + 1] = f.value.name .. "=" .. f.min end
  return table.concat(parts, "|")
end

--- Get or create section `index`, switched off.
local function section(behavior, index)
  while behavior.sections_count < index do behavior.add_section() end
  local s = behavior.get_section(index)
  s.active = false
  return s
end

--- Write the settings of the station into the combinator (only on a change).
function Settings.write(station)
  local entity = station.settings
  if not (entity and entity.valid) then return end
  local requests, values = wanted(station.config)
  local sig = signature(requests, values)
  if station.settings_sig == sig then return end
  local behavior = entity.get_or_create_control_behavior() --[[@as LuaConstantCombinatorControlBehavior]]
  local s1, s2 = section(behavior, 1), section(behavior, 2)
  s1.filters = {}
  for slot, filter in pairs(requests) do s1.set_slot(slot, filter) end
  s2.filters = {}
  for i, filter in ipairs(values) do s2.set_slot(i, filter) end
  station.settings_sig = sig
end

--- Read the sections back into the settings (after building from a blueprint). Placeholders
--- (`parameter-0…9`, not resolved) are skipped. Returns true if something has changed.
function Settings.read(station)
  local entity = station.settings
  if not (entity and entity.valid) then return false end
  local behavior = entity.get_control_behavior() --[[@as LuaConstantCombinatorControlBehavior?]]
  if not behavior then return false end
  local cfg = station.config
  local s1, s2 = behavior.get_section(1), behavior.get_section(2)
  if s1 then
    for slot = 1, Requests.slot_count do
      local f = s1.get_slot(slot)
      local v = f and f.value
      if v and v.name then
        local proto = (v.type == "fluid" and prototypes.fluid or prototypes.item)[v.name]
        if proto and not proto.parameter then
          cfg.requests[slot] = { signal = { type = v.type or "item", name = v.name, quality = v.quality },
            count = f.min or 0 }
        end
      else
        cfg.requests[slot] = nil
      end
    end
    Requests.rebuild_map(cfg)
  end
  if s2 then
    for i = 1, #FIELD_ORDER + 1 do
      local f = s2.get_slot(i)
      local name = f and f.value and f.value.name
      if name == ROLE_SIGNAL then
        -- the add-on role stays as long as the number matches the base role (otherwise it was changed)
        local code = f.min or 0
        if not (cfg.addon_role and code == role_code(cfg)) then
          cfg.addon_role = nil
          apply_role(cfg, code)
        end
      elseif name then
        local field = BY_SIGNAL[name]
        if field and f.min then cfg[field.key] = Fields.clamp(field, f.min) end
      end
    end
  end
  Roles.derive(cfg)
  station.settings_sig = nil -- set it again without placeholders on the next write
  return true
end

-- Position of the combinator: not at the centre of the train stop but 0.75 tiles away from it on the side
-- facing away from the rail – still on the area of the train stop, but outside its 1×1 collision
-- box. If it was exactly on top and was built (robot, blueprint) before the train stop, Factorio
-- sometimes removed the ghost of the train stop (the train stop was then missing; reproduced headless).
-- Older blueprints still have it at the centre; it is found in both positions.
local OFFSET = 0.75
local AWAY = { -- direction of the train stop → direction away from the rail
  [defines.direction.north] = { 1, 0 }, [defines.direction.east] = { 0, 1 },
  [defines.direction.south] = { -1, 0 }, [defines.direction.west] = { 0, -1 },
}

--- Target position of the combinator for a train stop.
function Settings.position_for(stop)
  local away = AWAY[stop.direction] or { 0, 0 }
  local p = stop.position
  return { x = p.x + away[1] * OFFSET, y = p.y + away[2] * OFFSET }
end

--- A blueprint with the older position (combinator exactly at the centre) is being placed: move the
--- combinator ghost next to the centre right away, before it is built. `ghost` = ghost of the combinator or of
--- the train stop (the order of the ghosts when placing is not defined).
function Settings.move_ghost(ghost)
  local surface, p = ghost.surface, ghost.position
  local stop, settings
  if ghost.ghost_name == C.station_settings then
    settings = ghost
    stop = surface.find_entities_filtered({ position = p, radius = 0.3, ghost_type = "train-stop" })[1]
      or surface.find_entities_filtered({ position = p, radius = 0.3, type = "train-stop" })[1]
  else
    stop = ghost
    settings = surface.find_entities_filtered({ position = p, radius = 0.3, ghost_name = C.station_settings })[1]
  end
  if stop and settings then settings.teleport(Settings.position_for(stop)) end
end

--- Search area around a train stop (centre and new position).
local function area_of(stop)
  local p = stop.position
  return { { p.x - 1, p.y - 1 }, { p.x + 1, p.y + 1 } }
end

--- Find the combinator of a station, revive it from a ghost or build a new one. Returns it and
--- `revived` = true if it came from a blueprint (then its values apply).
function Settings.ensure(station)
  local existing = station.settings
  local stop = station.stop
  if existing and existing.valid then
    -- The station has got another train stop (station combinator rewired): move it along
    local p = existing.position
    if stop and stop.valid and existing.surface == stop.surface
      and math.abs(p.x - stop.position.x) < 1 and math.abs(p.y - stop.position.y) < 1 then
      -- still at the centre (older state): move it to the new position
      local want = Settings.position_for(stop)
      if math.abs(p.x - want.x) > 0.05 or math.abs(p.y - want.y) > 0.05 then existing.teleport(want) end
      return existing, false
    end
    existing.destroy()
  end
  station.settings = nil
  station.settings_sig = nil
  if not (stop and stop.valid) then return nil, false end
  local surface, p = stop.surface, Settings.position_for(stop)
  local area = area_of(stop)
  local entity = surface.find_entities_filtered({ area = area, name = C.station_settings })[1]
  -- built from a blueprint before the train stop (Settings.adopt): its values apply
  local pending = storage.settings_pending
  local revived = entity ~= nil and pending ~= nil and pending[entity.unit_number] == true
  if revived then pending[entity.unit_number] = nil end
  if not entity then
    local ghost = surface.find_entities_filtered({ area = area, ghost_name = C.station_settings })[1]
    if ghost then
      local _, created = ghost.revive({ raise_revive = false })
      entity, revived = created, created ~= nil
    end
  end
  entity = entity or surface.create_entity({ name = C.station_settings, position = p, force = stop.force,
    raise_built = false })
  if not entity then return nil, false end
  -- built at the centre from an older blueprint: move it to the new position
  local q = entity.position
  if math.abs(q.x - p.x) > 0.05 or math.abs(q.y - p.y) > 0.05 then entity.teleport(p) end
  entity.operable = false
  entity.minable_flag = false
  entity.destructible = false
  station.settings = entity
  return entity, revived
end

--- Station built or changed: make sure the combinator exists; if it came from a blueprint, take over its
--- values, otherwise write the settings into it. Returns true if values were taken over.
function Settings.refresh(station)
  local entity, revived = Settings.ensure(station)
  if not entity then return false end
  if revived then return Settings.read(station) end
  Settings.write(station)
  return false
end

--- Station gone: remove the combinator with it.
function Settings.destroy(station)
  local entity = station.settings
  station.settings = nil
  station.settings_sig = nil
  if entity and entity.valid then entity.destroy() end
end

--- A settings combinator was built on its own (blueprint, build order: train stop first):
--- assign it to the station below and take over its values. Returns the station or nil.
function Settings.adopt(entity)
  -- new position 0.75 next to the centre, older blueprints exactly at the centre
  local stop = entity.surface.find_entities_filtered({ position = entity.position, radius = 1, type = "train-stop" })[1]
  local unit = stop and storage.stations.by_stop[stop.unit_number]
  local station = unit and storage.stations.by_unit[unit]
  if not station then
    -- the train stop does not exist yet (ghost): remember it, building the stop takes over the values (Settings.ensure)
    entity.operable = false
    entity.minable_flag = false
    entity.destructible = false
    storage.settings_pending = storage.settings_pending or {}
    storage.settings_pending[entity.unit_number] = true
    return nil
  end
  if station.settings and station.settings.valid and station.settings ~= entity then station.settings.destroy() end
  entity.operable = false
  entity.minable_flag = false
  entity.destructible = false
  station.settings = entity
  Settings.read(station)
  return station
end

return Settings
