--- Live display: what the station
--- offers (green) and needs (red) right now – after thresholds and requests –, its stock on the wires and what is
--- on the way: arriving by train (blue) or reserved for a train (yellow).
local Widgets = require("scripts.gui.common.widgets")
local Reader = require("scripts.stations.reader")
local Transit = require("scripts.gui.common.transit")

local Goods = {}

local COLUMNS = 10

--- Only for stations that can offer or request (station, cleanup with "offer contents
--- again"), otherwise nil. `columns` = slots per row (default 10).
function Goods.build(parent, station, columns)
  columns = columns or COLUMNS
  local roles = station.config.roles
  if station.config.mode ~= "station" and not roles.provider then return nil end
  local refs = {}
  parent.add({ type = "label", style = "utl_header_label", caption = { "utl-gui.goods" } })
  refs.grid = Widgets.slot_grid(parent, columns)
  parent.add({ type = "label", style = "utl_header_label", caption = { "utl-gui.stock" }, tooltip = { "utl-gui.stock-tooltip" } })
  refs.stock = Widgets.slot_grid(parent, columns)
  refs.transit_label = parent.add({ type = "label", style = "utl_header_label" })
  refs.transit = Widgets.slot_grid(parent, columns)
  return refs
end

function Goods.refresh(refs, station)
  if not refs then return end
  refs.grid.clear()
  Widgets.add_slots(refs.grid, station.provide, "provide", "utl-gui.goods-provide")
  Widgets.add_slots(refs.grid, station.request, "request", "utl-gui.goods-request")
  refs.stock.clear()
  Widgets.add_slots(refs.stock, Reader.on_wire(station), "cargo")

  local deliveries = storage.deliveries
  local unit = station.unit
  refs.transit.clear()
  Transit.add_slots(refs.transit, unit)
  local ids = Transit.ids_text(unit)
  refs.transit_label.caption = ids and { "utl-gui.transit-ids", deliveries.trains_at[unit] or 0, ids }
    or { "utl-gui.transit", deliveries.trains_at[unit] or 0 }
end

return Goods
