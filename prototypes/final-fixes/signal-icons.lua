-- Use icons of other mods for UTL signals (interface "utl-signal-icons",
-- see prototypes/signals/virtual-signals.lua). Invalid entries are skipped with a note in the log
-- so that a faulty mod does not prevent UTL from loading.
local block = data.raw["mod-data"] and data.raw["mod-data"]["utl-signal-icons"]
if not block then return end

local function valid(icons)
  if type(icons) ~= "table" or #icons == 0 then return false end
  for _, layer in ipairs(icons) do
    if type(layer) ~= "table" or type(layer.icon) ~= "string" then return false end
  end
  return true
end

-- Own icons per style: { classic = icons, flat = icons } – the one matching the startup setting
-- "Signal style" applies; if it is missing, the icon of UTL stays. A simple list applies to both.
local style = settings.startup["utl-signal-style"].value == "flat" and "flat" or "classic"
local function for_style(entry)
  if type(entry) == "table" and (entry.classic or entry.flat) then return entry[style], true end
  return entry, false
end

local applied = 0
for name, entry in pairs(block.data or {}) do
  local icons, per_style = for_style(entry)
  local signal = data.raw["virtual-signal"][name]
  if not (type(name) == "string" and name:sub(1, 4) == "utl-" and signal) then
    log('UTL: signal icon for unknown signal "' .. tostring(name) .. '" skipped')
  elseif per_style and icons == nil then
    -- only given for the other style: UTL's icon stays
  elseif not valid(icons) then
    log('UTL: signal icon for "' .. name .. '" invalid (expected a list of { icon = …, icon_size = … }), skipped')
  else
    signal.icons = icons
    signal.icon = nil
    applied = applied + 1
  end
end
if applied > 0 then log("UTL: " .. applied .. " signal icons taken over from other mods") end
