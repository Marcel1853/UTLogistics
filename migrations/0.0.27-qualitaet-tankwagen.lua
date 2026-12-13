-- Measure the cargo space of parked trains again: up to 0.0.26 fluid wagons always counted with normal quality (legendary = 2.5 times).
-- Otherwise it is only measured the next time a train parks; this migration runs once per save.
local trains = storage.trains
if not (trains and trains.by_id) then return end
for _, record in pairs(trains.by_id) do
  local train = record.train
  if train and train.valid and record.fluid then
    local fluid = 0
    for _, wagon in pairs(train.fluid_wagons) do
      fluid = fluid + wagon.prototype.get_fluid_capacity(wagon.quality)
    end
    record.fluid = fluid
  end
end
