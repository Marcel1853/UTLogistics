--- Kleine Helfer: Schlüssel für Items/Flüssigkeiten inkl. Qualität.
--- Schlüssel-Format: "<typ>|<name>|<qualität>", z. B. "item|iron-plate|normal".
local Util = {}

-- Cache nur im Lua-Zustand (deterministisch aus den Eingaben ableitbar, kein storage nötig).
local key_cache = { item = {}, fluid = {} }

--- Liefert den Schlüssel zu einer SignalID oder nil für andere Signaltypen.
function Util.signal_key(signal_id)
  local kind = signal_id.type or "item"
  local by_name = key_cache[kind]
  if not by_name then return nil end -- virtuelle Signale usw. sind keine Ware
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

--- Zerlegt einen Schlüssel wieder in Typ, Name und Qualität.
function Util.split_key(key)
  return key:match("^([^|]+)|(.+)|([^|]+)$")
end

--- Sprite-Pfad für einen Schlüssel.
function Util.sprite_for_key(key)
  local kind, name = Util.split_key(key)
  return kind .. "/" .. name
end

local stack_cache = {}

--- Stapelgröße eines Items zu einem Schlüssel, nil bei Flüssigkeiten.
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

--- Brennstoff-Kategorien aller Lok-Prototypen als Menge (leer, wenn es nur E-Loks gibt).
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

--- Ist die Ware Treibstoff, den Loks verbrennen? (Gleiche Auswahl wie `locomotive_fuel_filters`.)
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

--- Auswahl-Filter „Treibstoff, den Loks verbrennen“ (Tankstelle): Brennstoff-Kategorien aller
--- Lok-Prototypen (Vanilla: chemical) – Uran-Brennelemente oder Fusionsbrennstoff passen nicht in
--- Fahrzeuge. Ohne Kategorien (nur E-Loks) alles mit Brennwert.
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

--- Variablen für Rechenausdrücke zu einer Ware: s bzw. S = Stapelgröße (nur Items). nil ohne Ware.
function Util.variables(key)
  local size = key and Util.stack_size(key)
  if not size then return nil end
  return { s = size, S = size }
end

--- Größter und kleinster Signalwert (int32): Zahlen, die in Kombinatoren landen, dürfen nicht darüber liegen –
--- sonst bricht Factorio mit einem Fehler ab (Fehlermeldung hechang27, 01.11.2026: Mindest-Zuglänge 5555555555).
Util.SIGNAL_MAX = 2147483647
Util.SIGNAL_MIN = -2147483648

--- Zahl auf den Bereich eines Signals begrenzen.
function Util.clamp_signal(value)
  if value > Util.SIGNAL_MAX then return Util.SIGNAL_MAX end
  if value < Util.SIGNAL_MIN then return Util.SIGNAL_MIN end
  return value
end

-- Kürzel wie in Factorios Zahlenfeldern, als Zehnerpotenz
local SI_EXPONENT = { k = "e3", K = "e3", m = "e6", M = "e6", g = "e9", G = "e9" }

--- „16k“ → „16000“, „1.5M“ → „1500000“, auch innerhalb von Rechenausdrücken („2*16k“) –
--- helpers.evaluate_expression kennt die Kürzel nicht. Nur direkt hinter einer Dezimalzahl; Namen,
--- Hex-Zahlen und Exponentialschreibweise („1e3k“) bleiben unverändert (und damit ungültig).
local function expand_suffixes(text)
  return (string.gsub(text, "()([%w_%.]+)", function(position, token)
    local number, suffix = token:match("^(%d*%.?%d*)([kKmMgG])$")
    if not number or text:sub(1, position - 1):match("[%d%.][eE][+-]$") then return nil end
    -- über den Exponenten statt `* 1000`: sonst ergäbe „1.001k“ 1000.9999999999999
    local value = tonumber(number .. SI_EXPONENT[suffix])
    return value and (string.format("%.17g", value):gsub("e%+", "e")) or nil
  end))
end

--- Zahl aus einem Eingabefeld: normale Zahl oder Rechenausdruck wie „100*2“, „8000/4“,
--- „(1+2)*3“ (über helpers.evaluate_expression); mit `variables` auch „2*s“ (Stapelgröße, siehe
--- Util.variables) und die Kürzel k, M, G („16k“ = 16000). nil, wenn ungültig oder unvollständig; zu große Zahlen werden auf den Signalbereich begrenzt.
function Util.parse_number(text, variables)
  text = expand_suffixes(text)
  local value = tonumber(text)
  if not value then
    -- ohne Variablen eine leere Tabelle: mit nil bricht die Funktion ab
    local ok, result = pcall(helpers.evaluate_expression, text, variables or {})
    value = ok and result or nil
  end
  if value and value == value and value ~= math.huge and value ~= -math.huge then return Util.clamp_signal(value) end
  return nil
end

--- Ganzzahl aus einem Eingabefeld: leer = 0, ungültig = `fallback` (der bisherige Wert),
--- Nachkommastellen fallen weg; negativ nur mit `negative`. `variables` wie bei parse_number.
function Util.parse_integer(text, fallback, negative, variables)
  if text:match("^%s*$") then return 0 end
  local value = Util.parse_number(text, variables)
  if not value then return fallback end
  value = math.floor(value + 1e-6) -- „0.29*100“ ist 28.999999999999996
  if value < 0 and not negative then return 0 end
  return value
end

--- Abstand zum Quadrat (spart die Wurzel).
function Util.dist2(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return dx * dx + dy * dy
end

return Util
