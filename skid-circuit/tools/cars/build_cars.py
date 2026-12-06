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


def glass_material():
    """Tinted car glass: see-through (seats and dash show inside), dark, with sharp reflections."""
    m = _bsdf("glass", (0.25, 0.3, 0.34), rough=0.02, trans=1.0)
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["IOR"].default_value = 1.2
    return m


def mats(stripes=0):
    return {
        "paint": paint_material(stripes),
        "glass": glass_material(),
        "tyre": _bsdf("tyre", (0.025, 0.025, 0.028), rough=0.75),
        "rim": _bsdf("rim", (0.75, 0.76, 0.78), rough=0.25, metal=1.0),
        "black": _bsdf("black", (0.02, 0.02, 0.025), rough=0.45),
        "trim": _bsdf("trim", (0.08, 0.08, 0.09), rough=0.5),
        "chrome": _bsdf("chrome", (0.9, 0.9, 0.92), rough=0.12, metal=1.0),
        "head": _bsdf("head", (0.95, 0.94, 0.85), rough=0.1, emit=(1.0, 0.95, 0.8)),
        "tail": _bsdf("tail", (0.5, 0.02, 0.02), rough=0.15, emit=(0.6, 0.02, 0.02)),
        "white": _bsdf("white", (0.92, 0.92, 0.92), rough=0.35, coat=0.6),
        "helmet": _bsdf("helmet", (0.95, 0.8, 0.1), rough=0.2, coat=1.0),
        "glass_clear": _bsdf("glass_clear", (0.55, 0.6, 0.65), rough=0.02, trans=1.0),
        "lens_head": _bsdf("lens_head", (0.9, 0.92, 0.95), rough=0.02, trans=1.0),
        "lens_tail": _bsdf("lens_tail", (0.75, 0.04, 0.03), rough=0.06, trans=0.6, emit=(0.5, 0.0, 0.0)),
        "reflector": _bsdf("reflector", (0.85, 0.86, 0.88), rough=0.18, metal=1.0),
        "bulb": _bsdf("bulb", (1, 1, 1), rough=0.1, emit=(1.0, 0.97, 0.9)),
        "gap": _bsdf("gap", (0.01, 0.01, 0.012), rough=0.8),
        "well": _bsdf("well", (0.015, 0.015, 0.017), rough=0.9),
        "disc": _bsdf("disc", (0.35, 0.35, 0.36), rough=0.35, metal=1.0),
        "caliper": _bsdf("caliper", (0.75, 0.05, 0.03), rough=0.3, coat=0.5),
        "interior": _bsdf("interior", (0.03, 0.03, 0.035), rough=0.85),
        "seat": _bsdf("seat", (0.06, 0.06, 0.065), rough=0.7),
        "carbon": _bsdf("carbon", (0.03, 0.03, 0.035), rough=0.25, coat=1.0),
        "plate": _bsdf("plate", (0.9, 0.88, 0.75), rough=0.4),
    }


# ---------------------------------------------------------------------------------------------
# Geometry


def interp(prof, x):
    """Smooth profile through the points [(x, v), ...]: a monotone cubic (no overshoot, no flat spots
    at the points), flat beyond the ends. Two points: a cosine ease between them."""
    if x <= prof[0][0]:
        return prof[0][1]
    if x >= prof[-1][0]:
        return prof[-1][1]
    n = len(prof)
    if n == 2:
        (x0, v0), (x1, v1) = prof
        t = (x - x0) / (x1 - x0)
        return v0 + (v1 - v0) * (0.5 - 0.5 * math.cos(t * math.pi))
    xs = [p[0] for p in prof]
    vs = [p[1] for p in prof]
    d = [(vs[k + 1] - vs[k]) / (xs[k + 1] - xs[k]) for k in range(n - 1)]
    m = [0.0] * n
    for k in range(1, n - 1):
        m[k] = 0.0 if d[k - 1] * d[k] <= 0 else 3 * (xs[k + 1] - xs[k - 1]) / (
            (2 * xs[k + 1] - xs[k] - xs[k - 1]) / d[k - 1] + (xs[k + 1] + xs[k] - 2 * xs[k - 1]) / d[k])
    for k in range(n - 1):
        if xs[k] <= x <= xs[k + 1]:
            h = xs[k + 1] - xs[k]
            t = (x - xs[k]) / h
            h00, h10, h01, h11 = 2 * t ** 3 - 3 * t ** 2 + 1, t ** 3 - 2 * t ** 2 + t, -2 * t ** 3 + 3 * t ** 2, t ** 3 - t ** 2
            return h00 * vs[k] + h10 * h * m[k] + h01 * vs[k + 1] + h11 * h * m[k + 1]
    return vs[-1]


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
    bm_flip(ob)  # normals outward, so booleans know inside from outside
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


def section(w, zb, zs, zt, tuck=0.9, crown=0.05, tumble=0.9, flat=0.5):
    """One cross-section of a car body, half of it, from the bottom centre round to the top centre:
    a flat floor tucked in (tuck), sides nearly vertical up to the shoulder at zs (the widest line),
    leaning in above it (tumble), and a top that crowns `crown` metres from the edge to the middle."""
    ze = zt - crown
    return [(0.0, zb), (w * tuck * 0.5, zb), (w * tuck, zb), (w * 0.985, zb + 0.3 * (zs - zb)), (w, zs),
            (w * (1 - (1 - tumble) * 0.5), zs + 0.55 * (ze - zs)), (w * tumble, ze),
            (w * tumble * 0.85, ze + crown * 0.45), (w * flat, zt - crown * 0.1), (0.0, zt)]


