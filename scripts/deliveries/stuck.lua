--- Stuck detection (map value "utl-stuck-minutes", default 5, 0 = off): if a delivery train
--- stands for longer than this many minutes without progress – waiting at a signal, finding no path,
--- destination full – the warning "Train is stuck" is raised (group "train") and the manager shows it.
--- Only report, never abort.
---
--- Exception: orphaned deliveries. If a delivery train has had no state change for at least one minute
--- and not a single UTL stop is left in its schedule (emptied by hand or by another
--- mod), it will never get there – the delivery would block the demand of the requester
--- forever. Then it is aborted ("schedule lost").
---
--- Progress = every state change of the train (on_train_changed_state, no polling):
--- `delivery.progress` = tick. Checked round-robin in the heartbeat with a fixed budget.
local Alerts = require("scripts.alerts.alerts")
local Deliveries = require("scripts.deliveries.deliveries")
local Rekey = require("scripts.trains.rekey")
local Held = require("scripts.trains.held")
local Depot = require("scripts.trains.depot")
local Log = require("scripts.lib.log")

local Stuck = {}

local S = defines.train_state
local WAITING = {
  [S.wait_signal] = true, [S.arrive_signal] = true, [S.no_path] = true, [S.destination_full] = true,
}
local BUDGET = 50
local ORPHAN_TICKS = 3600 -- only look at the schedule after one minute without a state change

--- Schedule as a short text for the log; also returns whether there is still a UTL stop in it
--- (temporary and not from an interrupt).
local function utl_records(train)
  local schedule = train.get_schedule()
  local records = schedule and schedule.get_records()
  if not records then return false, "(kein Fahrplan)" end
  local found, names = false, {}
  for i, record in ipairs(records) do
    if record.temporary and not record.created_by_interrupt then found = true end
    if i <= 10 then
      names[#names + 1] = (record.station or (record.rail and "Gleis") or "?") .. (record.temporary and "*" or "")
    end
  end
  return found, table.concat(names, ", ")
end

--- Abort a delivery without a UTL stop in the schedule (then returns true). If the train is already in the
--- depot, it is free afterwards.
local function cancel_if_orphan(delivery, train)
  local found, schedule_text = utl_records(train)
  if found then return false end
  Log.info("Delivery " .. delivery.id .. ": train " .. train.id .. " has no UTL stop left in its schedule ("
    .. schedule_text .. "), is at " .. Log.stop_name(train.station) .. " – the delivery is canceled.")
  Deliveries.cancel(delivery, "schedule-lost")
  if train.valid and not storage.trains.service[train.id] then
    local stop = train.station
    if stop and stop.valid then Depot.scan_stop(stop) end
  end
  return true
end

--- State change of a delivery train: reset the clock.
function Stuck.progress(delivery)
  delivery.progress = game.tick
  delivery.stuck = nil
end

--- Heartbeat task: check some deliveries (round-robin). Along the way (always, even with the warning off):
--- abort deliveries whose train disappeared without a rebuild event (surface deleted, script
--- `destroy`) – otherwise their reservations would stay forever.
function Stuck.check()
  local minutes = storage.cfg.stuck_minutes or 0
  local limit = minutes > 0 and minutes * 3600 or nil
  local deliveries = storage.deliveries
  local active = deliveries.active
  local id = deliveries.stuck_cursor
  if id and not active[id] then id = nil end
  for _ = 1, BUDGET do
    id = next(active, id)
    if not id then break end
    local delivery = active[id]
    local train = delivery.train
    -- deliveries from older saves have no clock yet: count from now on
    if not delivery.progress then delivery.progress = game.tick end
    if not (train and train.valid) then
      if not Rekey.protected(delivery.train_id) then Deliveries.cancel(delivery, "rebuilt") end
    elseif not train.manual_mode and not Held.is(train.id) and game.tick - delivery.progress >= ORPHAN_TICKS
      and not Rekey.protected(delivery.train_id) and cancel_if_orphan(delivery, train) then
      -- aborted, the delivery is gone
    elseif limit and not Held.is(train.id) and WAITING[train.state] and game.tick - delivery.progress >= limit then
      delivery.stuck = true
      local loading = delivery.state == "to_provider" or delivery.state == "loading"
      Alerts.raise("train", "stuck", train.front_stock, { "utl-alert.stuck", Alerts.train_name(train),
        math.floor((game.tick - delivery.progress) / 3600), (loading and delivery.from or delivery.to) or "?" },
        "stuck:" .. id)
    end
  end
  deliveries.stuck_cursor = id
end

--- Minutes without progress if the train counts as stuck, otherwise nil (for the manager).
function Stuck.minutes(delivery)
  if not (delivery.stuck and delivery.progress) then return nil end
  return math.floor((game.tick - delivery.progress) / 3600)
end

return Stuck
