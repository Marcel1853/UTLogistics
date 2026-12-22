--- Role filter in the "Stations" tab (GitHub #26): one button per role to switch on/off. If none is pressed,
--- the list shows all stations. The selection is per player and stays saved (storage.manager_prefs).
local Filter = require("scripts.gui.manager.surface-filter")

local RoleFilter = {}

local ORDER = { "storage", "provider", "requester", "depot", "fuel", "cleanup" }

--- Roles the manager shows for this station. Internally a storage also has provider/requester/cleanup –
--- it is displayed and filtered only as "Storage".
function RoleFilter.shown(station)
  local roles = station.config.roles
  if roles.storage then return { "storage" } end
  local list = {}
  for _, role in ipairs(ORDER) do
    if roles[role] then list[#list + 1] = role end
  end
  return list
end

--- Build the row of buttons; returns { [role] = button }.
function RoleFilter.build(parent)
  local flow = parent.add({ type = "flow", direction = "horizontal" })
  flow.style.vertical_align = "center"
  flow.style.horizontal_spacing = 4
  flow.add({ type = "label", caption = { "utl-manager.role-filter" }, tooltip = { "utl-manager.role-filter-tooltip" } })
  local buttons = {}
  for _, role in ipairs(ORDER) do
    local name = { "utl-gui.role-" .. role }
    local button = flow.add({ type = "button", caption = name, mouse_button_filter = { "left" },
      tooltip = { "", "[font=default-bold]", name, "[/font]\n", { "utl-manager.role-filter-tooltip" } },
      tags = { utl_mgr = "role_filter", role = role } })
    button.style.minimal_width = 0
    button.style.height = 28
    button.style.left_padding = 8
    button.style.right_padding = 8
    button.style.horizontally_squashable = true
    buttons[role] = button
  end
  return buttons
end

--- Roles selected by the player ({ [role] = true }) or nil = show all. Synchronises the buttons.
function RoleFilter.apply(manager, buttons)
  local picked = Filter.prefs(manager.player_index).roles
  for role, button in pairs(buttons) do
    local on = picked ~= nil and picked[role] == true
    if button.valid and button.toggled ~= on then button.toggled = on end
  end
  return picked and next(picked) and picked or nil
end

--- Does the station match the selection (at least one of its roles)?
function RoleFilter.match(picked, station)
  if not picked then return true end
  for _, role in ipairs(RoleFilter.shown(station)) do
    if picked[role] then return true end
  end
  return false
end

function RoleFilter.toggle(player_index, role)
  local p = Filter.prefs(player_index)
  p.roles = p.roles or {}
  p.roles[role] = not p.roles[role] or nil
end

return RoleFilter