def carbody(name, xs, prof, mat, stations=56, sub=2, cap=0.6):
    """A car body lofted from real-car cross-sections along x. prof: profiles [(x, v)] for
    w (half width at the shoulder), zb (floor), zs (shoulder height), zt (top at the centre line),
    and optional tuck, crown, tumble. Ends close with a short rounded cap (cap: how much they shrink)."""
    x0, x1 = xs
    get = lambda k, x, d: interp(prof[k], x) if k in prof else d
    rings = []
    for i in range(stations + 1):
        t = i / stations
        x = x0 + (x1 - x0) * (0.5 - 0.5 * math.cos(t * math.pi))
        half = section(get("w", x, 0.9), get("zb", x, 0.2), get("zs", x, 0.5), get("zt", x, 0.8),
                       get("tuck", x, 0.9), get("crown", x, 0.05), get("tumble", x, 0.9), get("flat", x, 0.5))
        if i in (0, stations):  # the end faces: pull in, so subdivision rounds the bumper corners
            cz = (half[0][1] + half[-1][1]) / 2
            half = [(y * cap, cz + (z - cz) * (0.5 + cap / 2)) for y, z in half]
        ring = half + [(-y, z) for y, z in reversed(half[1:-1])]
        rings.append([(x, y, z) for y, z in ring])
    n = len(rings[0])
    verts = [v for r in rings for v in r]
    faces = []
    for i in range(stations):
        for j in range(n):
            a, b = i * n + j, i * n + (j + 1) % n
            faces.append((a, b, b + n, a + n))
    for end, rev in ((0, True), (stations, False)):
        idx = [end * n + j for j in range(n)]
        c = len(verts)
        cx = rings[end][0][0]
        cz = sum(v[2] for v in rings[end]) / n
        verts.append((cx + (-0.005 if rev else 0.005), 0, cz))
        for j in range(n):
            f = (idx[j], idx[(j + 1) % n], c)
            faces.append(tuple(reversed(f)) if rev else f)
    ob = mesh(name, verts, faces, mat)
    # UV: u = where on the cross-section (0 bottom centre .. 9 top centre, as in section()), v = x.
    # Survives subdivision smoothly, so panels can be picked by it (greenhouse3).
    hn = len(rings[0]) // 2 + 1  # points in a half section
    uvl = ob.data.uv_layers.new(name="sec")
    for poly in ob.data.polygons:
        for li in poly.loop_indices:
            vi = ob.data.loops[li].vertex_index
            j = vi % n if vi < len(rings) * n else 0
            u = j if j < hn else (n - j)
            if vi >= len(rings) * n:
                u = 0 if vi == len(rings) * n else 0
            uvl.data[li].uv = (u, verts[vi][0])
    bm_flip(ob)
    m = ob.modifiers.new("sub", "SUBSURF")
    m.levels = m.render_levels = sub
    m.uv_smooth = "NONE" if "NONE" in m.bl_rna.properties["uv_smooth"].enum_items.keys() else m.uv_smooth
    apply_mods(ob)
    return ob


