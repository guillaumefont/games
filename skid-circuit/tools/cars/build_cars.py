"""Builds Skidit's cars as detailed 3D models in Blender and renders them top-down to 2D sprites.

Guillaume, 2026-12-06: "Build them as very detailed 3d model, then project as a 2d image".

    pip install bpy            (Blender as a Python module; 5.3 here)
    python3 tools/cars/build_cars.py [model ...]     (from the skid-circuit folder)

For each model it writes, in `cars/`:
  <id>.png       the car, lit, nose to the right (+x), paint rendered light grey;
  <id>_mask.png  where the paint is (white), so the game can tint it with the chosen paint;
  src/<id>.blend  the 3D model, to open in Blender (src/ has a .gdignore: Godot leaves it alone).
Scale: 120 px per metre, 600x300 px (5 m x 2.5 m). The car is Sim.CAR_LENGTH x CAR_WIDTH (4.3 x 1.9 m).
Also `logo.png`: the Dart, mid-drift, on dark asphalt (the car-only logo).

Bodies are lofts of rounded (superellipse) sections along the car, smoothed by subdivision:
no hard polygon edges. Stripes are painted in the material, by position.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "cars")
SRC = os.path.join(OUT, "src")
PX_PER_M = 120
W_PX, H_PX = 600, 300
SAMPLES = 96

# ---------------------------------------------------------------------------------------------
# Scene


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0  # no .blend1 backups
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = SAMPLES
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.render.resolution_x = W_PX
    sc.render.resolution_y = H_PX
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "AgX"
    # camera straight down, orthographic
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = W_PX / PX_PER_M
    co = bpy.data.objects.new("cam", cam)
    co.location = (0, 0, 20)
    sc.collection.objects.link(co)
    sc.camera = co
    # world: soft grey sky, a touch blue, for reflections
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.62, 0.66, 0.72, 1)
    bg.inputs[1].default_value = 0.3
    # key light: a big soft box above, toward the front left, for the glossy band on the paint
    key = bpy.data.lights.new("key", "AREA")
    key.energy = 260
    key.size = 5
    ko = bpy.data.objects.new("key", key)
    ko.location = (1.5, 2.5, 6)
    ko.rotation_euler = (math.radians(-22), math.radians(14), 0)
    sc.collection.objects.link(ko)
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 2.4
    sun.angle = math.radians(8)
    sun.use_shadow = False  # a baked side shadow would turn with the car; the game draws its own
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(38), math.radians(-30), 0)  # low from the side: shapes read
    sc.collection.objects.link(so)
    # shadow catcher: a soft contact shadow under the car
    bpy.ops.mesh.primitive_plane_add(size=12, location=(0, 0, 0))
    pl = bpy.context.active_object
    pl.is_shadow_catcher = True
    pl.name = "ground"
    return sc


# ---------------------------------------------------------------------------------------------
# Materials


def _bsdf(name, color, rough=0.4, metal=0.0, coat=0.0, alpha=1.0, emit=None, trans=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    p.inputs["Coat Weight"].default_value = coat
    p.inputs["Coat Roughness"].default_value = 0.05
    if trans:
        p.inputs["Transmission Weight"].default_value = trans
    if emit:
        p.inputs["Emission Color"].default_value = (*emit, 1)
        p.inputs["Emission Strength"].default_value = 3.0
    p.inputs["Alpha"].default_value = alpha
    return m


def paint_material(stripes):
    """Clear-coated paint, light grey (tinted in the game). `stripes`: 0 none, 1 centre, 2 twin."""
    m = _bsdf("paint", (0.78, 0.78, 0.78), rough=0.32, coat=1.0)
    nt = m.node_tree
    if stripes:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(tc.outputs["Object"], sep.inputs[0])
        ab = nt.nodes.new("ShaderNodeMath")
        ab.operation = "ABSOLUTE"
        nt.links.new(sep.outputs[1], ab.inputs[0])
        last = ab
        if stripes == 2:
            sub = nt.nodes.new("ShaderNodeMath")
            sub.operation = "SUBTRACT"
            sub.inputs[1].default_value = 0.3
            nt.links.new(ab.outputs[0], sub.inputs[0])
            ab2 = nt.nodes.new("ShaderNodeMath")
            ab2.operation = "ABSOLUTE"
            nt.links.new(sub.outputs[0], ab2.inputs[0])
            last = ab2
        lt = nt.nodes.new("ShaderNodeMath")
        lt.operation = "LESS_THAN"
        lt.inputs[1].default_value = 0.14 if stripes == 1 else 0.1
        nt.links.new(last.outputs[0], lt.inputs[0])
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.inputs["A"].default_value = (0.78, 0.78, 0.78, 1)
        mix.inputs["B"].default_value = (0.95, 0.95, 0.95, 1)
        nt.links.new(lt.outputs[0], mix.inputs["Factor"])
        nt.links.new(mix.outputs["Result"], nt.nodes["Principled BSDF"].inputs["Base Color"])
        m["stripe_node"] = lt.name
    m["paint"] = True
    return m


def mats(stripes=0):
    return {
        "paint": paint_material(stripes),
        "glass": _bsdf("glass", (0.03, 0.05, 0.08), rough=0.04, coat=1.0),
        "tyre": _bsdf("tyre", (0.025, 0.025, 0.028), rough=0.75),
        "rim": _bsdf("rim", (0.75, 0.76, 0.78), rough=0.25, metal=1.0),
        "black": _bsdf("black", (0.02, 0.02, 0.025), rough=0.45),
        "trim": _bsdf("trim", (0.08, 0.08, 0.09), rough=0.5),
        "chrome": _bsdf("chrome", (0.9, 0.9, 0.92), rough=0.12, metal=1.0),
        "head": _bsdf("head", (0.95, 0.94, 0.85), rough=0.1, emit=(1.0, 0.95, 0.8)),
        "tail": _bsdf("tail", (0.5, 0.02, 0.02), rough=0.15, emit=(0.6, 0.02, 0.02)),
        "white": _bsdf("white", (0.92, 0.92, 0.92), rough=0.35, coat=0.6),
        "helmet": _bsdf("helmet", (0.95, 0.8, 0.1), rough=0.2, coat=1.0),
    }


# ---------------------------------------------------------------------------------------------
# Geometry


def interp(prof, x):
    """Piecewise-linear profile [(x, v), ...], smoothed by a cosine ease between points."""
    if x <= prof[0][0]:
        return prof[0][1]
    for (x0, v0), (x1, v1) in zip(prof, prof[1:]):
        if x <= x1:
            t = (x - x0) / (x1 - x0)
            t = 0.5 - 0.5 * math.cos(t * math.pi)
            return v0 + (v1 - v0) * t
    return prof[-1][1]


def loft(name, xs, width, top, bottom, n=4.0, ring=40, stations=48, mat=None, roof_mat=None, sub=2):
    """A smooth closed body: superellipse sections (exponent n) along x, from `bottom` to `top`.
    width/top/bottom: profiles [(x, v)]. roof_mat: faces facing up get it, the rest `mat`."""
    x0, x1 = xs
    verts, faces = [], []
    for i in range(stations + 1):
        t = i / stations
        # bunch stations at the ends, where the shape turns
        x = x0 + (x1 - x0) * (0.5 - 0.5 * math.cos(t * math.pi))
        w = max(0.004, interp(width, x))
        zt, zb = interp(top, x), interp(bottom, x)
        zc, hh = (zt + zb) / 2, max(0.004, (zt - zb) / 2)
        if i == 0 or i == stations:
            w, hh = w * 0.25, hh * 0.6
        for j in range(ring):
            a = 2 * math.pi * j / ring
            c, s = math.cos(a), math.sin(a)
            y = w * math.copysign(abs(c) ** (2 / n), c)
            z = zc + hh * math.copysign(abs(s) ** (2 / n), s)
            verts.append((x, y, z))
    for i in range(stations):
        for j in range(ring):
            a = i * ring + j
            b = i * ring + (j + 1) % ring
            faces.append((a, b, b + ring, a + ring))
    # caps
    for end, rev in ((0, True), (stations, False)):
        c = len(verts)
        ring_idx = [end * ring + j for j in range(ring)]
        cx = sum(verts[k][0] for k in ring_idx) / ring
        cz = sum(verts[k][2] for k in ring_idx) / ring
        verts.append((cx + (-0.01 if rev else 0.01), 0, cz))
        for j in range(ring):
            f = (ring_idx[j], ring_idx[(j + 1) % ring], c)
            faces.append(tuple(reversed(f)) if rev else f)
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(mat)
    if roof_mat:
        ob.data.materials.append(roof_mat)
        for p in me.polygons:
            if p.normal.z > 0.86:
                p.material_index = 1
    for p in me.polygons:
        p.use_smooth = True
    m = ob.modifiers.new("sub", "SUBSURF")
    m.levels = m.render_levels = sub
    return ob


def cabin(M, xs, width, top, base, n=3.0, name="cabin"):
    """The greenhouse in glass, with the roof as its own smooth painted panel over the flat top."""
    loft(name, xs, width, top, [(-3, base), (3, base)], n=n, mat=M["glass"])
    ra, rb = top[1][0], top[-2][0]
    pad = 0.08
    rw = [(x, v * 0.84) for x, v in width]
    rt = [(x, v + 0.012) for x, v in top]
    rbot = [(x, v - 0.1) for x, v in top]
    loft(name + "_roof", (ra - pad, rb + pad), rw, rt, rbot, n=4.0, mat=M["paint"])


def ellipsoid(name, loc, size, mat, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = size
    ob.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    return ob


def rbox(name, loc, size, mat, bevel=0.03, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = (size[0] / 2, size[1] / 2, size[2] / 2)
    bpy.ops.object.transform_apply(scale=True)
    b = ob.modifiers.new("bev", "BEVEL")
    b.width = min(bevel, min(size) * 0.45)
    b.segments = 4
    ob.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    return ob


def wheel(M, x, y, r=0.33, w=0.24):
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=r, depth=w, location=(x, y, r), rotation=(math.pi / 2, 0, 0))
    t = bpy.context.active_object
    b = t.modifiers.new("bev", "BEVEL")
    b.width = 0.05
    b.segments = 5
    t.data.materials.append(M["tyre"])
    bpy.ops.object.shade_smooth()
    # tread grooves seen from above: thin dark rings
    for k in (-1, 1):
        bpy.ops.mesh.primitive_torus_add(major_radius=r - 0.005, minor_radius=0.012, location=(x, y + k * w * 0.22, r), rotation=(math.pi / 2, 0, 0))
        g = bpy.context.active_object
        g.data.materials.append(M["black"])
    # the rim, on the outer face
    side = 1 if y > 0 else -1
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=r * 0.62, depth=0.02, location=(x, y + side * (w / 2 + 0.005), r), rotation=(math.pi / 2, 0, 0))
    rim = bpy.context.active_object
    rim.data.materials.append(M["rim"])


def lamps(M, x_front, x_back, y, z_front, z_back, head_size=(0.07, 0.2, 0.05), tail_size=(0.05, 0.2, 0.05)):
    for s in (-1, 1):
        ellipsoid("head", (x_front, s * y, z_front), head_size, M["head"])
        ellipsoid("tail", (x_back, s * y, z_back), tail_size, M["tail"])


def mirrors(M, x, y, z):
    for s in (-1, 1):
        ellipsoid("mirror", (x, s * y, z), (0.07, 0.11, 0.05), M["paint"])
        ellipsoid("mirror_glass", (x - 0.05, s * y, z + 0.01), (0.03, 0.08, 0.03), M["chrome"])


# ---------------------------------------------------------------------------------------------
# The cars (original designs). x: nose at +2.15, tail at -2.15. y: half width up to 0.95.

GROUND = [(-3, 0.22), (3, 0.22)]


def car_dart(M):
    body_w = [(-2.15, 0.62), (-1.95, 0.88), (-1.3, 0.94), (-0.4, 0.86), (0.6, 0.9), (1.45, 0.93), (1.95, 0.8), (2.15, 0.5)]
    body_t = [(-2.15, 0.6), (-1.85, 0.8), (-1.2, 0.84), (0.0, 0.8), (1.3, 0.74), (1.95, 0.64), (2.15, 0.5)]
    loft("body", (-2.15, 2.15), body_w, body_t, GROUND, n=3.2, mat=M["paint"])
    cab_w = [(-1.15, 0.5), (-0.85, 0.66), (0.35, 0.7), (0.85, 0.52)]
    cab_t = [(-1.15, 0.8), (-0.55, 1.2), (-0.05, 1.22), (0.85, 0.78)]
    cabin(M, (-1.15, 0.85), cab_w, cab_t, 0.6, n=3.0, name="cabin")
    for x in (1.3, -1.32):
        for s in (-1, 1):
            wheel(M, x, s * 0.8)
    lamps(M, 2.0, -2.05, 0.6, 0.6, 0.66)
    mirrors(M, 0.6, 0.8, 0.92)
    rbox("grille", (2.1, 0, 0.42), (0.08, 0.7, 0.12), M["trim"])


def car_wedge(M):
    body_w = [(-2.15, 0.85), (-1.6, 0.94), (0.9, 0.93), (1.85, 0.72), (2.17, 0.32)]
    body_t = [(-2.15, 0.82), (-1.6, 0.86), (-0.6, 0.84), (0.9, 0.68), (1.8, 0.5), (2.17, 0.36)]
    loft("body", (-2.15, 2.17), body_w, body_t, GROUND, n=5.0, mat=M["paint"])
    cab_w = [(-0.75, 0.55), (-0.4, 0.68), (0.2, 0.72), (1.0, 0.5)]
    cab_t = [(-0.75, 0.84), (-0.35, 1.12), (0.2, 1.12), (1.0, 0.7)]
    cabin(M, (-0.75, 1.0), cab_w, cab_t, 0.62, n=4.0, name="cabin")
    for x, wy in ((1.25, 0.8), (-1.32, 0.82)):
        for s in (-1, 1):
            wheel(M, x, s * wy, r=0.32 if x > 0 else 0.35)
    for k in range(5):  # engine cover louvres
        rbox("louvre", (-1.0 - k * 0.2, 0, 0.87), (0.07, 1.1, 0.03), M["black"], bevel=0.01)
    rbox("spoiler", (-2.0, 0, 1.0), (0.3, 1.8, 0.05), M["paint"], bevel=0.02)
    for s in (-1, 1):
        rbox("post", (-1.95, s * 0.6, 0.92), (0.1, 0.05, 0.16), M["black"])
        ellipsoid("head", (1.95, s * 0.45, 0.48), (0.12, 0.2, 0.03), M["head"])
    rbox("tail", (-2.12, 0, 0.7), (0.06, 1.6, 0.08), M["tail"], bevel=0.02)
    mirrors(M, 0.75, 0.8, 0.85)


def car_formula(M):
    loft("nose", (0.4, 2.2), [(0.4, 0.3), (1.2, 0.2), (2.2, 0.08)], [(0.4, 0.62), (1.2, 0.5), (2.2, 0.32)], [(0, 0.16), (3, 0.2)], n=2.6, mat=M["paint"])
    loft("tub", (-1.95, 0.7), [(-1.95, 0.18), (-1.5, 0.45), (-0.6, 0.64), (0.2, 0.42), (0.7, 0.28)],
         [(-1.95, 0.5), (-1.2, 0.68), (-0.2, 0.72), (0.7, 0.62)], [(-3, 0.14), (3, 0.14)], n=3.2, mat=M["paint"])
    # airbox and engine cover hump
    loft("airbox", (-1.5, -0.1), [(-1.5, 0.05), (-0.5, 0.16), (-0.1, 0.12)], [(-1.5, 0.72), (-0.5, 1.0), (-0.1, 0.96)], [(-3, 0.5), (3, 0.5)], n=2.4, mat=M["paint"])
    ellipsoid("cockpit", (0.05, 0, 0.66), (0.42, 0.26, 0.12), M["black"])
    ellipsoid("helmet", (-0.05, 0, 0.78), (0.15, 0.13, 0.13), M["helmet"])
    ellipsoid("visor", (0.06, 0, 0.8), (0.06, 0.1, 0.05), M["glass"])
    # wings
    rbox("fwing", (2.0, 0, 0.18), (0.32, 1.9, 0.04), M["paint"], bevel=0.015)
    for s in (-1, 1):
        rbox("fplate", (2.0, s * 0.95, 0.24), (0.42, 0.03, 0.16), M["black"], bevel=0.01)
        rbox("rplate", (-1.95, s * 0.75, 0.68), (0.4, 0.03, 0.36), M["black"], bevel=0.01)
    rbox("rwing", (-1.95, 0, 0.82), (0.36, 1.5, 0.05), M["paint"], bevel=0.02)
    rbox("rwing2", (-2.08, 0, 0.72), (0.14, 1.5, 0.04), M["white"], bevel=0.015)
    for x, r, w, wy in ((1.38, 0.3, 0.3, 0.78), (-1.38, 0.35, 0.42, 0.8)):
        for s in (-1, 1):
            wheel(M, x, s * wy, r=r, w=w)
            rbox("arm", ((x + (0.6 if x > 0 else -0.8)) / 2, s * wy * 0.55, r + 0.05), (abs(x - (0.6 if x > 0 else -0.8)), 0.03, 0.03), M["black"], bevel=0.01, rot=(0, 0, 0))
    rbox("rain", (-2.12, 0, 0.4), (0.05, 0.12, 0.05), M["tail"], bevel=0.01)


def car_bubble(M):
    body_w = [(-1.75, 0.55), (-1.5, 0.86), (0, 0.95), (1.5, 0.86), (1.75, 0.55)]
    body_t = [(-1.75, 0.6), (-1.4, 0.8), (0, 0.84), (1.4, 0.76), (1.75, 0.58)]
    loft("body", (-1.75, 1.75), body_w, body_t, GROUND, n=2.4, mat=M["paint"])
    cab_w = [(-1.15, 0.5), (-0.6, 0.78), (0.4, 0.8), (1.0, 0.55)]
    cab_t = [(-1.15, 0.8), (-0.5, 1.32), (0.4, 1.32), (1.0, 0.82)]
    cabin(M, (-1.15, 1.0), cab_w, cab_t, 0.62, n=2.2, name="cabin")
    for x in (1.0, -1.0):
        for s in (-1, 1):
            wheel(M, x, s * 0.78, r=0.29, w=0.22)
    for s in (-1, 1):
        ellipsoid("head", (1.5, s * 0.52, 0.72), (0.14, 0.14, 0.08), M["head"])
        ellipsoid("headring", (1.5, s * 0.52, 0.7), (0.17, 0.17, 0.07), M["chrome"])
        ellipsoid("tail", (-1.6, s * 0.55, 0.66), (0.08, 0.12, 0.06), M["tail"])
    mirrors(M, 0.85, 0.82, 0.85)
    rbox("bumper", (1.72, 0, 0.4), (0.08, 1.3, 0.08), M["chrome"], bevel=0.035)
    rbox("bumper_r", (-1.72, 0, 0.4), (0.08, 1.3, 0.08), M["chrome"], bevel=0.035)


def car_muscle(M):
    body_w = [(-2.17, 0.8), (-1.9, 0.94), (1.9, 0.93), (2.14, 0.72), (2.17, 0.5)]
    body_t = [(-2.17, 0.72), (-1.8, 0.8), (-0.2, 0.82), (1.6, 0.8), (2.17, 0.68)]
    loft("body", (-2.17, 2.17), body_w, body_t, GROUND, n=5.5, mat=M["paint"])
    cab_w = [(-1.45, 0.52), (-1.1, 0.68), (-0.1, 0.7), (0.1, 0.55)]
    cab_t = [(-1.45, 0.82), (-1.0, 1.22), (-0.3, 1.24), (0.1, 0.82)]
    cabin(M, (-1.45, 0.1), cab_w, cab_t, 0.66, n=4.0, name="cabin")
    loft("scoop", (0.7, 1.6), [(0.7, 0.12), (1.0, 0.24), (1.6, 0.22)], [(0.7, 0.82), (1.0, 0.95), (1.6, 0.9)], [(-3, 0.7), (3, 0.7)], n=4.0, mat=M["paint"])
    rbox("scoop_mouth", (1.55, 0, 0.9), (0.06, 0.38, 0.05), M["black"], bevel=0.015)
    for x in (1.3, -1.35):
        for s in (-1, 1):
            wheel(M, x, s * 0.82, r=0.35, w=0.3)
    rbox("spoiler", (-2.05, 0, 0.9), (0.16, 1.7, 0.05), M["paint"], bevel=0.02)
    rbox("grille", (2.15, 0, 0.5), (0.06, 1.3, 0.16), M["chrome"], bevel=0.02)
    for s in (-1, 1):
        ellipsoid("head", (2.08, s * 0.66, 0.6), (0.08, 0.13, 0.07), M["head"])
        rbox("tail", (-2.15, s * 0.6, 0.66), (0.05, 0.5, 0.08), M["tail"], bevel=0.02)
        rbox("exhaust", (-2.2, s * 0.45, 0.28), (0.14, 0.07, 0.07), M["chrome"], bevel=0.03)
    mirrors(M, 0.0, 0.8, 0.95)


def car_rally(M):
    body_w = [(-2.14, 0.82), (-1.95, 0.93), (1.85, 0.93), (2.12, 0.74)]
    body_t = [(-2.14, 0.8), (-1.9, 0.86), (1.4, 0.82), (2.12, 0.68)]
    loft("body", (-2.14, 2.12), body_w, body_t, GROUND, n=5.0, mat=M["paint"])
    cab_w = [(-1.8, 0.66), (-1.5, 0.76), (0.6, 0.78), (1.05, 0.62)]
    cab_t = [(-1.8, 0.86), (-1.55, 1.42), (0.55, 1.45), (1.05, 0.86)]
    cabin(M, (-1.8, 1.05), cab_w, cab_t, 0.7, n=5.0, name="cabin")
    rbox("vent", (-0.3, 0, 1.47), (0.5, 0.32, 0.08), M["black"], bevel=0.03)
    rbox("pod", (2.1, 0, 0.82), (0.12, 1.4, 0.12), M["black"], bevel=0.03)
    for y in (-0.5, -0.17, 0.17, 0.5):
        ellipsoid("spot", (2.16, y, 0.84), (0.05, 0.13, 0.13), M["head"])
    for x in (1.22, -1.25):
        for s in (-1, 1):
            wheel(M, x, s * 0.8, r=0.34, w=0.27)
            rbox("arch", (x, s * 0.9, 0.62), (0.9, 0.12, 0.1), M["trim"], bevel=0.04)
    for s in (-1, 1):
        rbox("flap", (-1.68, s * 0.82, 0.25), (0.04, 0.26, 0.3), M["black"], bevel=0.01)
        rbox("rail", (-0.5, s * 0.6, 1.5), (1.6, 0.05, 0.05), M["trim"], bevel=0.02)
        ellipsoid("tail", (-2.1, s * 0.66, 0.74), (0.05, 0.16, 0.08), M["tail"])
    mirrors(M, 0.85, 0.86, 1.02)


def car_proto(M):
    body_w = [(-2.17, 0.62), (-2.0, 0.92), (-1.05, 0.95), (-0.6, 0.72), (0.6, 0.72), (1.05, 0.95), (1.8, 0.94), (2.18, 0.45)]
    body_t = [(-2.17, 0.62), (-1.6, 0.8), (-1.05, 0.82), (-0.6, 0.6), (0.6, 0.58), (1.05, 0.72), (1.8, 0.58), (2.18, 0.36)]
    loft("body", (-2.17, 2.18), body_w, body_t, [(-3, 0.18), (3, 0.18)], n=3.0, mat=M["paint"], stations=64)
    cab_w = [(-0.7, 0.3), (-0.35, 0.46), (0.5, 0.44), (0.9, 0.25)]
    cab_t = [(-0.7, 0.62), (-0.3, 1.05), (0.4, 1.02), (0.9, 0.6)]
    cabin(M, (-0.7, 0.9), cab_w, cab_t, 0.4, n=2.5, name="canopy")
    rbox("fin", (-1.45, 0, 1.0), (1.4, 0.04, 0.42), M["paint"], bevel=0.015)
    rbox("rwing", (-2.02, 0, 1.0), (0.28, 1.8, 0.04), M["black"], bevel=0.015)
    ellipsoid("roundel", (1.4, 0, 0.7), (0.26, 0.26, 0.04), M["white"])
    for x in (1.32, -1.32):
        for s in (-1, 1):
            wheel(M, x, s * 0.78, r=0.33, w=0.28)
    for s in (-1, 1):
        ellipsoid("head", (1.95, s * 0.6, 0.52), (0.16, 0.12, 0.04), M["head"])
        rbox("tail", (-2.12, s * 0.55, 0.66), (0.05, 0.4, 0.06), M["tail"], bevel=0.02)
        ellipsoid("mirror", (0.75, s * 0.85, 0.82), (0.08, 0.08, 0.05), M["paint"])


def car_pickup(M):
    body_w = [(-2.16, 0.86), (-2.0, 0.93), (1.95, 0.93), (2.15, 0.75)]
    body_t = [(-2.16, 0.86), (-1.9, 0.9), (1.5, 0.92), (2.15, 0.82)]
    loft("body", (-2.16, 2.15), body_w, body_t, GROUND, n=6.0, mat=M["paint"])
    cab_w = [(-0.12, 0.72), (0.1, 0.8), (1.0, 0.8), (1.25, 0.66)]
    cab_t = [(-0.12, 0.9), (0.05, 1.55), (0.85, 1.58), (1.25, 0.92)]
    cabin(M, (-0.12, 1.25), cab_w, cab_t, 0.8, n=6.0, name="cabin")
    # the bed: a dark floor set into the deck, with ribs, and painted rails round it
    rbox("bed", (-1.1, 0, 0.93), (1.85, 1.5, 0.03), M["trim"], bevel=0.01)
    for k in range(6):
        rbox("rib", (-0.35 - k * 0.3, 0, 0.955), (0.05, 1.46, 0.02), M["black"], bevel=0.008)
    for s in (-1, 1):
        rbox("rail", (-1.08, s * 0.82, 1.0), (1.95, 0.12, 0.12), M["paint"], bevel=0.04)
        ellipsoid("head", (2.08, s * 0.62, 0.78), (0.08, 0.17, 0.08), M["head"])
        rbox("tail", (-2.15, s * 0.7, 0.86), (0.05, 0.24, 0.1), M["tail"], bevel=0.02)
    rbox("gate", (-2.08, 0, 1.0), (0.1, 1.5, 0.12), M["paint"], bevel=0.04)
    rbox("grille", (2.14, 0, 0.6), (0.06, 1.0, 0.24), M["chrome"], bevel=0.03)
    rbox("bar", (2.1, 0, 0.9), (0.05, 1.4, 0.05), M["trim"], bevel=0.02)
    for x in (1.3, -1.35):
        for s in (-1, 1):
            wheel(M, x, s * 0.82, r=0.37, w=0.3)
    mirrors(M, 1.05, 0.9, 1.08)


CARS = {
    "dart": (car_dart, 1), "wedge": (car_wedge, 0), "formula": (car_formula, 0), "bubble": (car_bubble, 0),
    "muscle": (car_muscle, 2), "rally": (car_rally, 1), "proto": (car_proto, 0), "pickup": (car_pickup, 0),
}

# ---------------------------------------------------------------------------------------------
# Rendering


def mask_pass(sc):
    """Paint -> white, everything else -> black, flat; the ground hidden."""
    sc.cycles.samples = 16
    sc.cycles.use_denoising = False
    sc.view_settings.view_transform = "Standard"  # white must stay 1.0
    for m in bpy.data.materials:
        if not m.use_nodes:
            continue
        nt = m.node_tree
        out = nt.nodes["Material Output"]
        em = nt.nodes.new("ShaderNodeEmission")
        em.inputs["Strength"].default_value = 1.0
        if m.get("paint"):
            stripe = nt.nodes.get(m.get("stripe_node", ""), None)
            if stripe is not None:
                inv = nt.nodes.new("ShaderNodeMath")
                inv.operation = "SUBTRACT"
                inv.inputs[0].default_value = 1.0
                nt.links.new(stripe.outputs[0], inv.inputs[1])
                nt.links.new(inv.outputs[0], em.inputs["Color"])
            else:
                em.inputs["Color"].default_value = (1, 1, 1, 1)
        else:
            em.inputs["Color"].default_value = (0, 0, 0, 1)
        nt.links.new(em.outputs[0], out.inputs["Surface"])
    bpy.data.objects["ground"].hide_render = True
    for o in bpy.data.objects:
        if o.type == "LIGHT":
            o.hide_render = True
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.0


def build(cid):
    fn, stripes = CARS[cid]
    sc = reset()
    M = mats(stripes)
    fn(M)
    # the 3D source, kept in the repo to iterate on (Guillaume: "Keep the 3d files in the repo"):
    # open in Blender, or rebuild with this script
    os.makedirs(SRC, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, cid + ".blend"), compress=True)
    sc.render.filepath = os.path.join(OUT, cid + ".png")
    bpy.ops.render.render(write_still=True)
    mask_pass(sc)
    sc.render.filepath = os.path.join(OUT, cid + "_mask.png")
    bpy.ops.render.render(write_still=True)
    print("rendered", cid)


def logo(size=1024, transparent=False):
    """The car-only logo: the Dart, orange, mid-drift, on dark asphalt (the app icon).
    transparent: the car alone, for Android's adaptive icon foreground (logo_fg.png)."""
    sc = reset()
    M = mats(1)
    car_dart(M)
    p = M["paint"].node_tree.nodes["Principled BSDF"]
    mix = [n for n in M["paint"].node_tree.nodes if n.bl_idname == "ShaderNodeMix"]
    if mix:
        mix[0].inputs["A"].default_value = (1.0, 0.2, 0.02, 1)
    else:
        p.inputs["Base Color"].default_value = (1.0, 0.2, 0.02, 1)
    # rotate the whole car: parent everything to an empty
    em = bpy.data.objects.new("rig", None)
    sc.collection.objects.link(em)
    for o in bpy.data.objects:
        if o.type == "MESH" and o.name != "ground":
            o.parent = em
    em.rotation_euler.z = math.radians(58)
    # the ground: dark asphalt, not a shadow catcher, so the icon is opaque
    g = bpy.data.objects["ground"]
    if not transparent:
        g.is_shadow_catcher = False
        g.data.materials.append(_bsdf("asphalt", (0.018, 0.02, 0.025), rough=0.85))
    sc.render.film_transparent = transparent
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.render.resolution_x = sc.render.resolution_y = size
    sc.camera.data.ortho_scale = 5.6
    sc.cycles.samples = 160
    sc.render.filepath = os.path.join(OUT, "logo_fg.png" if transparent else "logo.png")
    bpy.ops.render.render(write_still=True)
    print("rendered logo", "fg" if transparent else "")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    want = [a for a in sys.argv[1:] if not a.startswith("-")] or list(CARS) + ["logo"]
    for cid in want:
        if cid == "logo":
            logo()
            logo(transparent=True)
        else:
            build(cid)
