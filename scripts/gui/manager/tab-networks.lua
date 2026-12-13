--- Reiter „Netzwerke“: links alle Netze (je Oberfläche) mit Stationen, freien Zügen und
--- Lieferungen; rechts oben die Verbindungen des gewählten Netzes (Stern: Zentrum ↔ Partner) zum
--- Hinzufügen und Lösen, darunter die Stationen des Netzes und seiner verbundenen Netze.
local List = require("scripts.gui.common.list")
local Networks = require("scripts.stations.networks")
local Elevators = require("scripts.compat.se-elevators")
local Unlocks = require("scripts.core.unlocks")
local Filter = require("scripts.gui.manager.surface-filter")
local NetCheck = require("scripts.gui.manager.network-check")
local Pause = require("scripts.dispatcher.pause")
local Rights = require("scripts.core.rights")

local Tab = {}

local COLUMNS = {
  -- zusammen mit der Netzliste links (290) höchstens so breit wie der Manager-Inhalt (1040),
  -- Rahmen und Scrollbalken eingerechnet – vorher ragte die Liste rechts aus dem Fenster
  { caption = { "utl-manager.col-station" }, width = 300, sort = function(entry)
    local stop = entry.station.stop
    return stop and stop.valid and string.lower(stop.backer_name) or ""
  end },
  { caption = { "utl-manager.col-role" }, width = 200 },
  { caption = { "utl-manager.col-network" }, width = 170, sort = function(entry) return string.lower(entry.network) end },
}

local ROLE_ORDER = { "storage", "provider", "requester", "depot", "fuel", "cleanup" }