def drop_down_faces(ob, below):
    """Delete the faces under z=below that face down (the floor of a cabin or of its glass)."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().z < below and f.normal.z < -0.3], context="FACES")
    bm.to_mesh(ob.data)
    bm.free()


def cabin_profile(xr, xrr, xrf, xf, belt, roof, rear_bulge=1.0):
    """Top line of a greenhouse in side view: base at the rear (xr), roof from xrr to xrf, base at the
    front (xf). The rear falls in a convex arc (a fastback's curve), the windscreen nearly straight."""
    pts = []
    for i in range(9):
        t = i / 8
        x = xr + (xrr - xr) * t
        pts.append((x, belt + (roof - belt) * (1 - (1 - t) ** (1.0 + 0.8 * rear_bulge))))
    pts.append((xrf, roof))
    for i in range(1, 5):
        t = i / 4
        pts.append((xrf + (xf - xrf) * t, roof - (roof - belt) * (t ** 1.25)))
    return pts


def greenhouse2(M, body, key, half_w, tumble=0.78, pillar=0.075, n_side=2, b_pillar=None, interior_args=None):
    """A real greenhouse: roof panel, A/B/C pillars, windscreen, side windows and rear window as
    openings in a painted shell, tinted glass set just inside, the body hollowed underneath.
    key = (xr, xrr, xrf, xf, belt, roof) as for cabin_profile; half_w: half width at the belt."""
    xr, xrr, xrf, xf, belt, roof = key
    top = cabin_profile(*key)
    base = belt - 0.12
    prof = {"w": [(xr, half_w * 0.97), (xr + 0.3, half_w), (xf - 0.3, half_w), (xf, half_w * 0.95)],
            "zb": [(-9, base), (9, base)], "zs": [(-9, base + 0.1), (9, base + 0.1)], "zt": top,
            "tumble": [(-9, tumble), (9, tumble)], "crown": [(-9, 0.07), (9, 0.07)], "tuck": [(-9, 1.0), (9, 1.0)],
            "flat": [(-9, 0.6), (9, 0.6)]}
    cab = carbody("cabin", (xr - 0.02, xf + 0.02), prof, M["paint"], stations=48, cap=0.9)
    glass = copy(cab, "glass", M["glass"])
    push(glass, -0.012)
    drop_down_faces(glass, base + 0.05)
    t = 0.035
    prof_in = dict(prof)
    prof_in["w"] = [(x, v - t) for x, v in prof["w"]]
    prof_in["zt"] = [(x, v - t) for x, v in top]
    prof_in["zb"] = [(-9, base - 0.3), (9, base - 0.3)]
    inner = carbody("inner", (xr + t, xf - t), prof_in, M["interior"], stations=40, cap=0.9)
    cut(cab, inner)
    zt = lambda x: interp(top, x)
    # windscreen: from the roof's front edge down to the cowl, inside the A-pillars
    def slope(xa, xb, off, k=10):
        return [(xa + (xb - xa) * i / k, zt(xa + (xb - xa) * i / k) - off) for i in range(k + 1)]
    ws = slope(xrf + 0.04, xf + 0.2, 0.035) + [(xf + 0.2, base - 0.2), (xrf + 0.04, base - 0.2)]
    cut(cab, prism("win", ws, "y", -(half_w * tumble - pillar), half_w * tumble - pillar, M["trim"]))
    rw = slope(xr - 0.2, xrr - 0.04, 0.035) + [(xrr - 0.04, base - 0.2), (xr - 0.2, base - 0.2)]
    cut(cab, prism("win", rw, "y", -(half_w * tumble - pillar * 1.6), half_w * tumble - pillar * 1.6, M["trim"]))
    # side windows (daylight opening), split by a B pillar
    xa, xb = xr + (xrr - xr) * 0.35 + pillar, xf - (xf - xrf) * 0.3 - pillar
    side = slope(xb, xa, 0.065, 16)
    side = [(x, max(z, belt + 0.06)) for x, z in side] + [(xa + 0.08, belt + 0.035), (xb - 0.05, belt + 0.035)]
    for sgn in (1, -1):
        lo, hi = (half_w * 0.45, 2.0) if sgn > 0 else (-2.0, -half_w * 0.45)
        cut(cab, prism("win", side, "y", lo, hi, M["trim"]))
        if b_pillar is not None:
            box("bpillar", (b_pillar, sgn * (half_w * (1 + tumble) / 2 - 0.01), (belt + roof) / 2), (0.07, 0.03, roof - belt),
                M["black"]).rotation_euler = (sgn * math.radians(-12), 0, 0)
    pw = {"w": [(x, v - 0.06) for x, v in prof["w"]], "zb": [(-9, 0.3), (9, 0.3)], "zs": [(-9, 0.5), (9, 0.5)],
          "zt": [(-9, belt + 0.4), (9, belt + 0.4)]}
    cut(body, carbody("pocket", (xr + 0.08, xf - 0.08), pw, M["interior"], stations=24, sub=1))
    # window rubber trim strip along the belt
    for sgn in (1, -1):
        box("belt_trim", ((xa + xb) / 2, sgn * (half_w * 0.985), belt + 0.01), (xb - xa + 0.1, 0.02, 0.018), M["black"])
    return cab


def in_poly(pt, poly):
    x, y = pt
    inside = False
    for (x0, y0), (x1, y1) in zip(poly, poly[1:] + poly[:1]):
        if (y0 > y) != (y1 > y) and x < x0 + (y - y0) * (x1 - x0) / (y1 - y0):
            inside = not inside
    return inside


def greenhouse3(M, body, key, half_w, tumble=0.75, side_poly=None, rear_glass_to=None, pillars="black",
                crown=0.07, interior_args=None, sub=3, stations=90, u_side=(4.2, 5.85), u_pillar=6.45):
    """Flush-glazed greenhouse, as on a modern car: one smooth shell whose faces are glass, rubber trim,
    painted roof or black pillars, chosen by where they are and which way they face (no booleans, so the
    glass edges follow the body exactly). The body is hollowed underneath, so the cabin shows inside.
    key = (xr, xrr, xrf, xf, belt, roof); side_poly: side window outline (x, z) or None for automatic;
    rear_glass_to: rear window only behind... down to this x (a fastback's engine cover stays paint)."""
    import bmesh
    xr, xrr, xrf, xf, belt, roof = key
    top = cabin_profile(*key)
    base = belt - 0.1
    prof = {"w": [(xr, half_w * 0.94), (xr + 0.35, half_w), (xf - 0.35, half_w), (xf, half_w * 0.92)],
            "zb": [(-9, base), (9, base)], "zs": [(-9, base + 0.08), (9, base + 0.08)], "zt": top,
            "tumble": [(-9, tumble), (9, tumble)], "crown": [(-9, crown), (9, crown)], "tuck": [(-9, 1.0), (9, 1.0)],
            "flat": [(-9, 0.62), (9, 0.62)]}
    cab = carbody("cabin", (xr, xf), prof, M["paint"], stations=stations, sub=sub, cap=0.92)
    for k in ("glass", "trim", "black"):
        cab.data.materials.append(M[k])
    if side_poly is None:
        zt = lambda x: interp(top, x)
        xa, xb = xr + (xrr - xr) * 0.3, xf - (xf - xrf) * 0.22
        side_poly = [(xb - (xb - xa) * i / 16, zt(xb - (xb - xa) * i / 16) - 0.07) for i in range(17)]
        side_poly = [(x, max(z, belt + 0.05)) for x, z in side_poly] + [(xa + 0.3 * (xb - xa) * 0.4, belt + 0.03), (xb - 0.1, belt + 0.03)]
    rg = xr if rear_glass_to is None else rear_glass_to
    bm = bmesh.new()
    bm.from_mesh(cab.data)
    bm.faces.ensure_lookup_table()
    uvl = bm.loops.layers.uv["sec"]
    kind = {}
    for f in bm.faces:
        c, nrm = f.calc_center_median(), f.normal
        u = sum(l[uvl].uv.x for l in f.loops) / len(f.loops)
        k = "paint"
        if c.z < base + 0.02 and nrm.z < -0.3:
            k = "drop"
        elif c.z < belt + 0.02:
            k = "paint"
        elif u_side[0] < u < u_side[1]:
            k = "glass" if in_poly((c.x, c.z), side_poly) else ("black" if pillars == "black" and c.x > xrf - 0.15 else "paint")
        elif u >= u_side[1] and u < u_pillar and (c.x > xrf - 0.05 or c.x < xrr + 0.05):
            k = "black" if pillars == "black" else "paint"
        elif u >= u_pillar and c.x > xrf + 0.02:
            k = "glass"
        elif u >= u_pillar + 0.2 and rg < c.x < xrr - 0.03:
            k = "glass"
        kind[f.index] = k
    # a rubber/black frame one face wide round every glass area
    for f in bm.faces:
        if kind[f.index] in ("paint", "black"):
            for e in f.edges:
                if any(kind[g.index] == "glass" for g in e.link_faces if g is not f):
                    kind[f.index] = "trim"
                    break
    idx = {"paint": 0, "glass": 1, "trim": 2, "black": 3}
    for f in bm.faces:
        if kind[f.index] != "drop":
            f.material_index = idx[kind[f.index]]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if kind[f.index] == "drop"], context="FACES")
    bm.to_mesh(cab.data)
    bm.free()
    pw = {"w": [(x, v - 0.05) for x, v in prof["w"]], "zb": [(-9, 0.3), (9, 0.3)], "zs": [(-9, 0.5), (9, 0.5)],
          "zt": [(-9, belt + 0.5), (9, belt + 0.5)]}
    cut(body, carbody("pocket", (xr + 0.1, xf - 0.06), pw, M["interior"], stations=24, sub=1))
    return cab


