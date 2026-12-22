--- Fuel level of the locomotives. A train counts as low if *one* of its locomotives is below the
--- limit (map setting "Refuel below (%)"). service-stops.lua looks for the fuel station.
local ServiceStops = require("scripts.trains.service-stops")

local Fuel = {}

--- Fill level of a locomotive (0..1); locomotives without a fuel inventory (electric) count as full.
local function fraction(locomotive)
  local inventory = locomotive.get_fuel_inventory()
  if not inventory then return 1 end
  local size = #inventory
  if size == 0 then return 1 end
  local sum = 0
  for i = 1, size do
    local stack = inventory[i]
    if stack.valid_for_read then sum = sum + stack.count / stack.prototype.stack_size end
  end
  return sum / size
end

--- Lowest fill level of all locomotives of the train.
function Fuel.lowest(train)
  local lowest = 1
  local locomotives = train.locomotives
  for _, list in pairs({ locomotives.front_movers, locomotives.back_movers }) do
    for _, locomotive in pairs(list) do
      local value = fraction(locomotive)
      if value < lowest then lowest = value end
    end
  end
  return lowest
end

function Fuel.is_low(train)
  local threshold = storage.cfg.fuel_threshold
  return threshold > 0 and Fuel.lowest(train) < threshold / 100
end

--- Below the minimum fuel (map setting, default 10 %): without a reachable free
--- fuel station the train does no more jobs, it stays in the depot (warning "Out of fuel").
function Fuel.is_empty(train)
  local minimum = storage.cfg.fuel_minimum or 0
  return minimum > 0 and Fuel.lowest(train) < minimum / 100
end

--- Suitable fuel station if the train is low; otherwise nil.
function Fuel.stop_if_low(train, network)
  if not Fuel.is_low(train) then return nil end
  return ServiceStops.find(train, network, "fuel")
end

--- Does the train have to refuel before a job? Only if it is low AND there is a fuel station in the
--- network that it can reach (`from_stop` = depot/train stop it is standing at) – if you play without
--- UTL fuel stations (own interrupts, by hand), your trains run normally. Without `from_stop`
--- every fuel station in the network counts.
function Fuel.needs_station(train, network, from_stop)
  if not Fuel.is_low(train) then return false end
  if from_stop then return ServiceStops.reachable(train, from_stop, network, "fuel") end
  return ServiceStops.exists(network, "fuel", train.front_stock)
end

return Fuel
