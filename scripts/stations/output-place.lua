--- Wo die Auftrags-/Depot-Ausgabe neben der Haltestelle steht (Stationswert `output_place`, GitHub #23):
---   1 = neben der Haltestelle, vom Gleis weg (3. Feld vom Gleis; Standard, wie schon immer),
---   2 = hinter der Haltestelle, 2. Feld vom Gleis,
---   3 = hinter der Haltestelle, direkt am Gleis.
--- Mit 2 und 3 bleibt der Bahnsteig zwei Felder breit. „Hinter“ heißt: entgegen der Fahrtrichtung.
local C = require("scripts.core.constants")

local Place = {}

-- Richtung der Haltestelle → Vektor vom Gleis weg und Vektor nach hinten
local AWAY = {
  [defines.direction.north] = { 1, 0 }, [defines.direction.east] = { 0, 1 },
  [defines.direction.south] = { -1, 0 }, [defines.direction.west] = { 0, -1 },
}
local BACK = {
  [defines.direction.north] = { 0, 1 }, [defines.direction.east] = { -1, 0 },
  [defines.direction.south] = { 0, -1 }, [defines.direction.west] = { 1, 0 },
}

--- Punkt `away` Felder vom Gleis weg und `back` Felder nach hinten, von der Mitte der Haltestelle aus.
local function point(stop, away, back)
  local a, b = AWAY[stop.direction] or AWAY[defines.direction.north], BACK[stop.direction] or BACK[defines.direction.north]
  local p = stop.position
  return { x = p.x + a[1] * away + b[1] * back, y = p.y + a[2] * away + b[2] * back }
end

--- Plätze für die Wahl `place`, der beste zuerst. Standard: direkt an der Kante der Haltestelle (die ist 2 × 2
--- groß), also 1,5 Felder neben ihr. Ist dort ein Gleis im Weg, feldweise weiter nach außen und zur Not auf die
--- andere Seite.
function Place.spots(stop, place)
  if place == 2 then return { point(stop, 0.5, 1.5) } end
  if place == 3 then return { point(stop, -0.5, 1.5) } end
  return { point(stop, 1.5, 0), point(stop, 2.5, 0), point(stop, 3.5, 0), point(stop, -1.5, 0) }
end

function Place.area(position)
  return { { position.x - 0.6, position.y - 0.6 }, { position.x + 0.6, position.y + 0.6 } }
end

--- Ist der Platz hinter der Haltestelle frei (kein Greifarm, Signal, Mast, keine andere Ausgabe)? Die Ausgabe selbst
--- stößt nur an Gleise; gefragt wird deshalb, ob man dort einen gewöhnlichen Kombinator bauen könnte (`manual`: die Prüfart
--- `script` übersieht Kisten und Greifarme).
function Place.free(stop, position)
  local surface = stop.surface
  if surface.count_entities_filtered({ position = position, radius = 0.4, name = { C.station_output, C.depot_output } }) > 0 then
    return false
  end
  return surface.can_place_entity({ name = "constant-combinator", position = position, force = stop.force,
    build_check_type = defines.build_check_type.manual })
end

--- Wartet der Geist der Ausgabe am gewohnten Platz, obwohl `place` gewählt ist? So kommt eine Station aus der
--- Blaupause, deren Ausgabe beim Kopieren nicht nach hinten konnte. Dann erst den Geist nehmen (mit seinen Kabeln);
--- Place.move rückt die Ausgabe danach nach hinten.
function Place.ghost_waits(stop, place, name)
  local function ghosts(position)
    return stop.surface.count_entities_filtered({ area = Place.area(position), ghost_name = name })
  end
  return ghosts(Place.spots(stop, place)[1]) == 0 and ghosts(Place.spots(stop, 1)[1]) > 0
end

--- Vorhandene Ausgabe an den gewählten Platz rücken. Sie wird versetzt, nicht neu gebaut: so bleiben die Kabel dran.
--- Ist der Platz belegt, bleibt sie stehen (`station.output_blocked` → Hinweis im Stationsfenster).
--- Liefert false, wenn am neuen Platz ein Geist aus einer Blaupause wartet (samt Kabeln): dann baut der Aufrufer den.
function Place.move(station)
  local output, stop = station.output, station.stop
  local place = station.config.output_place or 1
  station.output_blocked = nil
  if not (output and output.valid and stop and stop.valid) or (station.output_place or 1) == place then return true end
  for _, position in ipairs(Place.spots(stop, place)) do
    if stop.surface.count_entities_filtered({ area = Place.area(position), ghost_name = output.name }) > 0 then return false end
    if (place == 1 or Place.free(stop, position)) and output.teleport(position, nil, false, false) then
      station.output_place = place
      return true
    end
  end
  station.output_blocked = true
  return true
end

return Place