def airfoil(M, name, x, z, span, chord, thick, mat, y=0.0, tilt=-8):
    """A wing element: a smooth airfoil section (rounded nose, sharp-ish tail) across the car."""
    prof = []
    for i in range(13):
        t = i / 12
        prof.append((x + chord * 0.5 - chord * t, z + thick * 2.6 * (0.2969 * math.sqrt(t) - 0.126 * t - 0.3516 * t * t + 0.2843 * t ** 3 - 0.1036 * t ** 4)))
    pts = prof + [(px, z - (pz - z) * 0.35) for px, pz in reversed(prof[1:-1])]
    ob = prism(name, pts, "y", y - span / 2, y + span / 2, mat)
    for p in ob.data.polygons:
        p.use_smooth = abs(p.normal.y) < 0.5
    ob.data.shade_smooth() if False else None
    piv = Vector((x, y, z))
    ob.data.transform(__import__("mathutils").Matrix.Translation(-piv))
    ob.location = piv
    ob.rotation_euler = (0, math.radians(-tilt), 0)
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
# Detail tools: booleans on the smoothed bodies, so arches, seams, windows and lamps are real geometry.


def link(ob):
    if ob.name not in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.link(ob)
    return ob


def apply_mods(ob):
    """Bake the modifier stack into the mesh (so it can be cut)."""
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    bpy.data.meshes.remove(old)
    return ob


def mesh(name, verts, faces, mat, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate()
    me.update()
    ob = link(bpy.data.objects.new(name, me))
    if mat is not None:
        ob.data.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = smooth
    return ob


def prism(name, poly, axis, lo, hi, mat=None):
    """A straight prism: 2D polygon `poly` swept along `axis` ('x', 'y' or 'z') from lo to hi.
    poly is in the other two axes, in order (y,z) for x, (x,z) for y, (x,y) for z."""
    n = len(poly)
    verts = []
    for d in (lo, hi):
        for a, b in poly:
            verts.append({"x": (d, a, b), "y": (a, d, b), "z": (a, b, d)}[axis])
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
    ob = mesh(name, verts, faces, mat, smooth=False)
    # outward normals whatever the winding
    bm_flip(ob)
    return ob


def bm_flip(ob):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()


def box(name, c, size, mat=None, rot=None):
    """A box centred on c (its origin there, so rotations turn it in place)."""
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    ob = prism(name, [(-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy)], "z", -hz, hz, mat)
    ob.location = c
    if rot:
        ob.rotation_euler = rot
    return ob


def cut(ob, cutter, op="DIFFERENCE", keep=False):
    """Boolean `ob` by `cutter` (applied). New faces take the cutter's material."""
    if ob.modifiers:
        apply_mods(ob)
    if cutter.modifiers:
        apply_mods(cutter)
    for m in cutter.data.materials:
        if m is not None and m.name not in [x.name for x in ob.data.materials if x]:
            ob.data.materials.append(m)
    n0 = len(ob.data.polygons)
    b = ob.modifiers.new("bool", "BOOLEAN")
    b.operation = op
    b.object = cutter
    b.solver = "EXACT"
    b.material_mode = "TRANSFER"
    b.use_hole_tolerant = True
    apply_mods(ob)
    if os.environ.get("CUT_DEBUG"):
        print("CUT", ob.name, op, cutter.name, n0, "->", len(ob.data.polygons))
    if not keep:
        bpy.data.objects.remove(cutter)
    return ob


def union_of(name, parts):
    """Join several cutter volumes into one object (they may overlap: booleans treat it as a union)."""
    first = parts[0]
    for p in parts[1:]:
        cut(first, p, "UNION")
    first.name = name
    return first


def copy(ob, name, mat=None):
    c = ob.copy()
    c.data = ob.data.copy()
    c.name = name
    link(c)
    if mat is not None:
        c.data.materials.clear()
        c.data.materials.append(mat)
        for p in c.data.polygons:
            p.material_index = 0
    return c


def push(ob, d):
    """Move the surface d metres along its normals (decals sit just proud of the body)."""
    m = ob.modifiers.new("push", "DISPLACE")
    m.mid_level = 0.0
    m.strength = d
    apply_mods(ob)
    return ob


def decal(body, volume, name, mat, lift=0.003):
    """The part of the body's skin inside `volume`, as its own object in `mat`, just proud of the paint:
    lamp lenses, grilles, intakes, stripes that follow the body's curves exactly."""
    d = copy(body, name, mat)
    mark = bpy.data.materials.get("_mark") or bpy.data.materials.new("_mark")
    volume.data.materials.clear()
    volume.data.materials.append(mark)
    cut(d, volume, "INTERSECT")
    # keep the skin only: drop the faces the volume itself contributed
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(d.data)
    mi = [i for i, m in enumerate(d.data.materials) if m and m.name == "_mark"]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in mi], context="FACES")
    bm.to_mesh(d.data)
    bm.free()
    push(d, lift)
    for p in d.data.polygons:
        p.use_smooth = True
    return d