local function role_caption(cfg)
  local caption = { "" }
  for _, role in ipairs(ROLE_ORDER) do
    -- ein Lager hat intern auch Anbieter/Abnehmer/Cleanup – angezeigt wird nur „Lager“
    if cfg.roles[role] and not (cfg.roles.storage and role ~= "storage") then
      if #caption > 1 then caption[#caption + 1] = " + " end
      caption[#caption + 1] = { "utl-gui.role-" .. role }
    end
  end
  if #caption == 1 then caption[2] = { "utl-manager.role-none" } end
  return caption
end

function Tab.build(parent)
  local flow = parent.add({ type = "flow", direction = "horizontal" })
  flow.style.horizontal_spacing = 8
  flow.style.vertically_stretchable = true
  local left = flow.add({ type = "frame", style = "inside_deep_frame", direction = "vertical" })
  left.style.width = List.w(290)
  left.style.vertically_stretchable = true
  local list = left.add({ type = "list-box", tags = { utl_mgr = "network_list" } })
  list.style.horizontally_stretchable = true
  list.style.vertically_stretchable = true
  local right = flow.add({ type = "flow", direction = "vertical" })
  right.style.horizontally_stretchable = true
  right.style.vertically_stretchable = true

  -- Netzwerk-Check: was dem gewählten Netz fehlt (abschaltbar über „UTL: Hilfen anzeigen“)
  local checks = right.add({ type = "frame", style = "flib_shallow_frame_in_shallow_frame", direction = "vertical",
    visible = false })
  checks.style.horizontally_stretchable = true
  checks.style.padding = 8
  local check_labels = {}
  for i = 1, 5 do
    local label = checks.add({ type = "label" })
    label.style.single_line = false
    check_labels[i] = label
  end

  -- Netz pausieren: gut sichtbarer Knopf oben (GitHub #10, Marcel: Häkchen war zu versteckt)
  local pause_row = right.add({ type = "flow", direction = "horizontal" })
  pause_row.style.vertical_align = "center"
  local pause = pause_row.add({ type = "button", caption = { "utl-manager.network-pause" },
    tooltip = { "utl-manager.network-pause-tooltip" }, tags = { utl_mgr = "network_pause" } })
  local pause_note = pause_row.add({ type = "label" })
  pause_note.style.font_color = { 1, 0.6, 0.4 }

  -- Verbindungsleiste: verbundene Netze als Knöpfe, dahinter Auswahl, Feld für einen neuen Namen
  local bar = right.add({ type = "frame", style = "flib_shallow_frame_in_shallow_frame", direction = "vertical" })
  bar.style.horizontally_stretchable = true
  bar.style.padding = 8
  local caption = bar.add({ type = "label", tooltip = { "utl-gui.links-tooltip" } })
  caption.style.font_color = { 0.7, 0.7, 0.7 }
  caption.style.bottom_margin = 4
  local chips = bar.add({ type = "table", column_count = 4 })
  chips.style.horizontal_spacing = 4
  chips.style.vertical_spacing = 4
  chips.style.bottom_margin = 4
  local row = bar.add({ type = "flow", direction = "horizontal" })
  row.style.vertical_align = "center"
  local add = row.add({ type = "drop-down", tags = { utl_mgr = "link_add" } })
  add.style.minimal_width = List.w(220)
  local field = row.add({ type = "textfield", lose_focus_on_confirm = true, clear_and_focus_on_right_click = true,
    tooltip = { "utl-gui.networks-new-tooltip" }, tags = { utl_mgr = "link_name" } })
  field.style.width = List.w(200)
  local confirm = row.add({ type = "sprite-button", style = "utl_confirm_button", sprite = "utility/check_mark",
    tooltip = { "utl-gui.networks-new-tooltip" }, tags = { utl_mgr = "link_confirm" } })
  -- Nur mit Space Exploration: Netz darf über den Weltraumaufzug liefern
  local elevator = bar.add({ type = "checkbox", state = false, caption = { "utl-gui.elevator-network" },
    visible = Elevators.available(), tags = { utl_mgr = "elevator_network" } })
  elevator.style.top_margin = 4

  return {
    list = list, keys = {}, rows = List.build(right, COLUMNS),
    caption = caption, chips = chips, add = add, field = field, confirm = confirm, elevator = elevator, pause = pause, pause_note = pause_note,
    checks = checks, check_labels = check_labels,
  }
end

--- Alle Netze je Oberfläche (nur die gewählte). Schlüssel „<oberfläche>|<name>“.
local function collect(manager)
  local search = manager.search
  local nets, order = {}, {}
  local function ensure(surface_index, name)
    local key = surface_index .. "|" .. name
    if nets[key] == nil then
      if not Filter.match(manager, surface_index)
        or search ~= "" and not string.find(string.lower(name), search, 1, true) then
        nets[key] = false
      else
        nets[key] = { key = key, surface = surface_index, name = name, stations = {}, idle = 0, deliveries = 0 }
        order[#order + 1] = key
      end
    end
    return nets[key] or nil
  end

  for _, station in pairs(storage.stations.by_unit) do
    local stop, cfg = station.stop, station.config
    if cfg and stop and stop.valid and (not manager.force or stop.force_index == manager.force) then
      local net = ensure(stop.surface_index, cfg.network)
      if net then net.stations[#net.stations + 1] = station end
    end
  end
  -- Netze, die nur über eine Verbindung existieren (noch ohne eigene Station). Verbindungen kennen
  -- kein Team – deshalb nur, wenn eigene Stationen auf dieser Oberfläche stehen.
  local own_surface = {}
  for _, net in pairs(nets) do
    if net then own_surface[net.surface] = true end
  end
  for place, links in pairs(storage.network_links or {}) do
    local surface_index, force_index = Networks.split_place(place)
    if own_surface[surface_index] and force_index == manager.force then
      for center, partners in pairs(links.partners) do
        ensure(surface_index, center)
        for partner in pairs(partners) do ensure(surface_index, partner) end
      end
    end
  end
  -- freie Züge und Lieferungen je Netz und Oberfläche
  local by_id = storage.trains.by_id
  for _, net in pairs(nets) do
    if net then
      for id in pairs(storage.trains.idle[Networks.place(net.surface, manager.force or 1) .. "|" .. net.name] or {}) do
        local record = by_id[id]
        if record and record.surface_index == net.surface and Filter.train(manager, record.train) then
          net.idle = net.idle + 1
        end
      end
    end
  end
  for _, delivery in pairs(storage.deliveries.active) do
    -- Netz des Abnehmers (im Stern fährt oft ein Zug aus einem anderen Netz)
    local requester = storage.stations.by_unit[delivery.requester]
    local network = requester and requester.config.network or delivery.network
    local front = Filter.train(manager, delivery.train) and delivery.train.front_stock
    local net = front and network and nets[front.surface_index .. "|" .. network]
    if net then net.deliveries = net.deliveries + 1 end
  end

  table.sort(order, function(a, b)
    local na, nb = nets[a], nets[b]
    if na.name ~= nb.name then return na.name < nb.name end
    return na.surface < nb.surface
  end)
  return nets, order
end

local function fill(row, entry)
  local station = entry.station
  local stop = station.stop
  if stop and stop.valid then
    List.station_label(row, COLUMNS[1].width, stop.backer_name, stop)
  else
    List.cell(row, COLUMNS[1].width, { type = "label", caption = { "utl-manager.no-stop" } })
  end
  List.cell(row, COLUMNS[2].width, { type = "label", caption = role_caption(station.config) })
  local label = List.cell(row, COLUMNS[3].width, { type = "label", caption = entry.network })
  if not entry.own then label.style.font_color = { 0.7, 0.7, 0.7 } end
end

--- Verbindungsleiste für das gewählte Netz auffrischen.
local function refresh_links(refs, net, force, manager_player)
  if not (net and force) then
    refs.chips.clear()
    refs.links_sig = nil
    refs.caption.caption = { "utl-gui.links" }
    refs.add.items, refs.add.enabled, refs.field.enabled, refs.confirm.enabled = {}, false, false, false
    if refs.elevator and refs.elevator.valid then refs.elevator.enabled = false end
    if refs.pause and refs.pause.valid then refs.pause.enabled = false end
    return
  end
  local limit = Unlocks.networks_limit(force)
  local place = Networks.place(net.surface, force.index)
  if refs.pause and refs.pause.valid then
    local own = Pause.network_only(place, net.name)
    local player = game.get_player(manager_player or 0)
    local may = Pause.may(player, net.name)
    refs.pause.enabled = may
    refs.pause.tooltip = { may and "utl-manager.network-pause-tooltip" or "utl-manager.pause-not-allowed" }
    refs.pause.caption = { own and "utl-manager.network-resume" or "utl-manager.network-pause" }
    refs.pause.style = own and "red_button" or "button"
    refs.pause_note.caption = Pause.all(force.index) and { "utl-manager.pause-all-note" } or ""
  end
  local elevator = refs.elevator
  if elevator and elevator.valid and elevator.visible then
    elevator.enabled = true
    elevator.state = Elevators.enabled(force.index, net.name)
    elevator.tooltip = Elevators.at(place) and { "utl-gui.elevator-network-tooltip", net.name }
      or { "", { "utl-gui.elevator-network-tooltip", net.name }, "\n\n", { "utl-gui.elevator-none-here" } }
  end
  local star = Networks.star(place, net.name)
  local items = {}
  for _, name in ipairs(Networks.known()) do
    if name ~= net.name and Networks.can_link(place, net.name, name, math.max(limit, 1)) == true then
      items[#items + 1] = name
    end
  end
  -- Nur bei Änderungen neu bauen: sonst klappt eine offene Auswahl bei jedem Auffrischen zu
  local sig = table.concat({ place, net.name, star.role or "", star.center or "", table.concat(star.partners, "\1"),
    table.concat(items, "\1"), limit, tostring(manager_player and game.get_player(manager_player)
      and Rights.may(game.get_player(manager_player), "links", net.name)) }, "\2")
  if refs.links_sig == sig then return end
  refs.links_sig = sig
  refs.chips.clear()
  refs.caption.caption = star.role == "partner" and { "utl-gui.links" }
    or { "utl-gui.links-count", #star.partners, limit }
  local names = star.role == "partner" and { star.center } or star.partners
  for _, name in ipairs(names) do
    local center = star.role == "partner"
    refs.chips.add({
      type = "button",
      style = "utl_net_chip",
      caption = center and { "utl-gui.link-center-chip", name } or (name .. "  ×"),
      tooltip = { center and "utl-gui.link-leave-tooltip" or "utl-gui.networks-chip-tooltip", name },
      mouse_button_filter = { "left" },
      tags = { utl_mgr = "link_chip", network = name },
    })
  end
  refs.add.items = items
  if #refs.add.items > 0 then refs.add.selected_index = 0 end
  -- verbinden/trennen nur mit Recht (Verwalter oder zugeteilt, core/rights.lua)
  local player = game.get_player(manager_player or 0)
  local may_link = player ~= nil and Rights.may(player, "links", net.name)
  for _, chip in pairs(refs.chips.children) do
    chip.enabled = may_link
    if not may_link then chip.tooltip = { "utl-manager.links-not-allowed" } end
  end
  local open = may_link and star.role ~= "partner" and #star.partners < limit
  refs.add.enabled = open and #items > 0
  refs.field.enabled, refs.confirm.enabled = open, open
end

function Tab.refresh(refs, manager)
  local nets, order = collect(manager)
  local player = game.get_player(manager.player_index or 0)
  local hints = player and player.mod_settings["utl-show-hints"].value
  local check_of = hints and NetCheck.prepare(manager) or nil
  local items = {}
  for i, key in ipairs(order) do
    local net = nets[key]
    items[i] = { "utl-manager.network-entry", Filter.name(manager, net.name, net.surface), #net.stations,
      net.idle, net.deliveries }
    if Pause.network(Networks.place(net.surface, manager.force or 1), net.name) then
      -- vorn, sonst wird es bei langen Einträgen abgeschnitten (ohne Farbe: auf dem gelben Balken unlesbar)
      items[i] = { "", { "utl-manager.network-paused" }, " ", items[i] }
    end
    -- Warnzeichen vor Netzen, denen etwas Grundlegendes fehlt
    if check_of and NetCheck.has_warning(check_of(net.surface, net.name)) then
      items[i] = { "", "[img=utility/warning_icon] ", items[i] }
    end
  end
  refs.list.items = items
  refs.keys = order
  if #order == 0 then
    manager.network = nil
  elseif not nets[manager.network or ""] then
    manager.network = order[1]
  end
  for i, key in ipairs(order) do
    if key == manager.network then refs.list.selected_index = i end
  end

  local net = manager.network and nets[manager.network] or nil
  refresh_links(refs, net, player and player.force, player and player.index)

  -- Hinweise zum gewählten Netz
  local list = (check_of and net) and check_of(net.surface, net.name) or {}
  refs.checks.visible = #list > 0
  for i, label in ipairs(refs.check_labels) do
    local entry = list[i]
    label.visible = entry ~= nil
    if entry then
      label.caption = entry.warn and { "", "[img=utility/warning_icon] ", entry.text } or entry.text
      label.style.font_color = entry.warn and { 1, 0.85, 0.45 } or { 0.7, 0.7, 0.7 }
    end
  end

  -- Stationen des Netzes und seiner verbundenen Netze (auf derselben Oberfläche)
  local entries = {}
  if net then
    local related = {}
    for _, name in ipairs(Networks.related_list(Networks.place(net.surface, manager.force), net.name)) do
      related[name] = true
    end
    for _, station in pairs(storage.stations.by_unit) do
      local stop = station.stop
      if stop and stop.valid and stop.surface_index == net.surface and related[station.config.network]
        and (not manager.force or stop.force_index == manager.force) then
        entries[#entries + 1] = { station = station, network = station.config.network,
          own = station.config.network == net.name }
      end
    end
  end
  table.sort(entries, function(a, b)
    if a.own ~= b.own then return a.own end
    if a.network ~= b.network then return a.network < b.network end
    return a.station.unit < b.station.unit
  end)
  List.sync(refs.rows, entries, fill, COLUMNS, function(entry)
    local stop = entry.station.stop
    return table.concat({ entry.station.unit, stop and stop.valid and stop.backer_name or "", entry.network,
      tostring(entry.own), List.map_sig(entry.station.config.roles) }, "|")
  end)
end

--- Auswahl in der linken Liste.
function Tab.select(refs, manager, index)
  manager.network = refs.keys[index]
end

--- Gewähltes Netz als { surface, name } oder nil.
function Tab.selected(manager)
  local key = manager.network
  if not key then return nil end
  local surface, name = key:match("^(%d+)|(.+)$")
  return surface and { surface = tonumber(surface), name = name } or nil
end

return Tab
