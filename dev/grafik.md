# Grafik

Wie die Bilder von UTL entstehen. Die Werkzeuge liegen in [`tools/grafik/`](../tools/grafik).

**Wichtig:** Bilder aus dem Spiel gehören Wube Software. Sie dienen nur als Vorlage beim Anschauen und kommen weder ins
Repo noch in den Mod. Vorhandene Spielbilder bindet UTL per Verweis (`__base__/…`) ein. Alles Neue muss eigenständig sein.

## Haltestelle und Ausgaben (Blender)

Die Modelle entstehen per Skript in Blender 5, es gibt keine Modelldatei im Repo. Danach macht ein Python-Skript mit Pillow
die Spielbilder daraus.

```
blender -b --factory-startup --python tools/grafik/render_stop.py -- <render_ordner>
python3 tools/grafik/sprites.py <render_ordner> <ziel_ordner> utl-train-stop

blender -b --factory-startup --python tools/grafik/render_output.py -- <render_ordner> station
python3 tools/grafik/sprites.py <render_ordner> <ziel_ordner> utl-station-output
```

| Datei | Aufgabe |
|---|---|
| `utl_stop_model.py`, `utl_output_model.py` | Modelle, Maße in Factorio-Feldern |
| `materials.py` | Metall, Lack, Rost |
| `rig.py` | Kamera, Licht, Schatten; Durchgänge Farbe, Maske, Schatten, obere Ebene |
| `sprites.py` | schneidet zu, schreibt PNG, Lua-Tabelle und eine Vorschau |
| `live_stop.py` | Modell im offenen Blender ansehen, bevor gerendert wird |
| `signals.py` | zeichnet die flachen Signal-Symbole, ohne Blender |
| `readme_preview.py` | Vorschaubild aus den fertigen Spielbildern |

Zum Ausprobieren reichen eine Richtung und wenige Samples: `--nur north --samples 16`.

## Regeln für Sprites

- Kamera schräg von oben, orthografisch. Kanten liegen parallel zum Bildrand, keine Rauten-Ansicht.
- 64 Bildpunkte je Feld, im Spiel mit `scale = 0.5`.
- Licht von oben links, Schatten nach rechts, der Schatten als eigenes Bild.
- Alle vier Richtungen sind dasselbe Modell, nur gedreht.
- Was die Stationsfarbe bekommt, ist neutral grau und liegt zusätzlich in der Maske.
- Meist blankes, dunkles Metall. Farbe nur auf wenigen Flächen und gedämpft, höchstens ein bis zwei kleine Lichter.
- Teile über dem Gleis gehören in die obere Ebene, sonst fahren Züge darüber statt darunter.

## Regeln für Symbole

- Signale: flache hellgraue Form, dicke fast schwarze Kontur, höchstens zwei Elemente, lesbar bei 16 Bildpunkten.
- Größen 64, 32, 16 und 8 nebeneinander in einem Bild (120 × 64, `mipmap_count = 4`).
- Unten rechts Platz für das Zusatzzeichen lassen. Das kommt in Lua als Spielsignal dazu.
- Jedes Symbol neben einem Symbol aus dem Spiel prüfen, bei 64 und bei 32 Bildpunkten.

## Entwürfe mit einer Bild-KI

Für Ideen gut, für fertige Spielbilder meist nicht. Was sich bewährt hat:

- Ein Objekt je Bild. Keine Übersichten, kein Text im Bild.
- Einfarbiger Hintergrund `#808080`, sonst lässt sich das Objekt nicht freistellen.
- Die Form beschreiben, nicht das Thema. „Haltestelle“ ergibt sonst einen Bahnsteig mit Dach.
- Nur die Nordansicht erzeugen.
- Passt ein Bild nicht, neu anfordern statt nachbessern.