def lamp(M, body, volume, kind, depth=0.06):
    """A real lamp: a pocket in the body (chrome reflector walls), a clear lens on the old skin, a bulb."""
    lens = decal(body, copy(volume, "v"), kind + "_lens", M["lens_" + kind], lift=-0.004)
    pocket = copy(volume, "pocket", M["reflector"])
    cut(body, pocket)
    bpy.data.objects.remove(volume)
    return lens


def seam(body, M, pts, axis, lo, hi, w=0.007):
    """A panel gap: a thin slot along the polyline `pts` (in the plane across `axis`), lo..hi along it."""
    for (a0, b0), (a1, b1) in zip(pts, pts[1:]):
        da, db = a1 - a0, b1 - b0
        L = math.hypot(da, db) or 1
        na, nb = -db / L * w / 2, da / L * w / 2
        poly = [(a0 - na - da / L * w, b0 - nb - db / L * w), (a1 - na + da / L * w, b1 - nb + db / L * w),
                (a1 + na + da / L * w, b1 + nb + db / L * w), (a0 + na - da / L * w, b0 + nb - db / L * w)]
        cut(body, prism("seam", poly, axis, lo, hi, M["gap"]))


def arches(body, M, wheels, rr, inner=0.42, lip=0.0):
    """Wheel arches: round pockets cut into the body's sides (dark wells), one per wheel."""
    for x, y, r in wheels:
        s = 1 if y > 0 else -1
        ra = r + rr
        bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=ra, depth=1.0, location=(x, s * (inner + 0.5), r + lip),
                                            rotation=(math.pi / 2, 0, 0))
        c = bpy.context.active_object
        c.data.materials.append(M["well"])
        cut(body, c)


def lathe(name, prof, mat, segs=64, loc=(0, 0, 0), side=1):
    """A solid of revolution about the y axis: prof = [(radius, y), ...] (open profile, ends on the axis)."""
    verts, faces = [], []
    n = len(prof)
    for i in range(segs):
        a = 2 * math.pi * i / segs
        for r, y in prof:
            verts.append((loc[0] + r * math.cos(a), loc[1] + side * y, loc[2] + r * math.sin(a)))
    for i in range(segs):
        i2 = (i + 1) % segs
        for k in range(n - 1):
            faces.append((i * n + k, i2 * n + k, i2 * n + k + 1, i * n + k + 1))
    ob = mesh(name, verts, faces, mat)
    bm_flip(ob)
    return ob


