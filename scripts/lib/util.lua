--- Small helpers: keys for items/fluids including quality.
--- Key format: "<type>|<name>|<quality>", e.g. "item|iron-plate|normal".
local Util = {}

-- Cache only in the Lua state (derived deterministically from the inputs, no storage needed).
local key_cache = { item = {}, fluid = {} }

--- Returns the key for a SignalID or nil for other signal types.
function Util.signal_key(signal_id)
  local kind = signal_id.type or "item"
  local by_name = key_cache[kind]
  if not by_name then return nil end -- virtual signals etc. are not cargo
  local name = signal_id.name
  if not name then return nil end
  local quality = signal_id.quality or "normal"
  local by_quality = by_name[name]
  if not by_quality then
    by_quality = {}
    by_name[name] = by_quality
  end
  local key = by_quality[quality]
  if not key then
    key = kind .. "|" .. name .. "|" .. quality
    by_quality[quality] = key
  end
  return key
end

--- Splits a key back into type, name and quality.
function Util.split_key(key)
  return key:match("^([^|]+)|(.+)|([^|]+)$")
end

--- Sprite path for a key.
function Util.sprite_for_key(key)
  local kind, name = Util.split_key(key)
  return kind .. "/" .. name
end

local stack_cache = {}

--- Stack size of an item for a key, nil for fluids.
function Util.stack_size(key)
  local cached = stack_cache[key]
  if cached ~= nil then return cached or nil end
  local kind, name = Util.split_key(key)
  local proto = kind == "item" and prototypes.item[name]
  local size = proto and proto.stack_size or false
  stack_cache[key] = size
  return size or nil
end

local fuel_filters = nil
local fuel_categories = nil

--- Fuel categories of all locomotive prototypes as a set (empty if there are only electric locomotives).
local function locomotive_categories()
  if fuel_categories then return fuel_categories end
  fuel_categories = {}
  for _, proto in pairs(prototypes.get_entity_filtered({ { filter = "type", type = "locomotive" } })) do
    local burner = proto.burner_prototype
    for category in pairs(burner and burner.fuel_categories or {}) do fuel_categories[category] = true end
  end
  return fuel_categories
end

local fuel_cache = {}

--- Is the item a fuel that locomotives burn? (Same selection as `locomotive_fuel_filters`.)
function Util.is_locomotive_fuel(key)
  local cached = fuel_cache[key]
  if cached ~= nil then return cached end
  local kind, name = Util.split_key(key)
  local proto = kind == "item" and prototypes.item[name]
  local categories = locomotive_categories()
  local fits = false
  if proto and proto.fuel_value > 0 then
    fits = next(categories) == nil
    for _, category in pairs(proto.fuel_categories or {}) do fits = fits or categories[category] == true end
  end
  fuel_cache[key] = fits
  return fits
end

--- Selection filter "fuel that locomotives burn" (fuel station): fuel categories of all
--- locomotive prototypes (vanilla: chemical) – uranium fuel cells or fusion fuel do not fit into
--- vehicles. Without categories (electric locomotives only) everything with a fuel value.
function Util.locomotive_fuel_filters()
  if fuel_filters then return fuel_filters end
  local categories = locomotive_categories()
  local list = {}
  for category in pairs(categories) do
    list[#list + 1] = { filter = "fuel-category", ["fuel-category"] = category, mode = #list > 0 and "or" or nil }
  end
  table.sort(list, function(a, b) return a["fuel-category"] < b["fuel-category"] end)
  for i, f in ipairs(list) do f.mode = i > 1 and "or" or nil end
  if #list == 0 then list = { { filter = "fuel-value", comparison = ">", value = 0 } } end
  fuel_filters = list
  return list
end

--- Variables for expressions about an item: s or S = stack size (items only). nil without an item.
function Util.variables(key)
  local size = key and Util.stack_size(key)
  if not size then return nil end
  return { s = size, S = size }
end

--- Largest and smallest signal value (int32): numbers that end up in combinators must not be beyond these –
--- otherwise Factorio stops with an error (reported case: minimum train length 5555555555).
Util.SIGNAL_MAX = 2147483647
Util.SIGNAL_MIN = -2147483648

--- Limit a number to the range of a signal.
function Util.clamp_signal(value)
  if value > Util.SIGNAL_MAX then return Util.SIGNAL_MAX end
  if value < Util.SIGNAL_MIN then return Util.SIGNAL_MIN end
  return value
end

-- Suffixes as in Factorio's number fields, as a power of ten
local SI_EXPONENT = { k = "e3", K = "e3", m = "e6", M = "e6", g = "e9", G = "e9" }

--- "16k" → "16000", "1.5M" → "1500000", also inside expressions ("2*16k") –
--- helpers.evaluate_expression does not know the suffixes. Only directly after a decimal number; names,
--- hex numbers and exponent notation ("1e3k") stay unchanged (and therefore invalid).
local function expand_suffixes(text)
  return (string.gsub(text, "()([%w_%.]+)", function(position, token)
    local number, suffix = token:match("^(%d*%.?%d*)([kKmMgG])$")
    if not number or text:sub(1, position - 1):match("[%d%.][eE][+-]$") then return nil end
    -- via the exponent instead of `* 1000`: otherwise "1.001k" would give 1000.9999999999999
    local value = tonumber(number .. SI_EXPONENT[suffix])
    return value and (string.format("%.17g", value):gsub("e%+", "e")) or nil
  end))
end

--- Number from a text field: plain number or an expression such as "100*2", "8000/4",
--- "(1+2)*3" (via helpers.evaluate_expression); with `variables` also "2*s" (stack size, see
--- Util.variables) and the suffixes k, M, G ("16k" = 16000). nil if invalid or incomplete; numbers that are too large are limited to the signal range.
function Util.parse_number(text, variables)
  text = expand_suffixes(text)
  local value = tonumber(text)
  if not value then
    -- an empty table without variables: with nil the function aborts
    local ok, result = pcall(helpers.evaluate_expression, text, variables or {})
    value = ok and result or nil
  end
  if value and value == value and value ~= math.huge and value ~= -math.huge then return Util.clamp_signal(value) end
  return nil
end

--- Integer from a text field: empty = 0, invalid = `fallback` (the previous value),
--- decimals are dropped; negative only with `negative`. `variables` as in parse_number.
function Util.parse_integer(text, fallback, negative, variables)
  if text:match("^%s*$") then return 0 end
  local value = Util.parse_number(text, variables)
  if not value then return fallback end
  value = math.floor(value + 1e-6) -- "0.29*100" is 28.999999999999996
  if value < 0 and not negative then return 0 end
  return value
end

--- Distance squared (saves the square root).
function Util.dist2(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return dx * dx + dy * dy
end

return Util
