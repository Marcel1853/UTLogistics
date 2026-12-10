--- Linker Kasten (wie LTN Combinator): Status, Vorschau, Netzwerk, Rollen-Häkchen.
local Builder = require("scripts.gui.common.builder")
local Roles = require("scripts.stations.roles")
local Nets = require("scripts.gui.station.section-networks")
local Unlocks = require("scripts.core.unlocks")
local Addons = require("scripts.api.addons")
local Hints = require("scripts.gui.station.hints")
local Pause = require("scripts.dispatcher.pause")

local Main = {}

-- Häkchen in zwei Spalten: links Station (Anbieter/aktiver Anbieter/Abnehmer), rechts Sonderrollen.
local ROLE_COLUMNS = {
  { "provider", "active_provider", "requester" },
  { "depot", "fuel", "cleanup", "storage" },
}

local ADDON = "addon:" -- Häkchen einer Add-on-Rolle: "addon:mod/name"

local function role_checked(cfg, role)
  if role:sub(1, #ADDON) == ADDON then return cfg.addon_role == role:sub(#ADDON + 1) end
  if cfg.addon_role then return false end -- Add-on-Rolle gesetzt: eingebaute Häkchen aus
  -- „Anbieter“ und „Aktiver Anbieter“ schließen sich aus: nur ein Haken (aktiv ist intern auch Anbieter)
  if role == "provider" then return cfg.mode == "station" and cfg.provide and cfg.active_provider ~= true end
  if role == "requester" then return cfg.mode == "station" and cfg.request end
  if role == "active_provider" then return cfg.mode == "station" and cfg.provide and cfg.active_provider == true end
  return cfg.mode == role
end

--- `with_preview` = false beim Panel an der UTL-Haltestelle (Vanilla zeigt sie schon).
function Main.build(parent, station, with_preview)
  local cfg = station.config
  local refs = {}

  refs.status = Builder.status(parent)
  refs.hints = Hints.build(parent) -- „nächster Schritt“ und „Warum kommt kein Zug?“

  if with_preview then
    local frame = parent.add({ type = "frame", style = "flib_shallow_frame_in_shallow_frame" })
    local preview = frame.add({ type = "entity-preview" })
    preview.style.minimal_height = 128
    preview.style.horizontally_stretchable = true
    preview.style.vertically_stretchable = true
    preview.entity = station.entity
  end

  refs.net = Nets.build(parent, station)

  -- Rollen (im Rahmen wie die Werte rechts)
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
      -- Lager nur mit Forschung „UTL: Lager“ und eingeschaltetem Kartenschalter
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
  -- Rollen von Add-ons (andere Mods): eine Zeile darunter, Beschriftung kommt vom Add-on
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

--- Rolle umschalten. Depot/Tankstelle/Cleanup schließen sich gegenseitig und Anbieter/
--- Abnehmer aus. Rückgabe: true (Fenster neu aufbauen, Abschnitte ändern sich).
function Main.apply_role(cfg, role, state)
  if role:sub(1, #ADDON) == ADDON then
    Roles.apply_addon(cfg, state and Addons.role(role:sub(#ADDON + 1)) or nil)
    return
  end
  cfg.addon_role = nil -- eingebaute Rolle gewählt: Add-on-Rolle fällt weg
  if role == "provider" or role == "requester" or role == "active_provider" then
    cfg.mode = "station"
    if role == "requester" then
      cfg.request = state
    elseif role == "active_provider" then
      cfg.active_provider = state
      cfg.provide = state -- aktiver Anbieter ist intern auch Anbieter (Werte, Abschnitt „Anbieter“)
    else
      cfg.provide = state
      cfg.active_provider = false -- „Anbieter“ angehakt = normaler Anbieter
    end
  elseif state then
    cfg.mode = role
  else
    cfg.mode = "station"
  end
  Roles.derive(cfg)
end

--- Status: grün = bereit, gelb = Halt fehlt, grau = Station ohne Aufgabe.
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