def wheel3d(M, x, y, r=0.33, w=0.24, spokes=5, style="spoke", caliper=True, rim=0.66, spoke_w=None):
    """Tyre with rounded shoulders and sidewall, rim with lip, dish, spokes, hub, brake disc, caliper.
    y: the centre of the tyre; the rim faces outward (away from the car's axis)."""
    s = 1 if y > 0 else -1
    hw = w / 2
    rim_r = r * rim
    # tyre: tread, rounded shoulders, sidewalls down to the bead
    sh = min(0.05, w * 0.2)
    prof = [(rim_r - 0.01, -hw + 0.03), (r - sh * 1.2, -hw), (r - sh * 0.3, -hw + sh * 0.25), (r, -hw + sh),
            (r, hw - sh), (r - sh * 0.3, hw - sh * 0.25), (r - sh * 1.2, hw), (rim_r - 0.01, hw - 0.03)]
    # close it into a ring by going back along the inside
    prof = prof + [(rim_r - 0.02, hw - 0.04), (rim_r - 0.02, -hw + 0.04), prof[0]]
    tyre = lathe("tyre", prof, M["tyre"], segs=72, loc=(x, y, r), side=s)
    # tread grooves: two circumferential grooves
    for k in (-0.22, 0.22):
        bpy.ops.mesh.primitive_torus_add(major_radius=r + 0.001, minor_radius=0.011, major_segments=72, minor_segments=8,
                                         location=(x, y + s * k * w, r), rotation=(math.pi / 2, 0, 0))
        g = bpy.context.active_object
        g.data.materials.append(M["black"])
    # rim barrel + lip, dished in
    face = hw - 0.012
    rp = [(0.001, face - 0.07), (rim_r * 0.24, face - 0.07), (rim_r * 0.3, face - 0.03), (rim_r * 0.92, face - 0.05),
          (rim_r - 0.004, face - 0.008), (rim_r + 0.012, face), (rim_r + 0.014, face - 0.02), (rim_r, -hw + 0.04),
          (0.001, -hw + 0.04)]
    lathe("rim", rp, M["rim"], segs=64, loc=(x, y, r), side=s)
    # dark inner barrel seen between the spokes
    lathe("barrel", [(0.001, face - 0.075), (rim_r * 0.9, face - 0.075), (rim_r * 0.9, face - 0.09), (0.001, face - 0.09)],
          M["black"], segs=48, loc=(x, y, r), side=s)
    # brake disc and caliper behind the spokes
    lathe("disc", [(0.001, face - 0.1), (rim_r * 0.82, face - 0.1), (rim_r * 0.82, face - 0.12), (0.001, face - 0.12)],
          M["disc"], segs=48, loc=(x, y, r), side=s)
    if caliper:
        cl = box("caliper", (x - rim_r * 0.55, y + s * (face - 0.095), r + rim_r * 0.35), (0.12, 0.04, 0.16), M["caliper"])
        cl.rotation_euler = (0, math.radians(35), 0)
    # spokes: from hub to lip, set in the dish
    hub_y = y + s * (face - 0.035)
    for k in range(spokes):
        a = 2 * math.pi * k / spokes + 0.3
        mid = rim_r * 0.6
        if style == "spoke":
            bx = box("spoke", (x + math.cos(a) * mid, hub_y, r + math.sin(a) * mid),
                     (rim_r * 0.82, 0.03, spoke_w or (0.055 if spokes <= 6 else 0.03)), M["rim"])
            bx.rotation_euler = (0, -a, 0)
            b = bx.modifiers.new("bev", "BEVEL")
            b.width, b.segments = 0.012, 3
        else:  # "mesh": thin twin spokes
            for da in (-0.09, 0.09):
                bx = box("spoke", (x + math.cos(a + da) * mid, hub_y, r + math.sin(a + da) * mid),
                         (rim_r * 0.82, 0.02, 0.02), M["rim"])
                bx.rotation_euler = (0, -(a + da * 0.3), 0)
    # hub + centre cap + lug nuts
    lathe("hub", [(0.001, face - 0.01), (rim_r * 0.2, face - 0.012), (rim_r * 0.26, face - 0.04), (rim_r * 0.24, face - 0.07),
                  (0.001, face - 0.07)], M["rim"], segs=40, loc=(x, y, r), side=s)
    lathe("cap", [(0.001, face - 0.002), (rim_r * 0.11, face - 0.006), (rim_r * 0.12, face - 0.02), (0.001, face - 0.02)],
          M["black"], segs=32, loc=(x, y, r), side=s)
    for k in range(5):
        a = 2 * math.pi * k / 5
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.009, depth=0.02,
                                            location=(x + math.cos(a) * rim_r * 0.17, y + s * (face - 0.012), r + math.sin(a) * rim_r * 0.17),
                                            rotation=(math.pi / 2, 0, 0))
        bpy.context.active_object.data.materials.append(M["chrome"])


def mirror3d(M, x, y, z, s, arm=0.12, size=(0.13, 0.1, 0.075), mat=None):
    """Door mirror: a stalk from the door, a teardrop housing in paint, the glass facing back."""
    st = box("mirror_arm", (x - 0.02, s * (y + arm / 2), z - 0.03), (0.05, arm, 0.025), M["trim"])
    st.rotation_euler = (s * math.radians(-12), 0, 0)
    h = ellipsoid("mirror", (x, s * (y + arm + size[1] * 0.6), z), (size[0] / 2, size[1] / 2, size[2] / 2), mat or M["paint"])
    ellipsoid("mirror_glass", (x - size[0] * 0.42, s * (y + arm + size[1] * 0.6), z), (0.012, size[1] * 0.42, size[2] * 0.4),
              M["chrome"])
    return h


def wiper(M, x, y, z, length=0.5, ang=12):
    w = box("wiper", (x, y, z), (0.018, length, 0.012), M["black"])
    w.rotation_euler = (0, 0, math.radians(ang))


def greenhouse(M, body, xs, width, top, base, n, openings, sub=2):
    """The cabin: a thin painted shell (roof and pillars) with real window openings, tinted glass set
    just inside, and the body hollowed underneath so the seats and dash show through the glass.
    openings: cutter volumes (prisms) where the glass is; what they leave is roof and pillars."""
    cab = loft("cabin", xs, width, top, [(-3, base), (3, base)], n=n, mat=M["paint"], sub=sub)
    apply_mods(cab)
    glass = copy(cab, "glass", M["glass"])
    push(glass, -0.014)
    cut(glass, box("cb", (0, 0, base - 0.47), (10, 10, 1.0), M["glass"]))
    # hollow it: minus a slightly smaller copy reaching below, so the shell is open underneath
    t = 0.03
    inner = loft("inner", (xs[0] + t, xs[1] - t), [(x, v - t) for x, v in width], [(x, v - t) for x, v in top],
                 [(-3, base - 0.3), (3, base - 0.3)], n=n, mat=M["interior"], sub=sub)
    cut(cab, inner)
    for v in openings:
        cut(cab, v)
    pw = [(x, v * 0.9) for x, v in width]
    pocket = loft("pocket", (xs[0] + 0.08, xs[1] - 0.08), pw, [(-3, base + 0.8), (3, base + 0.8)], [(-3, 0.34), (3, 0.34)],
                  n=n, mat=M["interior"], sub=1)
    cut(body, pocket)
    return cab


