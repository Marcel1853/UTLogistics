--- Reiter „Rechte“ (nur für Verwalter: Admins und Team-Leiter, core/rights.lua):
---   * oben die Team-Auswahl (nur Admins) und die Team-Leiter (aus dem Reiter „Einstellungen“ hierher umgezogen),
---   * darunter links die Mitglieder des Teams, rechts die Rechte des gewählten Mitglieds: Häkchen, bei
---     netzbezogenen Rechten „keine / alle Netze / bestimmte Netze“ mit einem Häkchen je Netz.
--- Kein Auffrischen im Takt (wie „Einstellungen“): gebaut wird beim Öffnen des Reiters und nach jeder Änderung.
local Rights = require("scripts.core.rights")
local Teams = require("scripts.core.teams")
local TeamPanel = require("scripts.gui.common.team-panel")
local Section = require("scripts.gui.common.section")

local Tab = {}

local TAG = "utl_mgr"
local MODE_NONE, MODE_ALL, MODE_SOME = 1, 2, 3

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
  local box = pane.add({ type = "flow", direction = "vertical" })
  box.style.padding = { 0, 12, 8, 0 }
  box.style.vertical_spacing = 12
  local refs = {}

  local _, _, head = Section.add(box, { "utl-manager.rights-title" })
  note(head).caption = { "utl-manager.rights-note" }
  local pick_row = head.add({ type = "flow", direction = "horizontal" })
  pick_row.style.vertical_align = "center"
  pick_row.add({ type = "label", caption = { "utl-manager.rights-team" } })
  refs.force_pick = pick_row.add({ type = "drop-down", tags = { [TAG] = "rights_force" } })
  refs.force_pick.style.width = 220
  refs.pick_row = pick_row
  refs.team = TeamPanel.build(head, TAG, { values = false })
  refs.leader_note = note(head)

  local _, _, body = Section.add(box, { "utl-manager.rights-members" })
  local row = body.add({ type = "flow", direction = "horizontal" })
  row.style.horizontal_spacing = 12
  refs.members_list = row.add({ type = "list-box", tags = { [TAG] = "rights_player" } })
  refs.members_list.style.width = 260
  refs.members_list.style.height = 300
  refs.detail = row.add({ type = "flow", direction = "vertical" })
  refs.detail.style.vertical_spacing = 6
  return refs
end

--- Teams (Forces mit Spielern) für die Auswahl der Admins.
local function forces_with_players()
  local list = {}
  for _, force in pairs(game.forces) do
    if #force.players > 0 then list[#list + 1] = force end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  return list
end

