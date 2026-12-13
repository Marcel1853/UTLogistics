--- Window "Report a bug", step 1: "Check first – maybe it is not a bug at all." Collects what is often one's
--- own setting: stations without wire/role/request, waiting requests with the reason, networks without a depot
--- or trains, plus the latest UTL warnings. Works independently of "UTL: show hints".
local Hints = require("scripts.gui.station.hints")
local NetCheck = require("scripts.gui.manager.network-check")
local Why = require("scripts.dispatcher.why")

local Checks = {}

local MAX = 12

--- List { text = LocalisedString, surface = n, position = MapPosition } for the team of the player.
function Checks.collect(player)
  local force = player.force_index
  local list = {}
  local function add(text, surface, position)
    if #list >= MAX then return end
    list[#list + 1] = { text = text, surface = surface, position = position }
  end

  local nets = {}
  for _, station in pairs(storage.stations.by_unit) do
    local stop = station.stop
    if stop and stop.valid and stop.force_index == force then
      nets[stop.surface_index .. "|" .. station.config.network] = { stop.surface_index, station.config.network, stop }
      local step = Hints.next_step(station)
      if step then add({ "utl-report.check-station", stop.backer_name, step }, stop.surface_index, stop.position) end
      for _, entry in ipairs(Why.list(station)) do
        add({ "utl-report.check-station", stop.backer_name,
          { "utl-gui.why", Hints.icon(entry.key), Hints.reason_text(entry) } }, stop.surface_index, stop.position)
      end
    end
  end

  local check_of = NetCheck.prepare({ force = force })
  for _, net in pairs(nets) do
    for _, entry in ipairs(check_of(net[1], net[2])) do
      if entry.warn then add({ "utl-report.check-network", net[2], entry.text }, net[3].surface_index, net[3].position) end
    end
  end

  -- latest UTL warnings of the own team (the list is already sorted by time, newest first)
  local alerts = 0
  for _, entry in ipairs(storage.alert_log or {}) do
    if alerts >= 4 then break end
    if entry.force == force and entry.position then
      alerts = alerts + 1
      add(entry.message, entry.surface, entry.position)
    end
  end
  return list
end

return Checks
