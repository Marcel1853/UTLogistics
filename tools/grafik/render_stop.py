# Render the UTL train stop: model from utl_stop_model.py, setup from rig.py (Blender 5.x, headless):
#   blender -b --factory-startup --python tools/grafik/render_stop.py -- <render_folder> [--samples N] [--nur north] [--durchgang top] [--ohne-render] [--blend FILE]
# Also writes wires_<direction>.json (terminals on the control cabinet) for the connection points of the signal wires.
# After that: python3 tools/grafik/sprites.py <render_folder> <target_folder> utl-train-stop
import bpy
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rig  # noqa: E402
import utl_stop_model  # noqa: E402

a = rig.args()
if not a:
    sys.exit("render_ordner fehlt")
out = a[0]
samples = int(a[a.index("--samples") + 1]) if "--samples" in a else 96
directions = (a[a.index("--nur") + 1],) if "--nur" in a else rig.DIRECTIONS
passes = (a[a.index("--durchgang") + 1],) if "--durchgang" in a else rig.PASSES

rig.reset()
rig.lights()
# generous crop: the rotated arm is up to ≈ 5.6 tiles high in the picture, the shadow reaches ≈ 7 tiles to the right;
# sprites.py crops it
rig.camera(13, 12, shift=0.8, shift_x=1.5)
catcher = rig.shadow_catcher()
# Rebuild per direction, with a seed of its own: the cables are then a little different in every direction. Turning the
# arm in east/west (like vanilla) would work via ARM_YAW = {"east": 10.0, "west": 10.0} – it is straight on purpose.
ARM_YAW = {}
# Move the model so that the mast is in the middle of the selection box of the train stop. Renders
# from before that get the same offset via sprites.py --versatz -0.55 -0.5.
OFFSET = (-0.55, -0.5)
os.makedirs(out, exist_ok=True)
for d in directions:
    old = bpy.data.objects.get("Drehpunkt")
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    col = utl_stop_model.build(seed=rig.DIRECTIONS.index(d), arm_yaw=ARM_YAW.get(d, 0.0))
    for o in col.objects:
        if o.parent is None:
            o.location = (o.location[0] + OFFSET[0], o.location[1] + OFFSET[1], o.location[2])
    meshes = [o for o in col.objects if o.type == "MESH"]
    root = rig.pivot(list(col.objects))
    root.rotation_euler = (0, 0, -rig.DIRECTIONS.index(d) * math.pi / 2)
    bpy.context.view_layer.update()
    with open(os.path.join(out, f"wires_{d}.json"), "w") as f:
        json.dump(rig.terminals(col), f)
    print("[STOP]", d, len(meshes), "Teile")
    if "--ohne-render" not in a:
        rig.render(out, root, meshes, catcher, samples=samples, directions=(d,), passes=passes)
if "--blend" in a:  # save the state of the direction built last as a Blender file (e.g. for docs)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(a[a.index("--blend") + 1]), compress=True)
