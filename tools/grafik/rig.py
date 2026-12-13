# Shared render setup for Factorio sprites (Blender 5.x, headless). Built from scratch after the ideas in
# vertexvaar/factorio-bulk-wagons (only looked at, no code taken over).
#
# Factorio draws from above at an angle: orthographic camera, about 50° above the ground, light from the top left,
# shadows fall to the right. 1 Blender unit = 1 tile; in the game 64 px per tile (scale 0.5).
#
# Passes per direction (all with a transparent background):
#   color  – the lit picture
#   mask   – white where the station colour goes in the game (material with "Stationsfarbe" in its name or
#            property utl_tint), otherwise empty
#   shadow – only the shadow the model casts on the ground
#   top    – white where high parts (arm, lamps) are visible at the front; sprites.py turns it into the
#            upper layer the game draws above trains (like top_animations of the vanilla train stop)
# The pictures are made twice as large and squashed in height; sprites.py converts them to game size.
import bpy
import json
import math
import os
import sys
from mathutils import Vector

TILE_PX = 64
SUPERSAMPLE = 2
ELEVATION = math.radians(50)
DIRECTIONS = ("north", "east", "south", "west")
PASSES = ("color", "mask", "shadow", "top")
SUN = (1.0, -0.05, -0.9)  # direction of the sunlight: flat from the left, long shadow to the right like vanilla
TOP_Z = 2.4  # parts that are completely above this height belong to the upper layer (above the trains)


def args():
    return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def reset(live=False):
    """Empty scene with Cycles, transparent background and neutral colour conversion.
    live: only clear the scene in an open Blender – factory settings would turn off add-ons (MCP) too."""
    if live:
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    try:
        scene.render.engine = "CYCLES"
    except TypeError as error:
        print("[RIG] Cycles fehlt:", error)
    scene.cycles.device = "CPU"
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    world = bpy.data.worlds.new("Welt")
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.6, 0.64, 0.72, 1)  # slightly cool sky light
    bg.inputs[1].default_value = 0.3
    scene.world = world
    return scene


def lights():
    """Sun from the top left (shadow to the right, slightly down) and weak back light without a shadow."""
    def sun(name, travel, energy, shadow):
        data = bpy.data.lights.new(name, "SUN")
        data.energy = energy
        data.angle = math.radians(2)
        data.use_shadow = shadow
        obj = bpy.data.objects.new(name, data)
        # The sun shines along its -Z axis: rotate it so that -Z points in the direction of the light
        obj.rotation_euler = Vector(travel).normalized().to_track_quat("-Z", "Y").to_euler()
        bpy.context.scene.collection.objects.link(obj)
    sun("Sonne", SUN, 4.0, True)
    sun("Gegenlicht", (-0.6, 0.8, -0.8), 0.5, False)


def camera(width, height, shift=0.0, shift_x=0.0):
    """Camera above the origin (ground). width/height: picture size in tiles, as later in the game;
    shift: centre of the picture that many tiles above the origin, shift_x: that many tiles to the right (shadows
    fall to the right)."""
    scene = bpy.context.scene
    data = bpy.data.cameras.new("Kamera")
    data.type = "ORTHO"
    data.ortho_scale = width
    data.sensor_fit = "HORIZONTAL"
    cam = bpy.data.objects.new("Kamera", data)
    look = Vector((0, math.cos(ELEVATION), -math.sin(ELEVATION)))
    up = Vector((0, math.sin(ELEVATION), math.cos(ELEVATION)))
    # ground depth appears squashed by sin(50°); sprites.py stretches it again, hence shift * sin
    cam.location = -look * 50 + up * (shift * math.sin(ELEVATION)) + Vector((shift_x, 0, 0))
    cam.rotation_euler = (math.pi / 2 - ELEVATION, 0, 0)
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.resolution_x = round(width * TILE_PX * SUPERSAMPLE)
    scene.render.resolution_y = round(height * math.sin(ELEVATION) * TILE_PX * SUPERSAMPLE)
    scene.render.resolution_percentage = 100
    scene["framing"] = (width, height, shift, shift_x)
    return cam


