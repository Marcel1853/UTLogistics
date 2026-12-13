--- Reiter „Stationen“: Name + Rolle | Angebot/Bedarf | Unterwegs | Züge.
local List = require("scripts.gui.common.list")
local Widgets = require("scripts.gui.common.widgets")
local Transit = require("scripts.gui.common.transit")
local Networks = require("scripts.stations.networks")
local Filter = require("scripts.gui.manager.surface-filter")
local RoleFilter = require("scripts.gui.manager.role-filter")
local Pause = require("scripts.dispatcher.pause")

local Tab = {}

--- Summe der Mengen einer Warenliste (zum Sortieren).
local function total(...)
  local sum = 0
  for i = 1, select("#", ...) do
    for _, amount in pairs(select(i, ...) or {}) do sum = sum + amount end
  end
  return sum
end

local COLUMNS = {
  { caption = { "utl-manager.col-station" }, width = 330, sort = function(station)
    local stop = station.stop
    return stop and stop.valid and string.lower(stop.backer_name) or ""
  end },
  { caption = { "utl-manager.col-goods" }, width = 220, desc_first = true,
    sort = function(station) return total(station.provide, station.request) end },
  { caption = { "utl-manager.col-transit" }, width = 220, desc_first = true, sort = function(station)
    local deliveries = storage.deliveries
    return total(deliveries.incoming[station.unit], deliveries.outgoing[station.unit])
  end },
  { caption = { "utl-manager.col-trains" }, width = 90, desc_first = true,
    sort = function(station) return storage.deliveries.trains_at[station.unit] or 0 end },
}

-- Manager des laufenden Auffrischens (fill bekommt nur Zeile und Station)
local current = nil

local function role_caption(station)
  local cfg = station.config
  local caption = { "" }
  for _, role in ipairs(RoleFilter.shown(station)) do
    if #caption > 1 then caption[#caption + 1] = " + " end
    caption[#caption + 1] = { "utl-gui.role-" .. role }
  end
  if #caption == 1 then caption[2] = { "utl-manager.role-none" } end
  local stop = station.stop
  local links = stop and stop.valid and Networks.link_text(Networks.place_of(stop), cfg.network) or ""
  if cfg.network ~= "default" or links ~= "" then
    caption = { "", caption, "  [", cfg.network, links ~= "" and (" " .. links) or "", "]" }
  end
  if current and current.several then caption = { "", caption, "  · ", Filter.label((Filter.place_of(station))) } end
  return caption
end

function Tab.build(parent)
  local roles = RoleFilter.build(parent)
  return { roles = roles, rows = List.build(parent, COLUMNS) }
end

local function fill(row, station)
  local stop = station.stop
  local name_flow = List.cell(row, COLUMNS[1].width, { type = "flow", direction = "vertical" })
  name_flow.style.vertical_spacing = 0
  if stop and stop.valid then
    List.station_label(name_flow, COLUMNS[1].width, stop.backer_name, stop)
  else
    -- Combinator ohne verbundene Haltestelle: deutlich zeigen, was fehlt
    local e = station.entity
    local missing = List.cell(name_flow, COLUMNS[1].width, { type = "label", style = "clickable_label",
      caption = { "utl-manager.no-stop" }, tooltip = { "utl-gui.status-no-stop" },
      tags = e.valid and { utl_mgr = "goto", surface = e.surface_index, x = e.position.x, y = e.position.y } or nil })
    missing.style.font_color = { 1, 0.4, 0.3 }
  end
  -- zweite Zeile: Rolle und Netz, dazu die Position (Wunsch aus GitHub #7: Koordinaten im Manager)
  local where = stop and stop.valid and stop or station.entity
  local caption = role_caption(station)
  if where and where.valid then caption = { "", caption, "   (", List.coords(where.position), ")" } end
  -- Hinweis vorn, damit er auch bei langen Zeilen sichtbar bleibt
  if Pause.station(station) then caption = { "", List.PAUSED, " ", caption } end
  local role = name_flow.add({ type = "label", caption = caption })
  role.style.font_color = { 0.7, 0.7, 0.7 }

  local goods = Widgets.slot_grid(row, 5)
  Widgets.add_slots(goods, station.provide, "provide", "utl-gui.goods-provide", true)
  Widgets.add_slots(goods, station.request, "request", "utl-gui.goods-request", true)

  local deliveries = storage.deliveries
  local transit = Widgets.slot_grid(row, 5)
  Transit.add_slots(transit, station.unit, true)

  local ids = Transit.ids_text(station.unit)
  List.cell(row, COLUMNS[4].width, { type = "label", caption = tostring(deliveries.trains_at[station.unit] or 0),
    tooltip = ids and { "utl-gui.transit-ids-tooltip", ids } or nil })
end

function Tab.refresh(refs, manager)
  local search = manager.search
  local items, names = {}, {}
  current = manager
  local picked = RoleFilter.apply(manager, refs.roles)
  for _, station in pairs(storage.stations.by_unit) do
    local stop = station.stop
    local name = stop and stop.valid and stop.backer_name or ""
    if Filter.station(manager, station) and RoleFilter.match(picked, station)
      and (search == "" or string.find(string.lower(name), search, 1, true))
      and Filter.ware(manager, station.provide, station.request, storage.deliveries.incoming[station.unit],
        storage.deliveries.outgoing[station.unit]) then
      items[#items + 1] = station
      names[station] = name
    end
  end
  table.sort(items, function(a, b)
    if names[a] ~= names[b] then return names[a] < names[b] end
    return a.unit < b.unit
  end)
  local deliveries = storage.deliveries
  List.sync(refs.rows, items, fill, COLUMNS, function(station)
    -- Angebot/Bedarf über `version` (steigt nur bei Änderung), dazu Name, Netz, Rollen, Transit, Pause
    local stop = station.stop
    local cfg = station.config
    return table.concat({ station.unit, station.version or 0, stop and stop.valid and stop.backer_name or "",
      cfg.network, stop and stop.valid and Networks.link_text(Networks.place_of(stop), cfg.network) or "",
      List.map_sig(cfg.roles), List.map_sig(deliveries.incoming[station.unit]),
      List.map_sig(deliveries.outgoing[station.unit]), deliveries.trains_at[station.unit] or 0,
      tostring(manager.several), tostring(Pause.station(station)) }, "|")
  end)
  current = nil
end

return Tab
