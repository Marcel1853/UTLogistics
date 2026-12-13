# Model of the UTL train stop (Blender 5.x). Dimensions in Factorio tiles, measured on the vanilla
# train stop: height ≈ 4 tiles, mast ≈ 0.6 tiles wide, arm ≈ 2 tiles over the rail (west).
# Used by render_stop.py (render headless) and live_stop.py (look at it in an open Blender).
import bpy
import math
import random

from mathutils import Vector, Matrix

import rig
from materials import material as _mat

COLLECTION = "UTL-Haltestelle"


def build(seed=0, name=COLLECTION, arm_yaw=0.0):
    """Builds the model into the collection `name`. seed: random value for the cable routing – a different one
    per direction so that the cables are not the same everywhere.
    arm_yaw: turn the arm by that many degrees around the mast (counterclockwise) – like vanilla in east/west so that
    the arm is not only seen from the front."""
    rng = random.Random(seed)
    # remove the old version
    old = bpy.data.collections.get(name)
    if old:
        for o in list(old.objects):
            bpy.data.objects.remove(o, do_unlink=True)
    else:
        old = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(old)
    for o in list(bpy.data.objects):  # remains of the first version (without a collection)
        if o.type == "MESH" and o.users_collection and o.users_collection[0] == bpy.context.scene.collection \
                and not o.name.startswith(("Boden", "Vanilla", "Schattenfänger")):
            bpy.data.objects.remove(o, do_unlink=True)
    col = old

    STEEL = _mat("Stahl lackiert", (0.1441, 0.1221, 0.1119), 0.55, 0.6, rust=0.15)  # vanilla #595351…#989493
    DARK = _mat("Stahl dunkel", (0.0452, 0.0369, 0.0356), 0.55, 0.65, rust=0.1)  # vanilla #3c3635/#302725
    CONCRETE = _mat("Beton", (0.2159, 0.1981, 0.1912), 0.0, 0.92, rust=0.3)  # vanilla ground #807b79
    # neutral grey (no colour of its own) so that the station colour tints cleanly in the game – rule from Friday Facts #218
    TINT = _mat("Stationsfarbe (Maske)", (0.44, 0.44, 0.44), 0.3, 0.5, rust=0.2)
    ORANGE = _mat("Ocker", (0.2542, 0.1441, 0.0423), 0.2, 0.6, rust=0.35)  # muted instead of signal orange
    LAMP = _mat("Lampe", (0.9, 0.6, 0.1), 0.0, 0.2, emission=(1.0, 0.65, 0.15))  # yellow like vanilla
    # electrics: coloured cable sheaths (red/green like Factorio's signal wires, yellow for power), indicator lights
    # muted instead of garish: little saturation, dark and matt like dirty cable sheaths
    WIRE = [_mat("Kabel rot", (0.15, 0.045, 0.035), 0.05, 0.7), _mat("Kabel grün", (0.05, 0.1, 0.05), 0.05, 0.7),
            _mat("Kabel gelb", (0.2, 0.15, 0.05), 0.05, 0.7)]
    LED_G = _mat("Meldeleuchte grün", (0.1, 0.8, 0.15), 0.0, 0.3, emission=(0.2, 1.0, 0.25))
    LED_R = _mat("Meldeleuchte rot", (0.8, 0.1, 0.05), 0.0, 0.3, emission=(1.0, 0.15, 0.05))

    def link(o, material):
        for c in o.users_collection:
            c.objects.unlink(o)
        col.objects.link(o)
        o.data.materials.append(material)
        return o

    def box(name, size, loc, material, bevel=0.012):
        bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
        o = bpy.context.object
        o.name = name
        o.scale = size
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        if bevel:
            b = o.modifiers.new("Fase", "BEVEL")
            b.width = bevel
            b.segments = 2
            b.limit_method = "ANGLE"
        return link(o, material)

    def angle_iron(name, a, b, leg, material, twist=0.0):
        """L profile (angle steel) from a to b, leg length `leg`."""
        a, b = Vector(a), Vector(b)
        d = b - a
        t = leg * 0.22
        parts = []
        for off, size in (((leg / 2 - t / 2, 0), (leg, t)), ((0, leg / 2 - t / 2), (t, leg))):
            bpy.ops.mesh.primitive_cube_add(size=1)
            o = bpy.context.object
            o.scale = (size[0], size[1], d.length)
            bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
            for v in o.data.vertices:
                v.co.x += off[0] - leg / 2 + t
                v.co.y += off[1] - leg / 2 + t
            parts.append(o)
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        bpy.ops.object.join()
        o = bpy.context.object
        o.name = name
        o.rotation_mode = "QUATERNION"
        o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized()) @ \
            Matrix.Rotation(twist, 4, "Z").to_quaternion()
        o.location = (a + b) / 2
        bv = o.modifiers.new("Fase", "BEVEL")
        bv.width = t * 0.3
        bv.segments = 1
        return link(o, material)

    def bar(name, a, b, r, material):
        a, b = Vector(a), Vector(b)
        d = b - a
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=d.length, location=(a + b) / 2, vertices=10)
        o = bpy.context.object
        o.name = name
        o.rotation_mode = "QUATERNION"
        o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
        bpy.ops.object.shade_smooth()
        return link(o, material)

    def cable(name, points, r, material):
        """Curved cable: smooth curve through the points (Bezier with automatic handles), as a mesh."""
        cu = bpy.data.curves.new(name, "CURVE")
        cu.dimensions = "3D"
        cu.resolution_u = 10
        cu.bevel_depth = r
        cu.bevel_resolution = 2
        cu.use_fill_caps = True
        sp = cu.splines.new("BEZIER")
        sp.bezier_points.add(len(points) - 1)
        for bp, p in zip(sp.bezier_points, points):
            bp.co = Vector(p)
            bp.handle_left_type = bp.handle_right_type = "AUTO"
        tmp = bpy.data.objects.new(name, cu)
        bpy.context.scene.collection.objects.link(tmp)
        depsgraph = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(tmp.evaluated_get(depsgraph))
        bpy.data.objects.remove(tmp, do_unlink=True)
        bpy.data.curves.remove(cu)
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        for poly in me.polygons:
            poly.use_smooth = True
        return link(o, material)

    def braid(name, path, r, materials, spread=0.032, turns=2.2):
        """Several strands wound around each other (braided) along a curved path; turns: windings per
        tile. The strands stay above the ground."""
        pts = rig.smooth(path, 10)
        dist = [0.0]
        for a, b in zip(pts, pts[1:]):
            dist.append(dist[-1] + (b - a).length)
        for k, material in enumerate(materials):
            out = []
            for i, p in enumerate(pts):
                t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
                n = t.cross(Vector((0, 0, 1)))
                n = n.normalized() if n.length > 1e-4 else Vector((1, 0, 0))
                up = n.cross(t)
                th = 2 * math.pi * (k / len(materials) + dist[i] * turns)
                q = p + n * (math.cos(th) * spread) + up * (math.sin(th) * spread)
                q.z = max(q.z, r)
                out.append(q)
            cable(f"{name}{k}", out, r, material)

    def cyl(name, r, h, loc, material, rot=(0, 0, 0), verts=24):
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, location=loc, rotation=rot, vertices=verts)
        o = bpy.context.object
        o.name = name
        bpy.ops.object.shade_smooth()
        return link(o, material)

    # ---- Dimensions (measured on vanilla, tiles) ----
    MX, MY = 0.55, 0.5         # centre of the mast (right in the 2×2 tile area, rail on the left/west); render_stop.py moves the model
                               # back by OFFSET so that the mast is in the middle of the selection box
    W = 0.2                    # half the mast width (narrow lattice tower like vanilla)
    H = 3.5                    # mast height up to the arm
    ARM = 2.5                  # arm to the west
    RISE = 0.0                 # arm horizontal (rising looked as if it was bent upwards)

    # ---- Foot: concrete base, bracket and slanted supports ----
    box("Sockel", (1.3, 1.3, 0.18), (MX, MY, 0.09), CONCRETE, bevel=0.035)
    box("Fußkonsole", (0.62, 0.62, 0.12), (MX, MY, 0.22), DARK, bevel=0.02)
    for i, (sx, sy) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        # support from the mast (at height 1.1) slanted outwards onto the base
        angle_iron(f"Stütze{i}", (MX + sx * 0.5, MY + sy * 0.5, 0.2), (MX + sx * W, MY + sy * W, 1.15), 0.06, STEEL)
        box(f"Stützenfuß{i}", (0.18, 0.18, 0.05), (MX + sx * 0.5, MY + sy * 0.5, 0.205), DARK, bevel=0.01)
        for bx, by in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            cyl(f"Anker{i}_{bx}{by}", 0.018, 0.05, (MX + sx * 0.5 + bx * 0.055, MY + sy * 0.5 + by * 0.055, 0.24),
                DARK, verts=6)

    # ---- Lattice mast ----
    corners = [(MX - W, MY - W), (MX + W, MY - W), (MX + W, MY + W), (MX - W, MY + W)]
    twists = [0, math.pi / 2, math.pi, -math.pi / 2]
    for i, (x, y) in enumerate(corners):
        angle_iron(f"Eckstiel{i}", (x, y, 0.28), (x, y, H + 0.1), 0.065, STEEL, twists[i])
    n = 8
    zs = [0.28 + k * (H - 0.28) / n for k in range(n + 1)]
    for k in range(n):
        for i in range(4):
            (x0, y0), (x1, y1) = corners[i], corners[(i + 1) % 4]
            bar(f"Riegel{k}_{i}", (x0, y0, zs[k + 1]), (x1, y1, zs[k + 1]), 0.016, STEEL)
            a, b = ((x0, y0, zs[k]), (x1, y1, zs[k + 1])) if k % 2 == 0 else ((x1, y1, zs[k]), (x0, y0, zs[k + 1]))
            bar(f"Diagonale{k}_{i}", a, b, 0.012, DARK)

    # ---- Mast head ----
    box("Kopfplatte", (0.56, 0.56, 0.08), (MX, MY, H + 0.14), DARK)
    box("Kopf", (0.48, 0.5, 0.36), (MX + 0.02, MY, H + 0.36), TINT, bevel=0.03)

    # ---- Arm: box girder in the station colour, slightly rising ----
    import mathutils
    xs, xe = MX - W, MX - W - ARM
    z0 = H + 0.3
    mid = Vector(((xs + xe) / 2, MY, z0 + RISE / 2))
    length = math.hypot(ARM, RISE)
    tilt = math.atan2(RISE, ARM)
    def arm_part(name, size, offset, material, bevel=0.015):
        # offset along the arm (x positive to the west), sideways (y), height (z)
        o = box(name, size, (0, 0, 0), material, bevel=bevel)
        local = Vector((-offset[0], offset[1], offset[2]))
        rot = Matrix.Rotation(tilt, 4, "Y")  # positive: the tip (west) is higher
        o.matrix_world = Matrix.Translation(mid + rot @ local) @ rot
        return o
    arm_part("Ausleger-Unterplatte", (length, 0.3, 0.05), (0, 0, -0.14), TINT)
    arm_part("Ausleger-Oberplatte", (length * 0.92, 0.3, 0.05), (-length * 0.04, 0, 0.14), TINT)
    for side in (-1, 1):
        # side wall with cut-outs (several panels instead of one continuous plate)
        seg = 6
        for k in range(seg):
            off = -length / 2 + (k + 0.5) * length / seg
            arm_part(f"Seitenfeld{side}_{k}", (length / seg - 0.06, 0.03, 0.24), (off, side * 0.15, 0), TINT)
        arm_part(f"Randleiste{side}", (length, 0.035, 0.04), (0, side * 0.16, -0.12), DARK)
    arm_part("Spitzenkasten", (0.34, 0.4, 0.38), (length / 2 + 0.05, 0, 0.0), TINT, bevel=0.03)

    # curved strut from the mast to the underside of the arm (like vanilla)
    p0 = Vector((MX - W, MY, H - 0.9))
    p1 = Vector((MX - W - 0.25, MY, H - 0.45))
    p2 = Vector((MX - W - 0.75, MY, z0 - 0.15 + RISE * 0.75 / ARM))
    for k in range(6):
        t0, t1 = k / 6, (k + 1) / 6
        q = lambda t: (1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t * t * p2
        bar(f"Strebe{k}", q(t0), q(t1), 0.05, STEEL)
    # tie rods from the crosshead on the mast tip to lugs on the top of the arm – both ends
    # are visibly attached (they used to hang in the air)
    def on_arm(offset, side, up):
        """World point on the arm: offset along it (west positive), sideways, height above the centre line."""
        return mid + Matrix.Rotation(tilt, 4, "Y") @ Vector((-offset, side, up))
    bar("Mastspitze", (MX, MY, H + 0.5), (MX, MY, H + 1.0), 0.035, STEEL)
    box("Querhaupt", (0.14, 0.34, 0.09), (MX, MY, H + 0.97), DARK, bevel=0.015)
    oa = length / 2 - 0.45  # attachment point of the tie rods, 0.45 tiles before the tip
    # anchor plate across the whole top plate with the lugs on it – all at the slope of the arm
    arm_part("Ankerplatte", (0.22, 0.3, 0.025), (oa, 0, 0.177), DARK, bevel=0.006)
    for k, side in enumerate((-0.12, 0.12)):
        box(f"Lasche oben{k}", (0.08, 0.035, 0.12), (MX - 0.04, MY + side, H + 0.95), DARK, bevel=0.008)
        arm_part(f"Lasche Ausleger{k}", (0.12, 0.035, 0.11), (oa, side, 0.24), DARK, bevel=0.008)
        a = Vector((MX - 0.06, MY + side, H + 0.94))
        b = on_arm(oa, side, 0.26)
        bar(f"Zugstange{k}", a, b, 0.016, DARK)
        d = b - a
        cyl(f"Spannschloss{k}", 0.026, 0.16, (a + b) / 2, STEEL, rot=(0, math.atan2(d.x, d.z), 0), verts=8)
    # rows of rivets on both side walls
    for side in (-1, 1):
        for k in range(14):
            off = -length / 2 + 0.1 + k * (length - 0.2) / 13
            for z in (0.09, -0.09):
                arm_part(f"Niete{side}_{k}_{z}", (0.03, 0.02, 0.03), (off, side * 0.168, z), DARK, bevel=0.006)

    # ---- Signal lamps below the tip of the arm (two, like vanilla) ----
    lx = xe + 0.05
    lz = on_arm(length / 2 + 0.05, 0, -0.19).z - 0.15  # the bracket hangs directly below the box at the tip
    box("Lampenträger", (0.3, 0.14, 0.34), (lx, MY - 0.02, lz), DARK, bevel=0.02)
    for k, dz in enumerate((0.08, -0.08)):
        cyl(f"Lampenschirm{k}", 0.065, 0.06, (lx, MY - 0.11, lz + dz + 0.01), DARK, rot=(math.pi / 2, 0, 0))
        cyl(f"Lampe{k}", 0.05, 0.02, (lx, MY - 0.14, lz + dz), LAMP, rot=(math.pi / 2, 0, 0))

    # ---- Control box at the foot of the mast (completely on the base) ----
    box("Schaltkasten", (0.4, 0.3, 0.55), (MX - 0.05, MY - 0.45, 0.455), STEEL, bevel=0.03)
    box("Kastendach", (0.46, 0.36, 0.04), (MX - 0.05, MY - 0.45, 0.75), DARK)
    box("Kastentür", (0.32, 0.02, 0.44), (MX - 0.05, MY - 0.61, 0.455), DARK, bevel=0.008)

    # ---- Cable bundle from the control box into the cable duct (continues under a cover, to the vanilla parts at the rail) ----
    # laid like a real one: out of the box in an arc downwards, braided; the curve comes from seed, different per direction
    swing = rng.uniform(-0.22, 0.22)
    braid("Kabel", [(MX - 0.25, MY - 0.45, 0.3), (MX - 0.38, MY - 0.58, 0.12), (MX - 0.55, MY - 0.74, 0.055),
                    (MX - 0.78 + swing * 0.3, MY - 0.66, 0.05), (MX - 0.85, MY - 0.48, 0.035),
                    (MX - 0.85, MY - 0.3, 0.0)], 0.02, WIRE)
    # cable duct along the rail: continuous concrete channel, sunk in, with covers on top
    box("Kabelrinne", (0.22, 1.7, 0.05), (MX - 0.85, MY, 0.015), CONCRETE, bevel=0.01)
    for k in range(5):
        box(f"Kanaldeckel{k}", (0.18, 0.31, 0.02), (MX - 0.85, MY + 0.7 - k * 0.35, 0.045), CONCRETE, bevel=0.008)

    # ---- Control cabinet on the east side of the base: controls stop and signal, hence with indicator lights ----
    sx, sy = MX + 0.47, MY + 0.02
    box("Steuerschrank", (0.2, 0.42, 0.62), (sx, sy, 0.49), STEEL, bevel=0.02)
    box("Steuerschrankdach", (0.24, 0.46, 0.03), (sx, sy, 0.815), DARK, bevel=0.006)
    # terminals for the signal wires in the game (tips = connection points, render_stop.py)
    CERAMIC = _mat("Isolator", (0.55, 0.55, 0.52), 0.0, 0.3)
    for label, dy, material in (("Anschluss rot", -0.11, WIRE[0]), ("Anschluss grün", 0.11, WIRE[1])):
        for k in range(3):
            cyl(f"{label} Isolator{k}", 0.03 - k * 0.004, 0.032, (sx, sy + dy, 0.845 + k * 0.04), CERAMIC, verts=12)
        cyl(label, 0.027, 0.035, (sx, sy + dy, 0.98), material, verts=12)
    box("Steuerschranktür", (0.015, 0.36, 0.52), (sx + 0.105, sy, 0.48), DARK, bevel=0.004)
    for k in range(4):  # ventilation slots at the front
        box(f"Lüftung{k}", (0.14, 0.012, 0.018), (sx, sy - 0.215, 0.62 + k * 0.04), DARK, bevel=0.002)
    for k, led in enumerate((LED_G, LED_G, LED_R)):
        cyl(f"Meldeleuchte{k}", 0.02, 0.012, (sx - 0.05 + k * 0.05, sy - 0.216, 0.4), led, rot=(math.pi / 2, 0, 0),
            verts=10)
    for k in range(3):  # cable bundle control cabinet → control box, flat across the base
        dz = 0.2 + k * 0.025
        cable(f"Steuerkabel{k}", [(sx - 0.09, sy - 0.12, dz + 0.05), (sx - 0.12, sy - 0.2, 0.2),
                                  (MX + 0.28, MY - 0.33 + k * 0.03, 0.195), (MX + 0.16, MY - 0.4 + k * 0.03, dz)],
              0.012, WIRE[k])

    # ---- Cables up the mast and below the arm to the lamps, with clamps ----
    cx, cy = MX - W - 0.05, MY - W - 0.05
    # tight at the clamps on the mast, sagging between the holders below the arm, at the end in an arc
    # into the lamp bracket
    def sag(a, b, depth):
        return (a + b) / 2 - Vector((0, 0, depth))
    a0, a1 = on_arm(-length / 2 + 0.1, -0.1, -0.2), on_arm(0, -0.1, -0.2)
    a2 = on_arm(length / 2 - 0.25, -0.1, -0.2)
    route = [Vector((MX - 0.2, MY - 0.42, 0.77)), Vector((MX - 0.3, MY - 0.38, 0.9)), Vector((cx, cy, 1.1)),
             Vector((cx, cy, 2.5)), Vector((cx, cy, H - 0.1)), Vector((cx - 0.08, cy, H + 0.05)), a0,
             sag(a0, a1, 0.09), a1, sag(a1, a2, 0.09), a2, Vector((lx + 0.2, MY - 0.08, lz + 0.05)),
             Vector((lx + 0.1, MY - 0.06, lz + 0.17))]
    for k, (dx, w) in enumerate(((-0.02, WIRE[0]), (0.02, WIRE[2]))):
        cable(f"Lampenkabel{k}", [p + Vector((dx, 0, 0)) for p in route], 0.012, w)
    for k, p in enumerate((a0, a1, a2)):  # cable holders below the arm
        box(f"Kabelhalter{k}", (0.05, 0.05, 0.06), p + Vector((0, 0, 0.03)), DARK, bevel=0.005)
    for k in range(6):
        box(f"Schelle{k}", (0.09, 0.05, 0.03), (cx, cy, 1.2 + k * 0.45), DARK, bevel=0.005)
    # junction box at half the mast height, the lamp cable runs through it
    box("Abzweigkasten", (0.16, 0.08, 0.2), (cx, cy - 0.03, 1.9), STEEL, bevel=0.012)
    cyl("Abzweigleuchte", 0.016, 0.01, (cx, cy - 0.075, 1.96), LED_G, rot=(math.pi / 2, 0, 0), verts=10)

    if arm_yaw:
        # turn the arm including strut, tie rods, lamps and lamp cable around the mast axis; the mast itself stays
        mast = ("Eckstiel", "Riegel", "Diagonale", "Stütze", "Schelle", "Abzweig")
        turn = Matrix.Translation((MX, MY, 0)) @ Matrix.Rotation(math.radians(arm_yaw), 4, "Z") \
            @ Matrix.Translation((-MX, -MY, 0))
        for o in col.objects:
            low = min((o.matrix_world @ Vector(c)).z for c in o.bound_box)
            if o.name.startswith(("Strebe", "Lampenkabel", "Kabelhalter")) or (low > 2.4 and not o.name.startswith(mast)):
                o.matrix_world = turn @ o.matrix_world
    return col
