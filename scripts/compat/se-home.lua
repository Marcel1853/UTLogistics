--- Way home through the space elevator (Space Exploration): a train that is on the other side after a
--- delivery through the elevator cannot find its depot there. The elevator stop of this side is then
--- put in front of the next permanent stop of its schedule (usually the depot) – after
--- fuel and cleanup stops that UTL has just inserted (those are on this side).
local Networks = require("scripts.stations.networks")
local Elevators = require("scripts.compat.se-elevators")

local OwnRecords = require("scripts.trains.own-records")

local Home = {}

--- Put the elevator stop in front of the next permanent stop if the train is not on the side of its
--- home depot. Returns true if a stop was inserted.
function Home.ensure(train)
  if not (storage.elevators and train.valid and not train.manual_mode) then return false end
  local front = train.front_stock
  local home = storage.trains.home[train.id]
  local depot = home and home.stop
  if not (front and depot and depot.valid) or depot.surface_index == front.surface_index then return false end
  local unit = storage.stations.by_stop[depot.unit_number]
  local station = unit and storage.stations.by_unit[unit]
  local network = station and station.config.network or "default"
  local route = Elevators.route(Networks.place_of(front), Networks.place_of(depot), network, front.position)
  if not route then return false end
  local schedule = train.get_schedule()
  if not schedule then return false end
  local count = schedule.get_record_count() or 0
  local current = math.max(schedule.current or 1, 1)
  local index = current
  while index <= count do
    local record = schedule.get_record({ schedule_index = index })
    if not (record and record.temporary) then break end
    if record.station == route.here.backer_name then return false end -- already planned
    index = index + 1
  end
  OwnRecords.add(schedule, {
    station = route.here.backer_name,
    temporary = true,
    wait_conditions = {},
    index = { schedule_index = index },
  })
  if index == current then schedule.go_to_station(index) end
  return true
end

return Home