def side_window(M, poly_xz, y_in=0.3, y_out=1.4):
    """Window opening on both sides: an outline in the side view (x, z), cut through the cabin's sides."""
    return [prism("win", poly_xz, "y", y_in, y_out, M["trim"]), prism("win", poly_xz, "y", -y_out, -y_in, M["trim"])]


def front_window(M, poly_xz, half):
    """Windscreen or rear window opening: outline in side view, |y| < half (the pillars stay outside)."""
    return [prism("win", poly_xz, "y", -half, half, M["trim"])]


def interior(M, seat_x, seat_y, floor_z, dash_x, wheel_y=0.33, seats=2, wheel_z=None):
    """Seats with bolsters and headrests, dashboard, steering wheel: what shows through the glass."""
    for k in range(seats):
        y = seat_y * (1 if k == 0 else -1) if seats > 1 else 0
        b = rbox("seat_base", (seat_x, y, floor_z + 0.1), (0.5, 0.46, 0.14), M["seat"], bevel=0.05)
        bk = rbox("seat_back", (seat_x - 0.27, y, floor_z + 0.36), (0.14, 0.46, 0.55), M["seat"], bevel=0.05)
        bk.rotation_euler = (0, math.radians(-14), 0)
        for sy in (-1, 1):  # bolsters
            bb = rbox("bolster", (seat_x - 0.2, y + sy * 0.2, floor_z + 0.3), (0.16, 0.07, 0.45), M["seat"], bevel=0.03)
            bb.rotation_euler = (0, math.radians(-14), 0)
        ellipsoid("headrest", (seat_x - 0.38, y, floor_z + 0.66), (0.07, 0.13, 0.1), M["seat"])
    rbox("dash", (dash_x, 0, floor_z + 0.4), (0.3, 1.2, 0.22), M["interior"], bevel=0.06)
    wz = wheel_z if wheel_z is not None else floor_z + 0.45
    bpy.ops.mesh.primitive_torus_add(major_radius=0.17, minor_radius=0.018, major_segments=40, minor_segments=8,
                                     location=(dash_x - 0.22, wheel_y, wz), rotation=(0, math.radians(-65), 0))
    bpy.context.active_object.data.materials.append(M["black"])
    rbox("console", (seat_x + 0.15, 0, floor_z + 0.15), (0.7, 0.18, 0.2), M["interior"], bevel=0.04)
    rbox("shifter", (seat_x + 0.25, 0, floor_z + 0.3), (0.04, 0.04, 0.12), M["chrome"], bevel=0.015)


def mirror_y(poly):
    return [(x, -y) for x, y in reversed(poly)]


def tube(M, a, b, r, mat):
    """A cylinder from point a to point b (suspension arms, exhausts, roll bars)."""
    a, b = Vector(a), Vector(b)
    d = b - a
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=r, depth=d.length, location=(a + b) / 2)
    o = bpy.context.active_object
    o.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    o.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    return o


def exhaust(M, x, y, z, r=0.045, l=0.2):
    """A round tailpipe whose open end is at x, running forward into the car."""
    tube(M, (x, y, z), (x + l, y, z), r, M["chrome"])
    tube(M, (x - 0.003, y, z), (x + 0.02, y, z), r * 0.72, M["black"])


# ---------------------------------------------------------------------------------------------
# The cars (original designs). x: nose at +2.15, tail at -2.15. y: half width up to 0.95.

GROUND = [(-3, 0.22), (3, 0.22)]


