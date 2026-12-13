--- Team area (leaders + loading values) for the manager tab "Settings" and the
--- admin window. `tag` = tag name of the GUI ("utl_mgr" / "utl_admin").
--- Without teams ("solo") it shows the same values as map values (Config), without the leader row.
--- `opts.leaders = false`: without the leader row (manager tab "Settings" – the leaders are in the "Rights" tab);
--- `opts.values = false`: only the leader row ("Rights" tab).
local Row = require("scripts.gui.common.setting-row")
local TeamConfig = require("scripts.core.team-config")
local Teams = require("scripts.core.teams")
local Config = require("scripts.core.config")

local Panel = {}

function Panel.build(parent, tag, opts)
  opts = opts or {}
  local refs = { tag = tag, rows = {} }
  if opts.leaders ~= false then Panel.build_leaders(parent, refs) end
  if opts.values == false then return refs end
  local t = parent.add({ type = "table", column_count = 4 })
  t.style.horizontal_spacing = 8
  t.style.vertical_spacing = 4
  t.style.vertical_align = "center"
  for _, entry in ipairs(TeamConfig.KEYS) do
    local proto = prototypes.mod_setting[entry.setting]
    if proto then
      refs.rows[entry.key] = Row.add(t, tag, "team", entry.key, proto, { "utl-manager.settings-team-reset" })
    end
  end
  return refs
end

--- Leader row: leaders as buttons (× removes), followed by a selection for a new leader.
function Panel.build_leaders(parent, refs)
  local tag = refs.tag
  local leader_row = parent.add({ type = "flow", direction = "horizontal" })
  refs.leader_row = leader_row
  leader_row.style.vertical_align = "center"
  leader_row.style.horizontal_spacing = 4
  leader_row.add({ type = "label", caption = { "utl-manager.settings-leaders" },
    tooltip = { "utl-manager.settings-leaders-tooltip" } })
  refs.leaders = leader_row.add({ type = "flow", direction = "horizontal" })
  refs.leaders.style.horizontal_spacing = 4
  refs.leader_add = leader_row.add({ type = "drop-down", tooltip = { "utl-manager.settings-leader-add" },
    tags = { [tag] = "leader_add" } })
  refs.leader_add.style.width = 200
end

--- Without teams: show the loading values as map values (only admins may change them).
local function refresh_solo(refs, can_edit)
  if refs.leader_row then refs.leader_row.visible = false end
  for _, r in pairs(refs.rows) do
    local name = r.proto.name
    local value, own = Config.value(name), Config.is_own(name)
    Row.show(r, value)
    r.input.enabled = can_edit
    r.reset.enabled = can_edit and (own or value ~= r.proto.default_value)
    r.hint.caption = own and { "utl-manager.settings-map-own", Row.text_of(r.proto, settings.global[name].value) }
      or { "utl-manager.settings-default", Row.text_of(r.proto, r.proto.default_value) }
  end
end

--- Show the team `force_index`; `can_edit` = fields and leader buttons can be used.
--- `keep_last` = make it impossible to remove the last leader (admins may remove the last one too).
--- `solo` = there are no teams (see refresh_solo).
function Panel.refresh(refs, force_index, can_edit, keep_last, solo)
  if solo then return refresh_solo(refs, can_edit) end
  if refs.leader_row then Panel.refresh_leaders(refs, force_index, can_edit, keep_last) end
  for key, r in pairs(refs.rows) do
    Row.show(r, TeamConfig.get(force_index, key))
    local own = TeamConfig.is_own(force_index, key)
    r.input.enabled = can_edit
    r.reset.enabled = own and can_edit
    r.hint.caption = own and { "utl-manager.settings-team-own", Row.text_of(r.proto, Config.value(r.proto.name)) }
      or { "utl-manager.settings-team-map" }
  end
end

--- Refresh the leader row; `can_edit` = buttons can be used.
function Panel.refresh_leaders(refs, force_index, can_edit, keep_last)
  refs.leader_row.visible = true
  local leaders, others = Teams.members(force_index)
  refs.leaders.clear()
  local removable = can_edit and (not keep_last or #leaders > 1)
  for _, leader in ipairs(leaders) do
    refs.leaders.add({ type = "button", style = "utl_net_chip",
      caption = removable and (leader.name .. "  ×") or leader.name,
      tooltip = { removable and "utl-manager.settings-leader-remove" or "utl-manager.settings-leader-last", leader.name },
      enabled = removable, mouse_button_filter = { "left" },
      tags = { [refs.tag] = "leader_remove", player = leader.index } })
  end
  local items, candidates = {}, {}
  for i, member in ipairs(others) do items[i], candidates[i] = member.name, member.index end
  refs.leader_add.items = items
  if #refs.leader_add.items > 0 then refs.leader_add.selected_index = 0 end
  refs.leader_add.enabled = can_edit and #items > 0
  refs.candidates = candidates
end

--- Take over a team value from an action (the caller checks the rights). Without teams (`solo`)
--- the map value is set. Returns true on a change.
function Panel.apply(refs, force_index, action, id, element, solo)
  local r = refs.rows[id]
  if not r then return false end
  local value, ok = Row.read(action, element, r.proto)
  if not ok then return false end
  if solo then
    local name = r.proto.name
    -- ⟲: manager value removed; if none is set, back to the default
    if value == nil and not Config.is_own(name) then value = r.proto.default_value end
    if value ~= nil and Config.value(name) == value then return false end
    Config.set(name, value)
    return true
  end
  TeamConfig.set(force_index, id, value)
  return true
end

return Panel
