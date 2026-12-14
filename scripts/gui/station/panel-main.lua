--- Left box: status, preview, network, role checkboxes.
local Builder = require("scripts.gui.common.builder")
local Roles = require("scripts.stations.roles")
local Nets = require("scripts.gui.station.section-networks")
local Unlocks = require("scripts.core.unlocks")
local Addons = require("scripts.api.addons")
local Hints = require("scripts.gui.station.hints")
local Pause = require("scripts.dispatcher.pause")

local Main = {}

-- Checkboxes in two columns: station on the left (provider/active provider/requester), special roles on the right.
local ROLE_COLUMNS = {
  { "provider", "active_provider", "requester" },
  { "depot", "fuel", "cleanup", "storage" },
}

local ADDON = "addon:" -- checkbox of an add-on role: "addon:mod/name"

local function role_checked(cfg, role)
  if role:sub(1, #ADDON) == ADDON then return cfg.addon_role == role:sub(#ADDON + 1) end
  if cfg.addon_role then return false end -- add-on role set: built-in checkboxes off
  -- "Provider" and "Active provider" exclude each other: only one checkmark (internally active is a provider too)
  if role == "provider" then return cfg.mode == "station" and cfg.provide and cfg.active_provider ~= true end
  if role == "requester" then return cfg.mode == "station" and cfg.request end
  if role == "active_provider" then return cfg.mode == "station" and cfg.provide and cfg.active_provider == true end
  return cfg.mode == role
end

--- `stop_section` (optional, UTL train stop): builds train limit and priority below the preview.
function Main.build(parent, station, with_preview, stop_section)
  local cfg = station.config
  local refs = {}

  refs.status = Builder.status(parent)
  if not stop_section then refs.hints = Hints.build(parent) end -- "Next step" and "Why is no train coming?"

  if with_preview then
    local frame = parent.add({ type = "frame", style = "flib_shallow_frame_in_shallow_frame" })
    local preview = frame.add({ type = "entity-preview" })
    preview.style.horizontally_stretchable = true
    if stop_section then
      preview.style.height = 152 -- as in Factorio's train stop window
    else
      preview.style.minimal_height = 128
      preview.style.vertically_stretchable = true -- takes the height that is left over
    end
    preview.entity = station.entity
  end

  if stop_section then
    stop_section.build_limits(parent, station)
    refs.hints = Hints.build(parent)
  end

  refs.net = Nets.build(parent, station)

  -- roles (in a frame like the values on the right)
  local box = parent.add({ type = "frame", style = "flib_shallow_frame_in_shallow_frame", direction = "vertical" })
  box.style.top_margin = 4
  box.style.padding = 6
  box.style.horizontally_stretchable = true
  local roles = box.add({ type = "flow", direction = "horizontal" })
  for _, column in ipairs(ROLE_COLUMNS) do
    local flow = roles.add({ type = "flow", direction = "vertical" })
    flow.style.width = 184
    flow.style.vertical_spacing = 4
    for _, role in ipairs(column) do
      -- storage only with the technology "UTL: Storage" and the map switch on
      local allowed = true
      if role == "storage" then
        allowed = storage.cfg.storage_enabled ~= false and Unlocks.storage(Unlocks.force_of(station))
      end
      flow.add({
        type = "checkbox",
        state = role_checked(cfg, role),
        caption = { "utl-gui.role-" .. role },
        tooltip = { allowed and ("utl-gui.role-" .. role .. "-tooltip") or "utl-gui.role-storage-locked" },
        enabled = allowed or role_checked(cfg, role),
        tags = { utl_action = "role", role = role },
      })
    end
  end
  -- roles of add-ons (other mods): one line below, the label comes from the add-on
  local addon_roles = Addons.role_list()
  if addon_roles[1] then
    box.add({ type = "line" })
    local flow = box.add({ type = "flow", direction = "vertical" })
    flow.style.vertical_spacing = 4
    for _, entry in ipairs(addon_roles) do
      flow.add({
        type = "checkbox",
        state = cfg.addon_role == entry.key,
        caption = entry.role.caption,
        tooltip = entry.role.tooltip or { "utl-gui.role-addon-tooltip", entry.role.mod },
        tags = { utl_action = "role", role = ADDON .. entry.key },
      })
    end
  end

  return refs
end

--- Toggle a role. Depot/fuel station/cleanup exclude each other and provider/
--- requester. Returns: true (rebuild the window, sections change).
function Main.apply_role(cfg, role, state)
  if role:sub(1, #ADDON) == ADDON then
    Roles.apply_addon(cfg, state and Addons.role(role:sub(#ADDON + 1)) or nil)
    return
  end
  cfg.addon_role = nil -- built-in role chosen: the add-on role is dropped
  if role == "provider" or role == "requester" or role == "active_provider" then
    cfg.mode = "station"
    if role == "requester" then
      cfg.request = state
    elseif role == "active_provider" then
      cfg.active_provider = state
      cfg.provide = state -- internally an active provider is a provider too (values, section "Provider")
    else
      cfg.provide = state
      cfg.active_provider = false -- "Provider" ticked = normal provider
    end
  elseif state then
    cfg.mode = role
  else
    cfg.mode = "station"
  end
  Roles.derive(cfg)
end

--- Status: green = ready, yellow = train stop missing, grey = station without a task.
function Main.refresh(refs, station, player)
  local stop = station.stop
  local cfg = station.config
  if not (stop and stop.valid) then
    Builder.set_status(refs.status, "yellow", { "utl-gui.status-no-stop" })
  elseif Pause.station(station) then
    Builder.set_status(refs.status, "yellow", { cfg.paused and "utl-gui.status-paused"
      or (Pause.all(stop.force_index) and "utl-gui.status-all-paused") or "utl-gui.status-network-paused", stop.backer_name, cfg.network })
  elseif cfg.mode == "station" and not (cfg.provide or cfg.request) then
    Builder.set_status(refs.status, "white", { "utl-gui.status-idle", stop.backer_name })
  else
    Builder.set_status(refs.status, "green", { "utl-gui.status-ok", stop.backer_name })
  end
  if refs.hints then Hints.refresh(refs.hints, station, player) end
end

return Main
