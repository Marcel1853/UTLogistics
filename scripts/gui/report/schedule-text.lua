--- Fahrplan eines Zugs als kurze englische Zeile für /utl-log: Halte mit Wartebedingungen, „>“ = aktueller Halt,
--- „*“ = temporärer Halt (z. B. von UTL).
local ScheduleText = {}

local MAX = 12

local function condition_text(c)
  local text = c.type
  if c.ticks then text = text .. " " .. c.ticks / 60 .. "s" end
  local inner = c.condition
  local signal = type(inner) == "table" and inner.first_signal
  if signal then
    text = ("%s %s%s %s %s"):format(text, signal.name or "?",
      signal.quality and signal.quality ~= "normal" and " (" .. tostring(signal.quality) .. ")" or "",
      inner.comparator or "", tostring(inner.constant or (inner.second_signal and inner.second_signal.name) or 0))
  end
  return text
end

function ScheduleText.build(train)
  local schedule = train.get_schedule()
  local records = schedule and schedule.get_records()
  if not records or #records == 0 then return "none" end
  local current = schedule.current
  local parts = {}
  for i, record in ipairs(records) do
    if i > MAX then
      parts[#parts + 1] = "... (" .. #records .. " stops)"
      break
    end
    local text = (i == current and "> " or "") .. (record.station or "rail waypoint") .. (record.temporary and "*" or "")
    local waits = {}
    for n, condition in ipairs(record.wait_conditions or {}) do
      waits[n] = (n > 1 and (condition.compare_type or "and") .. " " or "") .. condition_text(condition)
    end
    if #waits > 0 then text = text .. " [" .. table.concat(waits, " ") .. "]" end
    parts[#parts + 1] = text
  end
  return table.concat(parts, " | ")
end

return ScheduleText
