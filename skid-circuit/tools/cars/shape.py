"""Silhouette-first car bodies: body and cabin as ONE smooth surface, lofted from real-car cross-sections.

Guillaume, 2026-12-06, after a messy detailed attempt: start over, silhouette first. A car here is a few
side-view and plan-view lines (profiles along x); every cross-section is built from them, so the shape
stays clean whatever the car. Glass is painted onto that same surface (no separate cabin), wheels sit in
arches cut once. Render it in clay to judge the form:

    python3 tools/cars/shape.py OUT_DIR [car ...]        (from the skid-circuit folder)
"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_cars as bc  # noqa: E402

interp = bc.interp

# Section points (half, +y side), from the bottom centre round to the top centre. The index of a point is
# its "u", stored as UV, so panels can be picked by where they are on the section after smoothing.
U_SHOULDER, U_BELT, U_GLASS, U_ROOF = 4, 5, 6, 7


def section(p):
    w, zb, zs, zd, zt = p["w"], p["zb"], p["zs"], p["zd"], p["zt"]
    g, crown, tuck = p["g"], p["crown"], p["tuck"]
    zr = max(zd + 0.005, zt - crown)  # roof edge height
    pts = [
        (0.0, zb), (w * tuck * 0.5, zb), (w * tuck, zb + 0.005),  # floor
        (w * 0.985, zb + 0.35 * (zs - zb)),  # lower side
        (w, zs),  # shoulder: the widest line
        (w * 0.955, zd),  # belt / top of the wings
    ]
    # side glass, leaning in on a slight curve, finely divided so window edges come out clean
    for k in range(1, GLASS_STEPS):
        t = k / GLASS_STEPS
        y = w * 0.955 + (w * g - w * 0.955) * (t ** 1.3)
        pts.append((y, zd + (zr - zd) * t))
    pts.append((w * g, zr))  # roof edge
    for k in (0.75, 0.5, 0.25):
        pts.append((w * g * k, zt - crown * k ** 2))
    pts.append((0.0, zt))
    return pts


GLASS_STEPS = 16


def u_of(i):
    """Section index -> u: 0..5 as listed, 5..7 across the glass, 7..9 across the roof."""
    if i <= U_BELT:
        return float(i)
    if i <= U_BELT + GLASS_STEPS:
        return U_BELT + 2.0 * (i - U_BELT) / GLASS_STEPS
    return U_ROOF + 2.0 * (i - U_BELT - GLASS_STEPS) / 4


def body(name, xs, prof, mat, stations=int(os.environ.get("STATIONS", 220)), sub=2, cap=0.82, round_front=0.16, round_rear=0.12):
    """Loft the sections along x. Over the last round_front / round_rear metres the sections shrink on a
    quarter ellipse toward their middle, so the nose and tail are rounded, not flat faces."""
    defaults = {"g": 0.86, "crown": 0.04, "tuck": 0.93}
    x0, x1 = xs
    rings, us = [], None
    for i in range(stations + 1):
        t = i / stations
        x = x0 + (x1 - x0) * (0.5 - 0.5 * math.cos(t * math.pi))
        p = {k: interp(v, x) for k, v in prof.items()}
        for k, d in defaults.items():
            p.setdefault(k, d)
        half = section(p)
        d, L = (x - x0, round_rear) if x - x0 < round_rear else (x1 - x, round_front)
        if d < L:
            f = math.sqrt(max(0.0, 1 - (1 - d / L) ** 2))
            f = max(f, 0.18)
            cz = (half[0][1] + half[-1][1]) / 2
            half = [(y * (0.35 + 0.65 * f), cz + (z - cz) * (0.55 + 0.45 * f)) for y, z in half]
        ring = half + [(-y, z) for y, z in reversed(half[1:-1])]
        u = [u_of(k) for k in range(len(half))] + [u_of(k) for k in reversed(range(1, len(half) - 1))]
        us = u
        rings.append([(x, y, z) for y, z in ring])
    n = len(rings[0])
    verts = [v for r in rings for v in r]
    faces = []
    for i in range(stations):
        for j in range(n):
            a, b = i * n + j, i * n + (j + 1) % n
            faces.append((a, b, b + n, a + n))
    caps = []
    for end, rev in ((0, True), (stations, False)):
        idx = [end * n + j for j in range(n)]
        c = len(verts)
        verts.append((rings[end][0][0] + (-0.004 if rev else 0.004), 0, sum(v[2] for v in rings[end]) / n))
        for j in range(n):
            f = (idx[j], idx[(j + 1) % n], c)
            faces.append(tuple(reversed(f)) if rev else f)
            caps.append(len(faces) - 1)
    ob = bc.mesh(name, verts, faces, mat)
    uvl = ob.data.uv_layers.new(name="sec")
    for poly in ob.data.polygons:
        for li in poly.loop_indices:
            vi = ob.data.loops[li].vertex_index
            uvl.data[li].uv = (us[vi % n] if vi < len(rings) * n else 0.0, verts[vi][0])
    bc.bm_flip(ob)
    m = ob.modifiers.new("sub", "SUBSURF")
    m.levels = m.render_levels = sub
    m.uv_smooth = "NONE"
    bc.apply_mods(ob)
    return ob


def glaze(ob, M, side_poly, ws, rear_glass=None, belt_margin=0.02):
    """Paint glass onto the body: side windows inside side_poly (x, z), windscreen ahead of ws_from,
    rear window between rear_glass=(x0, x1). A one-face black seal round each pane."""
    for k in ("glass", "trim"):
        ob.data.materials.append(M[k])
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    uvl = bm.loops.layers.uv["sec"]
    kind = {}
    for f in bm.faces:
        c = f.calc_center_median()
        u = sum(l[uvl].uv.x for l in f.loops) / len(f.loops)
        k = 0
        if U_BELT + 0.12 < u < U_ROOF - 0.12 and bc.in_poly((c.x, c.z), side_poly):
            k = 1
        elif u > U_ROOF + 0.3 and ws[0] < c.x < ws[1] and f.normal.z < 0.985:
            k = 1
        elif rear_glass and u > U_ROOF + 0.35 and rear_glass[0] < c.x < rear_glass[1]:
            k = 1
        kind[f] = k
    for f in bm.faces:
        if kind[f] == 0 and any(kind.get(g) == 1 for e in f.edges for g in e.link_faces):
            kind[f] = 2
    for f in bm.faces:
        f.material_index = kind[f]
    bm.to_mesh(ob.data)
    bm.free()


def arches(ob, M, wheels, gap=0.035):
    for x, y, r, w in wheels:
        s = 1 if y > 0 else -1
        bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=r + gap, depth=1.2, location=(x, s * (abs(y) - w / 2 - 0.08 + 0.6), r),
                                            rotation=(math.pi / 2, 0, 0))
        c = bpy.context.active_object
        c.data.materials.append(M["well"])
        bc.cut(ob, c)


def plain_wheel(M, x, y, r, w):
    """Tyre and a plain dished rim: enough to judge stance and proportion."""
    s = 1 if y > 0 else -1
    hw = w / 2
    sh = 0.045
    rr = r * 0.72
    prof = [(rr - 0.01, -hw + 0.02), (r - sh, -hw), (r - sh * 0.25, -hw + sh * 0.3), (r, -hw + sh), (r, hw - sh),
            (r - sh * 0.25, hw - sh * 0.3), (r - sh, hw), (rr - 0.01, hw - 0.02), (rr - 0.02, hw - 0.04), (rr - 0.02, -hw + 0.04),
            (rr - 0.01, -hw + 0.02)]
    bc.lathe("tyre", prof, M["tyre"], segs=96, loc=(x, y, r), side=s)
    face = hw - 0.015
    bc.lathe("rim", [(0.001, face - 0.06), (rr * 0.3, face - 0.06), (rr * 0.85, face - 0.03), (rr, face - 0.005),
                     (rr + 0.01, face), (rr + 0.012, face - 0.02), (rr - 0.005, -hw + 0.04), (0.001, -hw + 0.04)],
             M["rim"], segs=96, loc=(x, y, r), side=s)


# ---------------------------------------------------------------------------------------------
# Cars. x: nose +2.15, tail -2.15 (4.3 m); y: half width up to ~0.95; z up, ground 0.


def coupe(M):
    """Rear-engined track coupe in the spirit of a 911 GT3 RS: upright front wings above a low bonnet,
    one arc from the windscreen header to the tail, narrow cabin, wide rear hips."""
    prof = {
        "w": [(-2.15, 0.8), (-2.0, 0.94), (-1.5, 1.0), (-1.0, 0.99), (-0.55, 0.86), (0.6, 0.83), (1.05, 0.9), (1.35, 0.93), (1.8, 0.88),
              (2.05, 0.74), (2.15, 0.6)],
        "zb": [(-2.15, 0.34), (-1.95, 0.2), (-1.6, 0.14), (1.75, 0.13), (2.0, 0.17), (2.15, 0.26)],
        "zs": [(-2.15, 0.58), (-1.2, 0.64), (-0.45, 0.56), (0.5, 0.56), (1.3, 0.6), (1.9, 0.5), (2.15, 0.4)],
        "zd": [(-2.15, 0.7), (-1.9, 0.8), (-1.2, 0.83), (-0.4, 0.8), (0.6, 0.77), (1.3, 0.76), (1.75, 0.68), (2.05, 0.56), (2.15, 0.46)],
        "zt": [(-2.15, 0.72), (-1.95, 0.85), (-1.5, 1.0), (-1.0, 1.13), (-0.5, 1.215), (-0.1, 1.25), (0.2, 1.235), (0.55, 1.07), (0.95, 0.84),
               (1.3, 0.68), (1.8, 0.58), (2.05, 0.5), (2.15, 0.46)],
        "g": [(-2.15, 0.86), (-1.7, 0.74), (-1.0, 0.66), (0.2, 0.65), (0.8, 0.72), (1.05, 0.84), (2.15, 0.86)],
        "crown": [(-2.15, 0.03), (-1.4, 0.07), (0.3, 0.09), (0.95, 0.02), (1.2, -0.08), (1.85, -0.09), (2.15, -0.01)],
    }
    b = body("body", (-2.2, 2.2), prof, M["paint"], round_front=0.22, round_rear=0.14)
    wheels = [(1.3, 0.8, 0.345, 0.25), (1.3, -0.8, 0.345, 0.25), (-1.15, 0.85, 0.365, 0.3), (-1.15, -0.85, 0.365, 0.3)]
    arches(b, M, wheels)
    zt = lambda x: interp(prof["zt"], x)
    top = [(x, zt(x) - 0.06) for x in (0.7, 0.5, 0.3, 0.1, -0.15, -0.4, -0.65, -0.9, -1.1)]
    side = top + [(-1.22, zt(-1.22) - 0.07), (-0.55, 0.86), (-0.2, 0.7), (0.9, 0.7)]
    glaze(b, M, side, ws=(0.22, 0.93), rear_glass=(-1.75, -0.45))
    for x, y, r, w in wheels:
        plain_wheel(M, x, y, r, w)
    return b


CARS = {"coupe": coupe}

# ---------------------------------------------------------------------------------------------
# Clay render


def clay(out, cid, views=("front", "rear", "side", "top")):
    sc = bc.reset()
    M = bc.mats(0)
    clay_m = bc._bsdf("clay", (0.62, 0.62, 0.6), rough=0.45, coat=0.3)
    M["paint"] = clay_m
    M["glass"] = bc._bsdf("glass_dark", (0.02, 0.025, 0.03), rough=0.05, coat=1.0)
    CARS[cid](M)
    sc.render.film_transparent = False
    sc.render.resolution_x, sc.render.resolution_y = 1200, 720
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    sc.cycles.samples = 48
    g = bpy.data.objects["ground"]
    g.is_shadow_catcher = False
    g.scale = (8, 8, 1)
    g.data.materials.append(bc._bsdf("floor", (0.85, 0.85, 0.85), rough=0.8))
    bg = sc.world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (1, 1, 1, 1)
    bg.inputs[1].default_value = 0.5
    key = bpy.data.objects["key"]
    key.location, key.rotation_euler = (0.5, -1.0, 6), (0, 0, 0)
    key.data.size, key.data.energy = 5, 500
    sun = bpy.data.objects["sun"]
    sun.data.use_shadow, sun.data.energy = True, 2.0
    sun.rotation_euler = (math.radians(35), 0, math.radians(30))
    cam = sc.camera
    cam.data.type = "PERSP"
    V = {"front": ((6.4, -5.2, 2.2), 30), "rear": ((-6.2, -5.4, 2.4), 30), "side": ((0.0, -10.5, 0.9), 26),
         "top": ((0.0, 0.0, 20.0), 17)}
    os.makedirs(out, exist_ok=True)
    for v in views:
        loc, fov = V[v]
        cam.location = loc
        cam.data.angle = math.radians(fov)
        d = Vector((0, 0, 0.55)) - Vector(loc)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        if v == "top":
            cam.rotation_euler = (0, 0, 0)
        sc.render.filepath = os.path.join(out, f"{cid}_{v}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    out = sys.argv[1]
    views = os.environ.get("VIEWS", "front,rear,side,top").split(",")
    for cid in sys.argv[2:] or list(CARS):
        clay(out, cid, views)
