--- "Settings" tab:
---   * at the top the loading values (inactivity when loading/unloading, cargo and/or inactivity) and the
---     team leaders. With teams: values of the own team, the team leaders (and admins) may change them.
---     Without teams: the same values as map values, only an admin may change them.
---   * below "Map / server" with all other UTL map values – only visible for admins.
--- No periodic refresh, otherwise it would overwrite the field while typing.
local Row = require("scripts.gui.common.setting-row")
local TeamPanel = require("scripts.gui.common.team-panel")
local TeamConfig = require("scripts.core.team-config")
local Config = require("scripts.core.config")
local Teams = require("scripts.core.teams")
local Rights = require("scripts.core.rights")
local Section = require("scripts.gui.common.section")

local Tab = {}

local MOD = "UTLogistics"
local TAG = "utl_mgr"

-- settings that are shown at the top as loading values
local LOADING = {}
for _, entry in ipairs(TeamConfig.KEYS) do LOADING[entry.setting] = true end

--- All map settings of this mod, sorted as in the settings menu.
local function map_settings()
  local list = {}
  for _, proto in pairs(prototypes.mod_setting) do
    if proto.mod == MOD and proto.setting_type == "runtime-global" then list[#list + 1] = proto end
  end
  table.sort(list, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.name < b.name
  end)
  return list
end

local function note(parent)
  local label = parent.add({ type = "label" })
  label.style.single_line = false
  label.style.font_color = { 0.7, 0.7, 0.7 }
  return label
end

function Tab.build(parent)
  local pane = parent.add({ type = "scroll-pane", style = "flib_naked_scroll_pane_no_padding",
    horizontal_scroll_policy = "never" })
  pane.style.vertically_stretchable = true
  pane.style.horizontally_stretchable = true
  -- boxes one below the other, room for the scroll bar on the right
  local box = pane.add({ type = "flow", direction = "vertical" })
  box.style.padding = { 0, 12, 8, 0 }
  box.style.vertical_spacing = 12
  local refs = { map = {} }
  local _, header, loading = Section.add(box, "")
  refs.header = header
  refs.note = note(loading)
  refs.team = TeamPanel.build(loading, TAG, { leaders = false }) -- leaders: "Rights" tab

  -- map / server: only for admins
  local map_box, _, map_body = Section.add(box, { "utl-manager.settings-map" })
  refs.map_box = map_box
  note(map_body).caption = { "utl-manager.settings-map-note" }
  local map = map_body.add({ type = "table", column_count = 4 })
  map.draw_horizontal_lines = true -- fine line between the rows
  map.style.horizontal_spacing = 8
  map.style.vertical_spacing = 6
  map.style.vertical_align = "center"
  for _, proto in ipairs(map_settings()) do refs.map[proto.name] = Row.add(map, TAG, "map", proto.name, proto) end
  return refs
end

--- May the player change the loading values? With teams: leader/admin, without: admin only – plus whoever they give
--- the right "Change team values" to ("Rights" tab).
local function can_edit(player)
  if Teams.active() and Teams.can_edit(player) then return true end
  return player.admin or Rights.may(player, "team_values")
end

function Tab.refresh(refs, manager)
  local player = game.get_player(manager.player_index)
  if not player then return end
  local teams, edit, admin = Teams.active(), can_edit(player), player.admin
  refs.header.caption = { teams and "utl-manager.settings-team" or "utl-manager.settings-loading" }
  if teams then
    refs.note.caption = { edit and "utl-manager.settings-team-note" or "utl-manager.settings-team-locked" }
  else
    refs.note.caption = { edit and "utl-manager.settings-solo-note" or "utl-manager.settings-solo-locked" }
  end
  TeamPanel.refresh(refs.team, player.force_index, edit, true, not teams)

  refs.map_box.visible = admin
  if not admin then return end
  for name, r in pairs(refs.map) do
    -- without teams the loading values are already at the top
    Row.set_visible(r, teams or not LOADING[name])
    local value, own = Config.value(name), Config.is_own(name)
    Row.show(r, value)
    r.reset.enabled = own or value ~= r.proto.default_value
    r.hint.caption = own and { "utl-manager.settings-map-own", Row.text_of(r.proto, settings.global[name].value) }
      or { "utl-manager.settings-default", Row.text_of(r.proto, r.proto.default_value) }
  end
end

--- Take over a change (`action` = team_/map_ + value | bool | choice | reset). Returns true on a
--- change.
function Tab.apply(refs, player, action, id, element)
  if action:match("^team_") then
    if not can_edit(player) then return false end
    return TeamPanel.apply(refs.team, player.force_index, action, id, element, not Teams.active())
  end
  local r = refs.map[id]
  if not (r and player.admin) then return false end -- map values only for admins
  local value, ok = Row.read(action, element, r.proto)
  if not ok then return false end
  -- ⟲: manager value removed; if none is set, back to the default
  if value == nil and not Config.is_own(id) then value = r.proto.default_value end
  if value ~= nil and Config.value(id) == value then return false end
  Config.set(id, value)
  return true
end

return Tab
