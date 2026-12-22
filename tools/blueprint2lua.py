#!/usr/bin/env python3
"""Convert a blueprint (text file) into a Lua table for the scenario.

Usage: tools/blueprint2lua.py <blueprint.txt> <target.lua>
(scenarios/UTL-Beispiele/rundkurs.lua was made this way)
Positions stay as they are in the blueprint (corner of the block = 0/0).
Order: first supports and ramps, then the elevated rails, everything else after that –
elevated rails need their support before they can be placed.
"""
import base64, json, sys, zlib

CODE = {
    "straight-rail": "S", "curved-rail-a": "A", "curved-rail-b": "B", "half-diagonal-rail": "H",
    "rail-signal": "G", "rail-chain-signal": "K", "big-electric-pole": "P", "radar": "R",
    "rail-support": "U", "rail-ramp": "M", "elevated-straight-rail": "E",
    "elevated-curved-rail-a": "EA", "elevated-curved-rail-b": "EB",
    "elevated-half-diagonal-rail": "EH", "utl-train-stop": "T",
    "train-stop": "V", "utl-station-combinator": "C",
}
ORDER = {"U": 0, "M": 1, "E": 2, "EA": 2, "EB": 2, "EH": 2}


def number(value):
    text = ("%g" % value)
    return "0" if text == "-0" else text


def main(src, dst):
    data = json.loads(zlib.decompress(base64.b64decode(open(src).read().strip()[1:])))
    bp = data["blueprint"]
    rows = []
    for e in bp["entities"]:
        code = CODE.get(e["name"])
        if code is None:
            raise SystemExit("unbekannt: " + e["name"])
        p = e["position"]
        layer = 1 if e.get("rail_layer") == "elevated" else 0
        rows.append((ORDER.get(code, 3), code, p["x"], p["y"], e.get("direction", 0), layer))
    rows.sort(key=lambda r: (r[0], r[3], r[2]))
    out = ['-- %s from a blueprint (%s).' % (bp.get("label", "Blueprint"), src),
           '-- Positions relative to the corner of the block; supports and ramps first, then the elevated rails.',
           '-- { name, x, y, direction, 1 = belongs to the elevated rail }', 'return {']
    line = []
    for _, code, x, y, d, layer in rows:
        line.append('{"%s",%s,%s,%d%s}' % (code, number(x), number(y), d, ",1" if layer else ""))
        if len(line) == 8:
            out.append("  " + ", ".join(line) + ",")
            line = []
    if line:
        out.append("  " + ", ".join(line) + ",")
    out.append("}")
    open(dst, "w").write("\n".join(out) + "\n")
    print("%d Objekte -> %s" % (len(rows), dst))


main(sys.argv[1], sys.argv[2])
