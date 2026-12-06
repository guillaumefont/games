"""Renders Skidit's 3D car models in perspective, from a few angles, to judge the modelling itself.

    python3 tools/cars/preview_cars.py OUT_DIR [model ...]     (from the skid-circuit folder)
    VIEWS=front,side python3 tools/cars/preview_cars.py ...      (only some views)

Writes OUT_DIR/<id>_<view>.png for the views front 3/4, rear 3/4, side and top (perspective), in a
studio: grey floor, soft lights, paint in the default orange. Nothing in the game reads these.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_cars as bc  # noqa: E402

VIEWS = {
    "front": (Vector((6.2, -5.0, 2.6)), 34),
    "rear": (Vector((-6.0, 5.2, 2.9)), 34),
    "side": (Vector((0.0, -9.5, 1.2)), 30),
    "top": (Vector((1.5, -1.8, 9.0)), 38),
}
ORANGE = (1.0, 0.2, 0.02, 1)


def studio(sc):
    sc.render.film_transparent = False
    sc.render.resolution_x, sc.render.resolution_y = 960, 600
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Punchy"
    sc.cycles.samples = 64
    g = bpy.data.objects["ground"]
    g.is_shadow_catcher = False
    g.scale = (6, 6, 1)
    g.data.materials.append(bc._bsdf("floor", (0.36, 0.37, 0.4), rough=0.6))
    # a photo studio: soft sky for the reflections, a big softbox above, two long strip lights at the
    # sides (the bright lines that show a car's shape), and a low sun for the shadow
    nt = sc.world.node_tree
    bg = nt.nodes["Background"]
    sky = nt.nodes.new("ShaderNodeTexSky")
    sky.sky_type = "MULTIPLE_SCATTERING" if "MULTIPLE_SCATTERING" in sky.bl_rna.properties["sky_type"].enum_items.keys() else sky.sky_type
    sky.sun_elevation = math.radians(35)
    nt.links.new(sky.outputs[0], bg.inputs[0])
    bg.inputs[1].default_value = 0.04
    sun = bpy.data.objects["sun"]
    sun.data.use_shadow = True
    sun.data.energy = 2.5
    sun.data.angle = math.radians(3)
    sun.rotation_euler = (math.radians(40), math.radians(-25), math.radians(30))
    key = bpy.data.objects["key"]
    key.location = (0, 0, 5)
    key.rotation_euler = (0, 0, 0)
    key.data.size = 6
    key.data.energy = 220
    for sgn in (1, -1):
        L = bpy.data.lights.new("strip", "AREA")
        L.shape = "RECTANGLE"
        L.size, L.size_y = 7, 0.6
        L.energy = 150
        o = bpy.data.objects.new("strip", L)
        o.location = (0, sgn * 4.5, 2.2)
        o.rotation_euler = (sgn * math.radians(-70), 0, 0)
        sc.collection.objects.link(o)
    cam = sc.camera
    cam.data.type = "PERSP"
    cam.data.lens = 50
    for m in bpy.data.materials:
        if m.get("paint"):
            nt = m.node_tree
            mix = [n for n in nt.nodes if n.bl_idname == "ShaderNodeMix"]
            if mix:
                mix[0].inputs["A"].default_value = ORANGE
            else:
                nt.nodes["Principled BSDF"].inputs["Base Color"].default_value = ORANGE


def look_at(ob, target):
    d = target - ob.location
    ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def render(cid, out):
    fn, stripes = bc.CARS[cid]
    sc = bc.reset()
    M = bc.mats(stripes)
    fn(M)
    studio(sc)
    cam = sc.camera
    for view in os.environ.get("VIEWS", ",".join(VIEWS)).split(","):
        loc, fov = VIEWS[view]
        cam.location = loc
        cam.data.angle = math.radians(fov)
        look_at(cam, Vector((0, 0, 0.6)))
        sc.render.filepath = os.path.join(out, f"{cid}_{view}.png")
        bpy.ops.render.render(write_still=True)
    print("previewed", cid)


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for cid in sys.argv[2:] or list(bc.CARS):
        render(cid, out)