--- Netznamen der Stationen dieses Teams, dazu schon zugeteilte (Netz gerade ohne Station).
local function network_names(force_index, extra)
  local seen, list = {}, {}
  local function add(name)
    if name and not seen[name] then seen[name] = true; list[#list + 1] = name end
  end
  for _, station in pairs(storage.stations.by_unit) do
    local stop = station.stop
    if stop and stop.valid and stop.force_index == force_index then add(station.config.network or "default") end
  end
  for name in pairs(extra or {}) do add(name) end
  table.sort(list)
  return list
end

--- Gewähltes Team: Admins dürfen ein anderes wählen, sonst das eigene.
local function chosen_force(manager, player)
  local index = manager.rights_force
  if player.admin and index and game.forces[index] then return index end
  return player.force_index
end

local function member_caption(member)
  local mark = member.admin and { "utl-manager.rights-mark-admin" }
    or (Teams.active() and Teams.is_leader(member)) and { "utl-manager.rights-mark-leader" } or ""
  local caption = { "", member.name, " ", mark }
  if not member.connected then caption = { "", "[color=0.6,0.6,0.6]", caption, "[/color]" } end
  return caption
end

--- Rechte des gewählten Mitglieds zeigen.
local function fill_detail(refs, manager, force_index, target, editable)
  local detail = refs.detail
  detail.clear()
  if not target then
    note(detail).caption = { "utl-manager.rights-pick-member" }
    return
  end
  detail.add({ type = "label", style = "caption_label", caption = target.name })
  if Rights.is_manager(target) then
    note(detail).caption = { target.admin and "utl-manager.rights-is-admin" or "utl-manager.rights-is-leader" }
    return
  end
  local own = Rights.get(force_index, target.index) or {}
  manager.rights_some = manager.rights_some or {}
  for _, entry in ipairs(Rights.LIST) do
    local key, value = entry.key, own[entry.key]
    if not entry.network then
      detail.add({ type = "checkbox", state = value == true, caption = { "utl-manager.right-" .. key },
        tooltip = { "utl-manager.right-" .. key .. "-tooltip" }, enabled = editable,
        tags = { [TAG] = "rights_flag", right = key } })
    else
      local line = detail.add({ type = "flow", direction = "horizontal" })
      line.style.vertical_align = "center"
      local label = line.add({ type = "label", caption = { "utl-manager.right-" .. key },
        tooltip = { "utl-manager.right-" .. key .. "-tooltip" } })
      label.style.width = 220
      local some = type(value) == "table" or manager.rights_some[key] == target.index
      local mode = value == true and MODE_ALL or some and MODE_SOME or MODE_NONE
      line.add({ type = "drop-down", selected_index = mode, enabled = editable,
        items = { { "utl-manager.rights-mode-none" }, { "utl-manager.rights-mode-all" }, { "utl-manager.rights-mode-some" } },
        tags = { [TAG] = "rights_mode", right = key } })
      if mode == MODE_SOME then
        local grid = detail.add({ type = "table", column_count = 3 })
        grid.style.left_margin = 24
        grid.style.horizontal_spacing = 16
        local names = network_names(force_index, type(value) == "table" and value or nil)
        if #names == 0 then note(grid).caption = { "utl-manager.rights-no-networks" } end
        for _, name in ipairs(names) do
          grid.add({ type = "checkbox", caption = name, enabled = editable,
            state = type(value) == "table" and value[name] == true or false,
            tags = { [TAG] = "rights_net", right = key, network = name } })
        end
      end
    end
  end
end

function Tab.refresh(refs, manager)
  local player = game.get_player(manager.player_index)
  if not player then return end
  local force_index = chosen_force(manager, player)
  local editable = Rights.can_manage(player, force_index)

  -- Team-Auswahl nur für Admins
  refs.pick_row.visible = player.admin
  if player.admin then
    local forces, items, selected = forces_with_players(), {}, 0
    refs.forces = {}
    for i, force in ipairs(forces) do
      items[i], refs.forces[i] = force.name, force.index
      if force.index == force_index then selected = i end
    end
    refs.force_pick.items = items
    refs.force_pick.selected_index = selected
  end

  -- Leiter: nur mit Teams und fürs eigene Team (andere Teams: /utl-admin)
  local own_team = force_index == player.force_index
  if Teams.active() and own_team then
    TeamPanel.refresh_leaders(refs.team, force_index, Teams.can_edit(player), not player.admin)
    refs.leader_note.caption = ""
  else
    refs.team.leader_row.visible = false
    refs.leader_note.caption = { Teams.active() and "utl-manager.rights-other-team" or "utl-manager.rights-no-teams" }
  end

  -- Mitglieder
  local force = game.forces[force_index]
  local members = {}
  for _, member in pairs(force and force.players or {}) do members[#members + 1] = member end
  table.sort(members, function(a, b) return a.name < b.name end)
  local items, target = {}, nil
  refs.members = {}
  for i, member in ipairs(members) do
    items[i], refs.members[i] = member_caption(member), member.index
    if member.index == manager.rights_player then target = member end
  end
  refs.members_list.items = items
  for i, index in ipairs(refs.members) do
    if index == manager.rights_player then refs.members_list.selected_index = i end
  end
  fill_detail(refs, manager, force_index, target, editable)
end

--- Aktion aus dem Reiter übernehmen. Liefert true, wenn sie hierher gehört (der Aufrufer frischt dann auf).
function Tab.handle(refs, manager, player, action, tags, element)
  if action == "rights_force" then
    manager.rights_force = refs.forces and refs.forces[element.selected_index] or nil
    manager.rights_player = nil
    return true
  elseif action == "rights_player" then
    manager.rights_player = refs.members and refs.members[element.selected_index] or nil
    return true
  end
  if not (action == "rights_flag" or action == "rights_mode" or action == "rights_net") then return false end
  local force_index = chosen_force(manager, player)
  local target = manager.rights_player and game.get_player(manager.rights_player)
  if not (target and target.force_index == force_index and Rights.can_manage(player, force_index)) then return true end
  local key = tags.right
  manager.rights_some = manager.rights_some or {}
  if action == "rights_flag" then
    Rights.set(force_index, target.index, key, element.state or nil)
  elseif action == "rights_mode" then
    local mode = element.selected_index
    local own = Rights.get(force_index, target.index)
    local current = own and own[key]
    manager.rights_some[key] = mode == MODE_SOME and target.index or nil
    if mode == MODE_NONE then
      Rights.set(force_index, target.index, key, nil)
    elseif mode == MODE_ALL then
      Rights.set(force_index, target.index, key, true)
    elseif type(current) ~= "table" then
      Rights.set(force_index, target.index, key, nil) -- „bestimmte Netze“: erst nach dem ersten Häkchen gespeichert
    end
  else
    manager.rights_some[key] = target.index -- Auswahl bleibt offen, auch wenn das letzte Häkchen weg ist
    Rights.set_network(force_index, target.index, key, tags.network, element.state)
  end
  return true
end

return Tab
