# Show the train stop in an open Blender – to look at it and discuss it before rendering:
#   blender --online-mode --python tools/grafik/live_stop.py
# The same setup as render_stop.py (camera, light, shadow catcher), view through the Factorio camera.
# --online-mode: the MCP extension only starts its server with online access (for changes via Claude).
# Rebuild the model after changes to utl_stop_model.py (Python console or MCP):
#   bpy.app.driver_namespace["utl_rebuild"]()
# All four directions side by side: bpy.app.driver_namespace["utl_overview"]()
# Outputs next to it: bpy.app.driver_namespace["utl_outputs"]()
import bpy
import importlib
import os
import sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rig  # noqa: E402
import utl_stop_model  # noqa: E402


def rebuild():
    importlib.reload(rig)
    importlib.reload(utl_stop_model)
    col = utl_stop_model.build()
    root = bpy.data.objects.get("Drehpunkt")
    for o in col.objects:
        if o.parent is None:
            o.parent = root
    for i in range(1, 4):  # rebuild the copies of the other directions (with their own seed) as well, if visible
        name = f"{utl_stop_model.COLLECTION} {rig.DIRECTIONS[i]}"
        if bpy.data.collections.get(name):
            _direction_copy(i, name)
    print("[LIVE] Modell neu gebaut:", len(col.objects), "Teile")
    return col


def _direction_copy(i, name):
    """Build the model with seed i into a collection of its own that is only shown as a copy (instance)."""
    col = utl_stop_model.build(seed=i, name=name)
    for parent in (bpy.context.scene.collection,):
        if col.name in parent.children:
            parent.children.unlink(col)
    return col


def rail_guide():
    """Rail as a helper strip (only in the view, not in the render): centre 2 tiles to the west, 2 tiles wide,
    plus dark gravel up to ±1.2 tiles."""
    col = bpy.data.collections.get("Gleis (Vorschau)") or bpy.data.collections.new("Gleis (Vorschau)")
    if not col.users:
        bpy.context.scene.collection.children.link(col)
    for o in list(col.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for name, width, z, color in (("Schotter", 2.4, 0.004, (0.2, 0.18, 0.16, 1)), ("Schiene West", 0.08, 0.02, (0.6, 0.6, 0.62, 1)),
                                  ("Schiene Ost", 0.08, 0.02, (0.6, 0.6, 0.62, 1))):
        x = {"Schiene West": -2.72, "Schiene Ost": -1.28}.get(name, -2.0)
        bpy.ops.mesh.primitive_plane_add(size=1, location=(x, 0, z))
        o = bpy.context.object
        o.name = name
        o.scale = (width, 9, 1)
        m = bpy.data.materials.new(name)
        m.diffuse_color = color
        m.use_nodes = True
        next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = color
        o.data.materials.append(m)
        for c in o.users_collection:
            c.objects.unlink(o)
        col.objects.link(o)
        o.hide_render = True
    return col


def view():
    """All 3D views through the camera and with material preview."""
    for window in bpy.context.window_manager.windows:
        for area in window.screen.areas:
            if area.type == "VIEW_3D":
                space = area.spaces.active
                space.region_3d.view_perspective = "CAMERA"
                space.shading.type = "MATERIAL"
                space.overlay.show_floor = False
    return None


def overview(step=10.0):
    """All four directions side by side (north, east, south, west) as linked copies – they change along
    when rebuilding. A camera of its own ("Übersicht") only for the view; rendering still uses "Kamera"."""
    import math
    guide = rail_guide()
    for label in ("Richtung", "Gleis"):
        for i in range(1, 4):
            name = f"{label} {rig.DIRECTIONS[i]}"
            col = guide if label == "Gleis" else _direction_copy(i, f"{utl_stop_model.COLLECTION} {rig.DIRECTIONS[i]}")
            o = bpy.data.objects.get(name) or bpy.data.objects.new(name, None)
            if not o.users_collection:
                bpy.context.scene.collection.objects.link(o)
            o.instance_type = "COLLECTION"
            o.instance_collection = col
            o.location = (i * step, 0, 0)
            o.rotation_euler = (0, 0, -i * math.pi / 2)
            o.hide_render = True
    catcher = bpy.data.objects.get("Schattenfänger")
    if catcher:
        catcher.scale = (4, 1, 1)
        catcher.location = (1.5 * step, 0, 0)
    cam = bpy.data.objects.get("Übersicht")
    if not cam:
        data = bpy.data.cameras.new("Übersicht")
        data.type = "ORTHO"
        cam = bpy.data.objects.new("Übersicht", data)
        bpy.context.scene.collection.objects.link(cam)
    main = bpy.context.scene.camera
    cam.data.ortho_scale = 4 * step + 1
    cam.rotation_euler = main.rotation_euler
    cam.location = main.location + Vector((1.5 * step, 0, 0))
    for window in bpy.context.window_manager.windows:
        for area in window.screen.areas:
            if area.type == "VIEW_3D":
                space = area.spaces.active
                space.use_local_camera = True
                space.camera = cam
                space.region_3d.view_perspective = "CAMERA"


def outputs():
    """Put the job and depot output (utl_output_model.py) next to the train stop, in all four directions
    side by side (copies); rebuild after changes: call it again."""
    import math
    import utl_output_model
    importlib.reload(utl_output_model)
    for row, kind in enumerate(("station", "depot")):
        col = utl_output_model.build(kind)
        if col.name in bpy.context.scene.collection.children:
            bpy.context.scene.collection.children.unlink(col)
        for i, d in enumerate(rig.DIRECTIONS):
            name = f"Ausgabe {kind} {d}"
            o = bpy.data.objects.get(name) or bpy.data.objects.new(name, None)
            if not o.users_collection:
                bpy.context.scene.collection.objects.link(o)
            o.instance_type = "COLLECTION"
            o.instance_collection = col
            o.location = (2.5 + i * 1.6, -2.5 - row * 1.8, 0)
            o.rotation_euler = (0, 0, -i * math.pi / 2)
            o.hide_render = True


rig.reset(live=True)
rig.lights()
rig.camera(13, 12, shift=0.8, shift_x=1.5)
col = utl_stop_model.build()
rig.shadow_catcher()
rig.pivot(list(col.objects))
bpy.app.driver_namespace["utl_rebuild"] = rebuild
bpy.app.driver_namespace["utl_overview"] = overview
bpy.app.driver_namespace["utl_outputs"] = outputs
bpy.app.timers.register(view, first_interval=1.0)