def shadow_catcher(size=30):
    bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, 0))
    plane = bpy.context.object
    plane.name = "Schattenfänger"
    plane.is_shadow_catcher = True
    # only for looking at it in an open Blender: ground as in Factorio (when rendering only the shadow counts)
    ground = bpy.data.materials.new("Boden (nur Vorschau)")
    ground.diffuse_color = (0.16, 0.13, 0.08, 1)
    ground.use_nodes = True
    bsdf = next(n for n in ground.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (0.16, 0.13, 0.08, 1)
    bsdf.inputs["Roughness"].default_value = 0.95
    plane.data.materials.append(ground)
    return plane


def pivot(objects):
    """Empty object at the origin on which the whole model is rotated for the directions."""
    root = bpy.data.objects.new("Drehpunkt", None)
    bpy.context.scene.collection.objects.link(root)
    for o in objects:
        if o.parent is None:
            o.parent = root
    return root


def _is_tint(material):
    return material is not None and (material.get("utl_tint") or "Stationsfarbe" in material.name)


def _pass_materials():
    white = bpy.data.materials.new("Maske weiß")
    white.use_nodes = True
    nt = white.node_tree
    nt.nodes.clear()
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (1, 1, 1, 1)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    hold = bpy.data.materials.new("Maske leer")
    hold.use_nodes = True
    nt = hold.node_tree
    nt.nodes.clear()
    ho = nt.nodes.new("ShaderNodeHoldout")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(ho.outputs[0], out.inputs["Surface"])
    return white, hold


def _is_top(obj):
    return min((obj.matrix_world @ Vector(c)).z for c in obj.bound_box) > TOP_Z


def render(out_dir, root, meshes, catcher, samples=96, directions=DIRECTIONS, passes=PASSES):
    """Renders all directions and passes to out_dir/<pass>_<direction>.png."""
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    w, h, shift, shift_x = scene["framing"]
    framing = {"width": w, "height": h, "shift": shift, "shift_x": shift_x, "supersample": SUPERSAMPLE, "elevation": math.degrees(ELEVATION),
               "sun": SUN}
    for d in directions:  # per direction, so that single directions can be rendered again
        with open(os.path.join(out_dir, f"framing_{d}.json"), "w") as f:
            json.dump(framing, f)
    white, hold = _pass_materials()
    original = {o.name: list(o.data.materials) for o in meshes}
    for d in directions:
        root.rotation_euler = (0, 0, -DIRECTIONS.index(d) * math.pi / 2)  # clockwise like Factorio
        for kind in passes:
            catcher.hide_render = kind != "shadow"
            for o in meshes:
                o.visible_camera = kind != "shadow"  # in the shadow pass the model only casts shadows
                mats = original[o.name]
                for i, m in enumerate(mats):
                    if kind == "mask":
                        o.data.materials[i] = white if _is_tint(m) else hold
                    elif kind == "top":
                        o.data.materials[i] = white if _is_top(o) else hold
                    else:
                        o.data.materials[i] = m
            mask = kind in ("mask", "top")
            scene.cycles.samples = 4 if mask else 64 if kind == "shadow" else samples
            scene.cycles.use_denoising = not mask
            scene.render.filepath = os.path.join(out_dir, f"{kind}_{d}.png")
            bpy.ops.render.render(write_still=True)
            print("[RIG] gerendert:", scene.render.filepath)
    for o in meshes:
        for i, m in enumerate(original[o.name]):
            o.data.materials[i] = m
        o.visible_camera = True


def smooth(points, steps=10):
    """Catmull-Rom curve through the points, `steps` points in between per section."""
    pts = [Vector(p) for p in points]
    out = []
    for i in range(len(pts) - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for k in range(steps):
            t = k / steps
            out.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    out.append(pts[-1])
    return out


def tube(name, points, radius, resolution=10):
    """Smooth pipe/cable through the points (Bezier with automatic handles), as a mesh object in the scene.
    The caller sets material and collection."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.resolution_u = resolution
    cu.bevel_depth = radius
    cu.bevel_resolution = 2
    cu.use_fill_caps = True
    sp = cu.splines.new("BEZIER")
    sp.bezier_points.add(len(points) - 1)
    for bp, p in zip(sp.bezier_points, points):
        bp.co = Vector(p)
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    tmp = bpy.data.objects.new(name, cu)
    bpy.context.scene.collection.objects.link(tmp)
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(tmp, do_unlink=True)
    bpy.data.curves.remove(cu)
    for poly in me.polygons:
        poly.use_smooth = True
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def terminals(col):
    """World points of the terminal tips "Anschluss rot"/"Anschluss grün" of a model (query after rotating for the
    direction) – sprites.py turns them into the connection points of the signal wires in the game."""
    out = {}
    for color, label in (("red", "Anschluss rot"), ("green", "Anschluss grün")):
        o = col.objects[label]
        p = o.matrix_world @ Vector((0, 0, 0.02))
        out[color] = (p.x, p.y, p.z)
    return out