def car_dart(M):
    """Rear-engined track coupe (in the spirit of a GT3 RS): upright front wings with round headlights
    standing above a low bonnet, one fastback line from the windscreen to the ducktail, wide rear hips,
    a big swan-neck wing, vents everywhere."""
    prof = {
        "w": [(-2.15, 0.84), (-1.95, 0.93), (-1.15, 0.96), (-0.55, 0.9), (0.3, 0.86), (1.3, 0.9), (1.85, 0.86), (2.15, 0.72)],
        "zb": [(-2.15, 0.32), (-1.9, 0.17), (1.85, 0.14), (2.15, 0.25)],
        "zs": [(-2.15, 0.58), (-1.15, 0.66), (-0.3, 0.56), (1.3, 0.58), (2.15, 0.44)],
        "zt": [(-2.15, 0.74), (-1.95, 0.86), (-1.2, 0.88), (0.0, 0.84), (0.95, 0.74), (1.5, 0.67), (1.95, 0.58), (2.15, 0.48)],
        "crown": [(-2.15, 0.04), (-0.5, 0.05), (0.8, 0.0), (1.15, -0.1), (1.9, -0.12), (2.15, -0.03)],
        "tumble": [(-9, 0.86), (9, 0.86)], "tuck": [(-9, 0.95), (9, 0.95)],
    }
    body = carbody("body", (-2.15, 2.15), prof, M["paint"], stations=72, cap=0.84)
    wheels = [(1.3, 0.76, 0.33, 0.26), (1.3, -0.76, 0.33, 0.26), (-1.15, 0.8, 0.35, 0.31), (-1.15, -0.8, 0.35, 0.31)]
    arches(body, M, [(x, y, r) for x, y, r, w in wheels], 0.04, inner=0.42)
    # fastback cabin: glass down to the engine cover, black A-pillars, painted roof
    gkey = (-2.1, -0.15, 0.0, 0.98, 0.83, 1.27)
    gz = lambda x: interp(cabin_profile(*gkey), x) - 0.07
    side = [(0.62 - 0.07 * i, gz(0.62 - 0.07 * i)) for i in range(4)] + [(x, gz(x)) for x in (0.2, -0.1, -0.4, -0.7, -0.95, -1.15)]
    side += [(-1.32, 0.9), (-1.0, 0.86), (0.7, 0.86)]
    greenhouse3(M, body, gkey, 0.72, tumble=0.62, rear_glass_to=-1.0, crown=0.1, side_poly=side)
    for sgn in (1, -1):
        # round headlights on the front of the upright wings, four-dot running lights inside
        hv = prism("hv", [(1.84 + 0.2 * math.cos(a) * 1.2, sgn * 0.63 + 0.16 * math.sin(a)) for a in [i * math.pi / 12 for i in range(24)]],
                   "z", 0.52, 0.9)
        lamp(M, body, hv, "head")
        ellipsoid("projector", (1.84, sgn * 0.63, 0.64), (0.045, 0.045, 0.045), M["bulb"])
        for k in range(4):
            a = k * math.pi / 2 + math.pi / 4
            ellipsoid("drl", (1.9, sgn * 0.63 + 0.1 * math.cos(a), 0.64 + 0.07 * math.sin(a)), (0.012, 0.025, 0.012), M["bulb"])
        # tail: a light band right across the back, under the ducktail
        tv = prism("tv", [(-2.4, sgn * 0.02), (-1.98, sgn * 0.02), (-1.98, sgn * 0.9), (-2.4, sgn * 0.9)], "z", 0.64, 0.7)
        lamp(M, body, tv, "tail")
        # big intakes in the front bumper, side blades, intakes ahead of the rear wheels
        cut(body, box("intake", (2.25, sgn * 0.56, 0.32), (0.5, 0.36, 0.16), M["gap"], rot=(0, 0, sgn * math.radians(20))))
        cut(body, prism("side_intake", [(-0.72, 0.42), (-0.46, 0.4), (-0.5, 0.56), (-0.7, 0.5)], "y", sgn * 0.75 - 0.3, sgn * 0.75 + 0.3, M["gap"]))
        cut(body, box("wing_vent", (1.38, sgn * 0.62, 0.78), (0.3, 0.2, 0.2), M["gap"]))
        for k in range(4):
            box("louvre", (1.28 + k * 0.065, sgn * 0.62, 0.705 - k * 0.006), (0.018, 0.18, 0.012), M["paint"])
        mirror3d(M, 0.62, 0.72, 0.9, sgn, arm=0.1)
        box("handle", (-0.15, sgn * 0.865, 0.7), (0.15, 0.02, 0.02), M["black"])
        wiper(M, 0.92, sgn * 0.2 - 0.05, 0.8, 0.46, 6)
        exhaust(M, -2.17, sgn * 0.12, 0.32, r=0.055)
        box("canard", (2.0, sgn * 0.8, 0.3), (0.22, 0.12, 0.012), M["carbon"], rot=(math.radians(sgn * 12), math.radians(-10), 0))
    cut(body, box("intake_mid", (2.25, 0, 0.3), (0.5, 0.56, 0.12), M["gap"]))
    for z in (0.28, 0.32):
        box("slat", (2.08, 0, z), (0.03, 0.54, 0.01), M["trim"])
    # bonnet vents and lid seams
    cut(body, box("hood_vent", (1.45, 0, 0.75), (0.4, 0.7, 0.2), M["gap"]))
    for k in range(5):
        box("hood_louvre", (1.32 + k * 0.065, 0, 0.66 - k * 0.012), (0.02, 0.68, 0.012), M["paint"])
    seam(body, M, [(2.06, -0.38), (1.9, -0.44), (0.95, -0.44), (0.92, 0.0), (0.95, 0.44), (1.9, 0.44), (2.06, 0.38)], "z", 0.5, 1.0)
    for lo, hi in ((0.5, 1.3), (-1.3, -0.5)):
        seam(body, M, [(0.92, 0.2), (0.95, 0.55), (0.9, 0.8)], "y", lo, hi)
        seam(body, M, [(-0.4, 0.2), (-0.38, 0.6), (-0.42, 0.85)], "y", lo, hi)
    interior(M, -0.05, 0.3, 0.3, 0.6, wheel_y=0.3)
    # ducktail lip, swan-neck wing with endplates
    box("ducktail", (-2.08, 0, 0.88), (0.18, 1.55, 0.03), M["carbon"], rot=(0, math.radians(8), 0))
    airfoil(M, "wing", -1.98, 1.36, 1.72, 0.36, 0.05, M["carbon"], tilt=-10)
    for sgn in (1, -1):
        box("endplate", (-1.99, sgn * 0.87, 1.35), (0.42, 0.015, 0.14), M["carbon"])
        neck = [(-1.75, 0.95), (-1.8, 1.24), (-1.9, 1.42), (-1.98, 1.43), (-1.96, 1.38), (-1.88, 1.36), (-1.82, 1.2), (-1.68, 0.95)]
        prism("swan_neck", neck, "y", sgn * 0.42 - 0.012, sgn * 0.42 + 0.012, M["black"])
    box("diffuser", (-2.02, 0, 0.24), (0.3, 1.2, 0.04), M["carbon"])
    for y in (-0.45, -0.25, 0.25, 0.45):
        box("fin", (-2.06, y, 0.28), (0.26, 0.012, 0.09), M["carbon"])
    box("splitter", (2.08, 0, 0.19), (0.24, 1.6, 0.02), M["carbon"])
    box("plate", (-2.18, 0, 0.5), (0.02, 0.44, 0.11), M["plate"])
    for x, y, r, w in wheels:
        wheel3d(M, x, y, r, w, spokes=10, rim=0.74, spoke_w=0.026)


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
