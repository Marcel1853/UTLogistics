--- Section "Network" in the left box (networks have names, not numbers):
--- at the top the home network as a drop-down with a rename button, below it the box "Linked with".
--- Links apply to the whole network on this surface (star, see
--- scripts/stations/networks.lua), not only to this station.
local Networks = require("scripts.stations.networks")
local Unlocks = require("scripts.core.unlocks")
local Elevators = require("scripts.compat.se-elevators")

local Nets = {}

local DEFAULT_NETWORK = "default"

--- Networks that can be linked with the home network (free, not already in a star).
local function candidates(place, home, limit)
  local list = {}
  for _, name in ipairs(Networks.known()) do
    if name ~= home and Networks.can_link(place, home, name, math.max(limit, 1)) == true then
      list[#list + 1] = name
    end
  end
  return list
end

--- Linked networks as buttons; a click removes the link. If the home network is a partner itself,
--- its centre is shown here.
function Nets.fill_chips(chips, star)
  chips.clear()
  local names = star.role == "partner" and { star.center } or star.partners
  chips.visible = #names > 0 -- no empty row without links
  for _, name in ipairs(names) do
    local center = star.role == "partner"
    chips.add({
      type = "button",
      style = "utl_net_chip",
      caption = center and { "utl-gui.link-center-chip", name } or (name .. "  ×"),
      tooltip = { center and "utl-gui.link-leave-tooltip" or "utl-gui.networks-chip-tooltip", name },
      mouse_button_filter = { "left" },
      tags = { utl_action = "network_chip", network = name },
    })
  end
end

--- Entries of the list "Add network": only networks that can be linked. No placeholder
--- entry (otherwise it would appear once more in the opened list).
function Nets.fill_add(add, items)
  add.items = items
  if #add.items > 0 then add.selected_index = 0 end
  add.enabled = #items > 0
  add.tooltip = { #items > 0 and "utl-gui.networks-add-tooltip" or "utl-gui.networks-add-none" }
end

--- Input row (text field, ✓, ✗); `target` = "home" (rename the home network) or "extra"
--- (new extra network). It is only shown and hidden so that nothing is rebuilt while
--- typing (otherwise the focus would be lost).
local function edit_row(parent, target)
  local row = parent.add({ type = "flow", direction = "horizontal" })
  row.visible = false
  row.style.vertical_align = "center"
  row.style.top_margin = 4
  local field = row.add({
    type = "textfield",
    lose_focus_on_confirm = true,
    clear_and_focus_on_right_click = true,
    tooltip = { "utl-gui.network-name-tooltip" },
    tags = { utl_action = "network_name", target = target },
  })
  field.style.horizontally_stretchable = true
  field.style.maximal_width = 0
  row.add({ type = "sprite-button", style = "utl_confirm_button", sprite = "utility/check_mark",
    tooltip = { "utl-gui.network-name-tooltip" }, tags = { utl_action = "network_confirm", target = target } })
  row.add({ type = "sprite-button", style = "utl_cancel_button", sprite = "utility/close_black",
    tooltip = { "utl-gui.cancel" }, tags = { utl_action = "network_cancel", target = target } })
  return row, field
end

function Nets.build(parent, station)
  local cfg = station.config
  local refs = {}

  parent.add({ type = "label", style = "utl_header_label", caption = { "utl-gui.network" },
    tooltip = { "utl-gui.network-tooltip" } })

  -- home network
  local row = parent.add({ type = "flow", direction = "horizontal" })
  row.style.vertical_align = "center"
  row.add({ type = "sprite", style = "utl_entry_sprite", sprite = "virtual-signal/utl-network",
    tooltip = { "utl-gui.network-tooltip" } })
  local known = Networks.known()
  local selected = 1
  for i, name in ipairs(known) do
    if name == cfg.network then selected = i end
  end
  refs.pick = row.add({
    type = "drop-down",
    items = known,
    selected_index = selected,
    tooltip = { "utl-gui.network-pick-tooltip" },
    tags = { utl_action = "network_pick" },
  })
  refs.pick.style.horizontally_stretchable = true
  refs.pick.style.minimal_width = 150
  refs.rename = row.add({ type = "sprite-button", style = "utl_net_edit_button", sprite = "utility/rename_icon",
    tooltip = { "utl-gui.network-rename-tooltip" }, tags = { utl_action = "network_rename" } })
  refs.home_edit, refs.home_field = edit_row(parent, "home")

  -- Linked with: box across the full width, in it the linked networks as buttons and
  -- below them the row for adding (choose an existing network or create one with "New").
  local box = parent.add({ type = "frame", style = "flib_shallow_frame_in_shallow_frame", direction = "vertical" })
  box.style.padding = 8
  box.style.top_margin = 4
  box.style.horizontally_stretchable = true
  local stop = station.stop
  -- place = surface + team of the train stop (links apply per place)
  local place = stop and stop.valid and Networks.place_of(stop)
  local limit = Unlocks.networks_limit(Unlocks.force_of(station))
  local star = place and Networks.star(place, cfg.network) or { partners = {} }
  local caption = box.add({ type = "label",
    caption = star.role == "partner" and { "utl-gui.links" }
      or { "utl-gui.links-count", #star.partners, limit },
    tooltip = { "utl-gui.links-tooltip" } })
  caption.style.font_color = { 0.7, 0.7, 0.7 }
  caption.style.bottom_margin = 4
  refs.chips = box.add({ type = "table", column_count = 3 })
  refs.chips.style.horizontal_spacing = 4
  refs.chips.style.vertical_spacing = 4
  refs.chips.style.bottom_margin = 4
  Nets.fill_chips(refs.chips, star)

  local add_row = box.add({ type = "flow", direction = "horizontal" })
  add_row.style.vertical_align = "center"
  add_row.style.horizontally_stretchable = true
  refs.add = add_row.add({ type = "drop-down", tags = { utl_action = "network_add_pick" } })
  refs.add.style.horizontally_stretchable = true
  refs.add.style.minimal_width = 120
  Nets.fill_add(refs.add, place and candidates(place, cfg.network, limit) or {})
  refs.new = add_row.add({ type = "button", style = "utl_net_new_button", caption = { "utl-gui.networks-new" },
    tooltip = { "utl-gui.networks-new-tooltip" }, tags = { utl_action = "network_new" } })

  -- Lock adding and say why: partner (no star of its own), limit reached or not
  -- researched yet, or the station has no train stop (no surface).
  local why
  if not place then
    why = { "utl-gui.status-no-stop" }
  elseif star.role == "partner" then
    why = { "utl-gui.link-own-partner", star.center }
  elseif #star.partners >= limit then
    why = limit == 0 and { "utl-gui.research-needed", { "technology-name.utl-networks-1" } }
      or limit < Unlocks.MAX_NETWORKS and { "utl-gui.networks-limit-research", limit,
        { "technology-name." .. Unlocks.NETWORK_TECHS[limit + 1] } }
      or { "utl-gui.networks-limit", limit }
  end
  if why then
    refs.add.enabled, refs.new.enabled = false, false
    refs.add.tooltip, refs.new.tooltip = why, why
  end
  refs.new_edit, refs.new_field = edit_row(box, "extra")

  -- Space Exploration: deliveries via the space elevator (switch per network and team)
  if place and Elevators.available() then
    local _, force_index = Networks.split_place(place)
    local here = Elevators.at(place)
    refs.elevator = parent.add({ type = "checkbox", caption = { "utl-gui.elevator-network" },
      state = Elevators.enabled(force_index, cfg.network),
      tooltip = here and { "utl-gui.elevator-network-tooltip", cfg.network }
        or { "", { "utl-gui.elevator-network-tooltip", cfg.network }, "\n\n", { "utl-gui.elevator-none-here" } },
      tags = { utl_action = "elevator_network" } })
    refs.elevator.style.top_margin = 4
  end

  return refs
end

--- Show the input row: `target` is "home" (rename the home network) or "extra" (create a network).
function Nets.start_edit(refs, target, text)
  local row, field = refs.home_edit, refs.home_field
  if target == "extra" then row, field = refs.new_edit, refs.new_field end
  field.text = text or ""
  row.visible = true
  if target == "home" then refs.pick.enabled = false end
  field.focus()
  field.select_all()
end

function Nets.stop_edit(refs, target)
  if target == "extra" then
    refs.new_edit.visible = false
  else
    refs.home_edit.visible = false
    refs.pick.enabled = true
  end
end

--- Text of the input row of a target.
function Nets.edit_text(refs, target)
  return (target == "extra" and refs.new_field or refs.home_field).text
end

--- Set the home network; empty means "default". A network is never home and extra network at once.
function Nets.apply_home(cfg, text)
  local name = text and text:match("^%s*(.-)%s*$") or ""
  cfg.network = name ~= "" and name or DEFAULT_NETWORK
end

return Nets
