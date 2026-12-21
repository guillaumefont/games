"""Smooth, detailed 3D car models for the 3D view (Guillaume, 2026-12-21: "I want the 3D models to be very
detailed but smooth", "let's try with one car").

The 3D view's other cars are extruded from their plan outline in the game (View3D.build_car_mesh): a
slab with a faceted glasshouse wearing the 2D picture. A car listed here is modelled for real instead,
in Blender, as one smooth sculpted body:

- the body is lofted through rounded cross-sections (sill, door bulge, shoulder, deck, glasshouse,
  roof) that follow a side profile (low nose, bonnet, raked windscreen, roof, fastback, ducktail), then
  subdivided so every surface flows into the next: no slabs, no facets;
- the detail is geometry, not lines on the paint (2026-12-18: "Don't add detail as lines drawn on the
  paint"): cut wheel arches with dark wells, split headlamps under clear lenses, a front intake,
  bonnet louvres, door mirrors, tail lamps, a diffuser and twin exhausts, five-spoke wheels with
  rounded tyres;
- the ambient occlusion is baked into the vertex colours (Cycles), matt paint, no shine
  (2026-12-18: "Try to bake in some ambient occlusion", "no shininess is necessary").

Each model starts from a real car's proportions (see MODELS), with details of our own. Writes cars/models/<id>.glb (the game loads it in View3D.make_car) and,
with --preview DIR, Cycles renders of the car.

    pip install bpy                      (Blender as a Python module)
    python3 tools/cars/model3d.py [--preview DIR] [car ...]     (from the skid-circuit folder)
"""
import math
import os
import sys

import bpy  # noqa: I001 (bpy first: it makes bmesh and mathutils importable)
import bmesh
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))

OUT = os.path.join(HERE, "..", "..", "cars", "models")


# ---------------------------------------------------------------------------------------------
# Smooth 1D curves through key points (monotone cubic Hermite: no overshoot between keys)

def curve(keys):
    xs = np.array([k[0] for k in keys], float)
    ys = np.array([k[1] for k in keys], float)
    order = np.argsort(xs)
    xs, ys = xs[order], ys[order]
    h = np.diff(xs)
    d = np.diff(ys) / h
    m = np.zeros_like(ys)
    m[0], m[-1] = d[0], d[-1]
    for i in range(1, len(xs) - 1):
        if d[i - 1] * d[i] <= 0:
            m[i] = 0.0
        else:
            w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])

    def f(x):
        x = float(np.clip(x, xs[0], xs[-1]))
        i = int(np.clip(np.searchsorted(xs, x) - 1, 0, len(xs) - 2))
        t = (x - xs[i]) / h[i]
        t2, t3 = t * t, t * t * t
        return ((2 * t3 - 3 * t2 + 1) * ys[i] + (t3 - 2 * t2 + t) * h[i] * m[i]
                + (-2 * t3 + 3 * t2) * ys[i + 1] + (t3 - t2) * h[i] * m[i + 1])
    return f


# ---------------------------------------------------------------------------------------------
# The models. Metres; x forward (nose +x), y across, z up from the ground.
#
# Each car starts from a real car's proportions (Guillaume, 2026-12-21, after a first try lofted from
# the flat outline had a pointy nose and tail and odd proportions: "start from an existing model, like
# a supra, then modify it"): its length, width, height, wheelbase, side profile and arches, then
# details of our own (lamps, intakes, wing) so the car stays original.

MODELS = {
    # Slide: the proportions of a mid-90s Japanese grand-touring coupe of the Supra (A80) kind:
    # 4.52 x 1.81 x 1.27 m, 2.55 m wheelbase, a low rounded nose, a long bonnet sunk between the
    # front wings, a raked screen, a short domed roof running into a sloped rear window, high rounded
    # hips and a tall tail, round arches close round flush 17-inch wheels. Ours: split lamps in a
    # teardrop lens, one wide mouth, a hoop wing, twin round tail lamps a side.
    "slide": dict(
        wheel_r=0.32, wheel_w=0.255, wheels_x=(1.24, -1.3), track=0.8,
        bulge_z=0.47,  # the flank's widest line
        # plan: half width along the car, between the end domes (dome = how far each end rounds on)
        # the wings swell out over each wheel and the waist pinches in between (2026-12-21: "accentuate
        # arches to make the car more muscular")
        plan=[(2.13, 0.5), (2.05, 0.67), (1.9, 0.81), (1.6, 0.905), (1.25, 0.93), (0.9, 0.89),
              (0.5, 0.835), (-0.2, 0.83), (-0.75, 0.885), (-1.3, 0.955), (-1.7, 0.935), (-1.95, 0.85),
              (-2.08, 0.73), (-2.15, 0.58)],
        dome=(0.1, 0.08),
        # centreline top: nose, bonnet, cowl, screen top, roof, rear window, deck, tail
        top=[(2.13, 0.56), (2.0, 0.635), (1.7, 0.69), (1.2, 0.75), (0.85, 0.81), (0.05, 1.215),
             (-0.35, 1.265), (-0.7, 1.225), (-1.1, 1.085), (-1.45, 0.965), (-1.8, 0.935), (-2.05, 0.925),
             (-2.15, 0.87)],
        # the shoulder: front wing tops, belt line rising to the rear hips
        shoulder=[(2.13, 0.56), (2.0, 0.675), (1.7, 0.78), (1.25, 0.825), (0.8, 0.795), (0.3, 0.81),
                  (-0.5, 0.855), (-1.3, 0.935), (-1.8, 0.905), (-2.05, 0.86), (-2.15, 0.8)],
        bottom=[(2.13, 0.3), (1.95, 0.2), (1.7, 0.15), (-1.75, 0.15), (-2.0, 0.2), (-2.15, 0.32)],
        glass_half=0.665, roof_half=0.555,
        screen=(0.85, 0.05),  # windscreen base, top
        backlight=(-0.7, -1.45),  # rear window top, base
        side_glass=(0.8, -1.02),  # side windows from (unused: they start at the A pillar), to the C pillar
        wing=(-1.8, -2.03, 0.76, 1.07),  # front, back, half span, height
    ),
}

# ---------------------------------------------------------------------------------------------
# Blender helpers

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


MATS = {
    # name: (base colour, roughness, metallic)
    "paint": ((0.55, 0.55, 0.55), 0.6, 0.0),
    "glass": ((0.035, 0.05, 0.07), 0.08, 0.0),
    "trim": ((0.03, 0.032, 0.035), 0.7, 0.0),
    "well": ((0.012, 0.012, 0.014), 0.9, 0.0),
    "lamp": ((0.9, 0.92, 0.95), 0.15, 0.0),
    "lamp_in": ((0.72, 0.75, 0.8), 0.15, 0.3),
    "tail": ((0.6, 0.02, 0.02), 0.2, 0.0),
    "chrome": ((0.75, 0.76, 0.78), 0.2, 1.0),
    "tyre": ((0.025, 0.025, 0.027), 0.85, 0.0),
    "rim": ((0.55, 0.57, 0.6), 0.35, 0.8),
    "disc": ((0.25, 0.25, 0.26), 0.5, 0.6),
}


def mat(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    col, rough, metal = MATS[name]
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*col, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    m.diffuse_color = (*col, 1.0)
    return m


def obj_from(name, verts, faces, mats=None, face_mats=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.validate()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for mn in mats or []:
        me.materials.append(mat(mn))
    if face_mats is not None:
        for p, fm in zip(me.polygons, face_mats):
            p.material_index = fm
    return ob


def select_only(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def apply_mods(ob):
    select_only(ob)
    for md in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=md.name)


def smooth(ob, angle=None):
    for p in ob.data.polygons:
        p.use_smooth = True
    if angle is not None:
        select_only(ob)
        bpy.ops.object.shade_auto_smooth(angle=math.radians(angle))


# ---------------------------------------------------------------------------------------------
# The body: a loft through rounded cross-sections, closed by a dome at each end

def body(cid, m):
    hw = curve(m["plan"])
    top = curve(m["top"])
    sh = curve(m["shoulder"])
    bot = curve(m["bottom"])
    g_half, r_half = m["glass_half"], m["roof_half"]
    xf, xr = m["plan"][0][0], m["plan"][-1][0]
    s0, s1 = m["screen"]
    b0, b1 = m["backlight"]
    sg0, sg1 = m["side_glass"]

    # stations through every edge the materials follow
    keep = [s0, s1, b0, b1, sg0, sg1]
    xs = [x for x in np.linspace(xr, xf, 48) if all(abs(x - k) > 0.035 for k in keep)]
    xs = sorted(set([float(x) for x in xs] + keep))

    def cabin(x):  # how far above the deck the glasshouse stands (0 on the bonnet and boot)
        return max(0.0, top(x) - sh(x) - 0.05)

    def section(x):
        w = hw(x)
        zb, zs, zt = bot(x), sh(x), top(x)
        zbul = max(min(m["bulge_z"], zs - 0.13), zb + 0.08)
        c = min(1.0, cabin(x) / 0.12)
        gw = (1 - c) * w * 0.72 + c * min(g_half, w - 0.12)
        rw = (1 - c) * w * 0.42 + c * min(r_half, gw - 0.09)
        zdeck = zs + 0.03 + 0.015 * (1 - c)
        zedge = zdeck + (zt - zdeck) * (0.87 if c > 0 else 0.6)
        return [
            (0.0, zb),
            (w * 0.55, zb),
            (w - 0.1, zb + 0.005),
            (w - 0.05, zb + 0.035),
            (w - 0.015, zb + (zbul - zb) * 0.5),
            (w, zbul),
            (w - 0.01, zbul + (zs - zbul) * 0.55),
            (w - 0.03, zs - 0.025),
            (w - 0.065, zs + 0.01),  # 8: the shoulder line
            ((w - 0.065) * 0.55 + gw * 0.45, zdeck - 0.002 + 0.01 * (1 - c)),
            (gw, zdeck),  # 10: greenhouse base (glass from here)
            (gw - (gw - rw) * 0.55, zdeck + (zedge - zdeck) * 0.6),
            (rw, zedge),  # 12: roof edge (glass to here)
            (rw * 0.55, zt - 0.006),
            (0.0, zt),
        ]

    sections = [(x, section(x)) for x in xs]
    # domes: each end section rolls on and closes to a short upright edge (y shrinks to 0, the height
    # only by half), a blunt rounded nose and tail with no pole to pinch the surface
    for end, d, sign in ((xf, m["dome"][0], 1), (xr, m["dome"][1], -1)):
        p0 = section(end)
        zc = sum(z for _, z in p0) / len(p0)
        steps = 6
        for j in range(1, steps + 1):
            th = (math.pi / 2) * j / steps
            k = math.cos(th)
            kz = 0.5 + 0.5 * k
            pts = [(y * k, zc + (z - zc) * kz) for y, z in p0]
            sections.append((end + sign * d * math.sin(th), pts))
    sections.sort(key=lambda e: e[0])
    xf_tip = sections[-1][0]
    xr_tip = sections[0][0]

    verts, idx = [], {}
    n_pts = len(sections[0][1])
    for si, (x, pts) in enumerate(sections):
        for k, (y, z) in enumerate(pts):
            if k == 0 or k == n_pts - 1:
                idx[(si, k, 0)] = idx[(si, k, 1)] = len(verts)
                verts.append((x, 0.0, z))
            else:
                for sgi, sg in enumerate((-1, 1)):
                    idx[(si, k, sgi)] = len(verts)
                    verts.append((x, sg * y, z))
    faces, fmats = [], []
    for si in range(len(sections) - 1):
        for k in range(n_pts - 1):
            for sgi in (0, 1):
                a, b = idx[(si, k, sgi)], idx[(si, k + 1, sgi)]
                c_, d = idx[(si + 1, k + 1, sgi)], idx[(si + 1, k, sgi)]
                f = [a, d, c_, b] if sgi == 0 else [a, b, c_, d]
                fm = 0
                if k < 2:
                    fm = 2  # the floor
                faces.append(f)
                fmats.append(fm)
    ob = obj_from(cid + "_body", verts, faces, ["paint", "glass", "trim"], fmats)
    select_only(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=1e-5)  # the domes' last ring: left and right halves meet
    bpy.ops.mesh.dissolve_degenerate(threshold=1e-5)
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    # crisp where the glass meets the paint and along the shoulder, soft everywhere else
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    cl = bm.edges.layers.float.get("crease_edge") or bm.edges.layers.float.new("crease_edge")
    for e in bm.edges:
        ms = {f.material_index for f in e.link_faces}
        a, b = e.verts[0].co, e.verts[1].co
        if len(ms) > 1:
            e[cl] = 0.85
        elif (abs(a.y) > 0.4 and abs(b.y) > 0.4 and abs(a.x - b.x) > 0.02 and xr + 0.2 < a.x < xf - 0.25
              and abs(a.z - sh(a.x) - 0.01) < 0.004 and abs(b.z - sh(b.x) - 0.01) < 0.004):
            e[cl] = 0.5  # the shoulder line down each flank
    bm.to_mesh(me)
    bm.free()
    sub = ob.modifiers.new("sub", "SUBSURF")
    sub.levels = sub.render_levels = 2
    apply_mods(ob)
    smooth(ob)
    ob["tips"] = (xf_tip, xr_tip)
    return ob


def wheel_arches(ob, m):
    """Round arches cut close round the tyres, a slim rolled lip round each, dark wells inside."""
    hw = curve(m["plan"])
    r = m["wheel_r"] + 0.035
    zc = m["wheel_r"] + 0.01
    parts = []
    for x in m["wheels_x"]:
        for sg in (-1, 1):
            bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=r, depth=0.7,
                                                location=(x, sg * 1.0, zc), rotation=(math.pi / 2, 0, 0))
            cut = bpy.context.active_object
            md = ob.modifiers.new("arch", "BOOLEAN")
            md.operation = "DIFFERENCE"
            md.solver = "MANIFOLD"
            md.object = cut
            apply_mods(ob)
            bpy.data.objects.remove(cut)
    for x in m["wheels_x"]:
        for sg in (-1, 1):
            yb = hw(x)  # the flank at the wheel
            # the well: the top of a tube from inside the car out to just inside the flank, facing in
            y0, y1 = sg * (m["track"] - m["wheel_w"] / 2 - 0.05), sg * (yb - 0.03)
            seg = 32
            verts, faces = [], []
            for k in range(seg + 1):
                a = math.radians(-20 + 220 * k / seg)
                cs, sn = math.cos(a), math.sin(a)
                verts += [(x + cs * (r - 0.003), y0, zc + sn * (r - 0.003)), (x + cs * (r - 0.003), y1, zc + sn * (r - 0.003))]
            for k in range(seg):
                a, b, c_, d = 2 * k, 2 * k + 1, 2 * k + 3, 2 * k + 2
                faces.append([a, d, c_, b] if sg > 0 else [a, b, c_, d])
            ci = len(verts)
            verts.append((x, y0, zc))
            for k in range(seg):
                faces.append([ci, 2 * k, 2 * k + 2] if sg > 0 else [ci, 2 * k + 2, 2 * k])
            parts.append(obj_from("well", verts, faces, ["well"]))
            # the lip: a slim roll in the paint following the arch's edge on the flank
            verts, faces = [], []
            ring = 8
            seg = 40
            for k in range(seg + 1):
                a = math.radians(-8 + 196 * k / seg)
                cs, sn = math.cos(a), math.sin(a)
                # the flank leans in toward the top: follow it
                z = zc + sn * (r + 0.008)
                yy = yb - 0.012 - max(0.0, z - m["bulge_z"]) * 0.12
                for j in range(ring):
                    t = 2 * math.pi * j / ring
                    rr = 0.014 * math.cos(t)
                    verts.append((x + cs * (r + 0.008 + rr), sg * (yy + 0.012 * math.sin(t)), zc + sn * (r + 0.008 + rr)))
            for k in range(seg):
                for j in range(ring):
                    a = k * ring + j
                    b = k * ring + (j + 1) % ring
                    faces.append([a, b, b + ring, a + ring] if sg > 0 else [a, a + ring, b + ring, b])
            lip = obj_from("lip", verts, faces, ["paint"])
            smooth(lip)
            parts.append(lip)
    return parts


# ---------------------------------------------------------------------------------------------
# Details: shapes drawn in plan or front view, laid onto the body and given thickness

def laid(name, outline, body_ob, material, axis="Z", lift=0.004, thick=0.012, res=0.05):
    """A flat shape (outline in the plane across `axis`) projected onto the body along -axis, then
    given `thick` along its normals, `lift` proud of the paint."""
    poly = [tuple(p) for p in outline]
    bm = bmesh.new()
    vs = []
    for a, b in poly:
        if axis == "Z":
            vs.append(bm.verts.new((a, b, 2.0)))
        elif axis == "X":
            vs.append(bm.verts.new((2.6, a, b)))
        elif axis == "-X":  # from behind
            vs.append(bm.verts.new((-2.6, a, b)))
        else:  # "Y" / "-Y": from the side (a = x, b = z)
            vs.append(bm.verts.new((a, 1.5 if axis == "Y" else -1.5, b)))
    f = bm.faces.new(vs)
    out = {"Z": Vector((0, 0, 1)), "X": Vector((1, 0, 0)), "-X": Vector((-1, 0, 0)),
           "Y": Vector((0, 1, 0)), "-Y": Vector((0, -1, 0))}[axis]
    f.normal_update()
    if f.normal.dot(out) < 0:
        f.normal_flip()  # face out of the body, so the thickness goes outward
    bmesh.ops.triangulate(bm, faces=[f])
    # subdivide so the shape can bend over the body
    for _ in range(4):
        long_edges = [e for e in bm.edges if e.calc_length() > res]
        if not long_edges:
            break
        bmesh.ops.subdivide_edges(bm, edges=long_edges, cuts=1, use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(mat(material))
    sw = ob.modifiers.new("wrap", "SHRINKWRAP")
    sw.wrap_method = "PROJECT"
    sw.use_project_x = axis in ("X", "-X")
    sw.use_project_y = axis in ("Y", "-Y")
    sw.use_project_z = axis == "Z"
    sw.use_negative_direction = True
    sw.use_positive_direction = True
    sw.target = body_ob
    sw.offset = lift
    apply_mods(ob)
    # a shape must sit wholly on the body: anything that missed it is a drawing mistake
    missed = [v for v in ob.data.vertices if abs(v.co.z - 2.0) < 1e-3 or abs(abs(v.co.x) - 2.6) < 1e-3 or abs(abs(v.co.y) - 1.5) < 1e-3]
    if missed:
        raise SystemExit(f"{name}: {len(missed)} points miss the body")
    so = ob.modifiers.new("solid", "SOLIDIFY")
    so.thickness = thick
    so.offset = 1.0
    apply_mods(ob)
    smooth(ob, 40)
    return ob


def mirrored(pts):
    """A shape drawn on the left (y < 0): itself and its mirror on the right."""
    return [pts, [(x, -y) for x, y in pts]]


def rounded_open(pts, steps=6):
    """An open Catmull-Rom curve through the points, ends included."""
    n = len(pts)
    out = []
    for i in range(n - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, n - 1)]
        for k in range(steps):
            t = k / steps
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * (2 * p1[j] + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in range(2)))
    out.append(pts[-1])
    return out


def rounded(pts, steps=6):
    """A closed Catmull-Rom curve through the points."""
    n = len(pts)
    out = []
    for i in range(n):
        p0, p1, p2, p3 = pts[(i - 1) % n], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        for k in range(steps):
            t = k / steps
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * (2 * p1[j] + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in range(2)))
    return out


def details(cid, m, body_ob):
    parts = []
    # Guillaume, 2026-12-21: "no black bumper, no black in the lights, lightbar in the back": the
    # bumpers are the body's own paint, the lamps clear and bright all through, one light bar
    # across the tail.
    # headlamps: a clear teardrop lens sweeping back along each front corner, two lamp units in it
    lens = rounded([(2.11, -0.44), (2.04, -0.62), (1.9, -0.72), (1.74, -0.775), (1.72, -0.735), (1.86, -0.65),
                    (2.0, -0.52), (2.06, -0.41)])
    for p in mirrored(lens):
        parts.append(laid("lens", p, body_ob, "lamp_in", lift=0.003, thick=0.006))
    for p in mirrored(rounded([(2.08, -0.45), (2.03, -0.57), (1.98, -0.61), (1.95, -0.57), (2.03, -0.45)], 5)):
        parts.append(laid("lamp_a", p, body_ob, "lamp", lift=0.01, thick=0.006))
    for p in mirrored(rounded([(1.9, -0.67), (1.83, -0.715), (1.77, -0.735), (1.79, -0.7), (1.87, -0.645)], 5)):
        parts.append(laid("lamp_b", p, body_ob, "lamp", lift=0.01, thick=0.006))
    # the glass, laid onto the body-coloured glasshouse so the pillars frame it (2026-12-21: "it's
    # missing A and C pillars"): a windscreen and a rear window seen from above, a side window
    # (door and quarter glass in one) seen from each side
    s0, s1 = m["screen"]
    b0, b1 = m["backlight"]
    gh, rh = m["glass_half"], m["roof_half"]
    screen = rounded([(s0 - 0.04, -(gh - 0.1)), (s1 + 0.05, -(rh - 0.07)), (s1 + 0.03, 0.0), (s1 + 0.05, rh - 0.07),
                      (s0 - 0.04, gh - 0.1), (s0 - 0.015, 0.0)], 6)
    parts.append(laid("screen", screen, body_ob, "glass", lift=0.004, thick=0.004, res=0.025))
    back = rounded([(b0 - 0.04, -(rh - 0.08)), (b1 + 0.07, -(gh - 0.13)), (b1 + 0.05, 0.0), (b1 + 0.07, gh - 0.13),
                    (b0 - 0.04, rh - 0.08), (b0 - 0.02, 0.0)], 6)
    parts.append(laid("backlight", back, body_ob, "glass", lift=0.004, thick=0.004, res=0.025))
    sh, top = curve(m["shoulder"]), curve(m["top"])

    def belt(x):
        return sh(x) + 0.05

    def head(x):  # just under the roof's edge
        zd = sh(x) + 0.03
        return zd + (top(x) - zd) * 0.87 - 0.03
    xa0, xa1 = s0 - 0.2, s1 + 0.06  # the A pillar's back edge, foot to top
    xc0, xc1 = m["side_glass"][1], b0 + 0.06  # the C pillar's front edge, foot to top
    side = [(xa0, belt(xa0) + 0.01)]
    for k in range(1, 6):
        t = k / 6
        x = xa0 + (xa1 - xa0) * t
        side.append((x, belt(x) + (head(xa1) - belt(x)) * t))
    for k in range(7):
        x = xa1 + (xc1 - xa1) * k / 6
        side.append((x, head(x)))
    for k in range(1, 6):
        t = k / 6
        x = xc1 + (xc0 - xc1) * t
        side.append((x, head(xc1) + (belt(x) - head(xc1)) * t ** 0.8))
    for k in range(7):
        x = xc0 + (xa0 - xc0) * k / 6
        side.append((x, belt(x)))
    side = rounded(side[::2], 4)
    for ax in ("Y", "-Y"):
        parts.append(laid("side_glass", side, body_ob, "glass", axis=ax, lift=0.004, thick=0.004, res=0.025))
    # one slim mouth low in the nose
    mouth = rounded([(-0.42, 0.24), (-0.44, 0.3), (-0.25, 0.33), (0.0, 0.335), (0.25, 0.33), (0.44, 0.3),
                     (0.42, 0.24), (0.0, 0.225)], 6)
    parts.append(laid("intake", mouth, body_ob, "trim", axis="X", lift=0.002, thick=0.01))
    # the light bar: one red strip across the whole tail, a little deeper at each end
    bar = rounded([(-0.74, 0.745), (-0.74, 0.8), (0.0, 0.795), (0.74, 0.8), (0.74, 0.745), (0.0, 0.765)], 6)
    parts.append(laid("tail", bar, body_ob, "tail", axis="-X", lift=0.004, thick=0.006, res=0.03))
    # twin exhausts
    for sg in (-1, 1):
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.042, depth=0.14, location=(-2.17, sg * 0.32, 0.375),
                                            rotation=(0, math.pi / 2, 0))
        ex = bpy.context.active_object
        ex.data.materials.append(mat("chrome"))
        sol = ex.modifiers.new("s", "SOLIDIFY")
        sol.thickness = 0.008
        apply_mods(ex)
        smooth(ex, 40)
        parts.append(ex)
    # door mirrors: a small rounded pod on a short stalk at the front of the side glass
    for sg in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=1.0, location=(0.66, sg * 0.84, 0.93))
        mi = bpy.context.active_object
        mi.scale = (0.05, 0.075, 0.042)
        mi.data.materials.append(mat("paint"))
        bpy.ops.object.transform_apply(scale=True)
        smooth(mi)
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.014, depth=0.1, location=(0.68, sg * 0.76, 0.9),
                                            rotation=(math.pi / 2, 0, 0))
        st = bpy.context.active_object
        st.data.materials.append(mat("paint"))
        parts += [mi, st]
    # the hoop wing: one swept airfoil that rises out of each rear wing and arches over the tail in a
    # single curve (2026-12-21: a straight blade on posts looked "strange")
    if m.get("wing"):
        wx1, wx0, whw, zw = m["wing"]
        chord = wx1 - wx0
        sh = curve(m["shoulder"])
        zb = sh((wx0 + wx1) / 2) - 0.02  # the feet sink into the deck
        # the hoop's path across the car (y, z): up from each foot, round a tight shoulder, a gentle
        # arch over the middle
        half = [(-whw, zb), (-whw - 0.005, zb + (zw - zb) * 0.45), (-whw + 0.01, zb + (zw - zb) * 0.8),
                (-whw + 0.07, zw - 0.005), (-whw + 0.2, zw + 0.008), (-0.3, zw + 0.016), (0.0, zw + 0.02)]
        ctrl = half + [(-y, z) for y, z in reversed(half[:-1])]
        path = rounded_open(ctrl, 8)
        prof = [(0.0, 0.0), (0.12, 0.016), (0.4, 0.019), (0.75, 0.011), (1.0, 0.002), (0.75, -0.006),
                (0.4, -0.009), (0.12, -0.008)]
        verts, faces = [], []
        for i, (y, z) in enumerate(path):
            a = path[max(i - 1, 0)]
            b = path[min(i + 1, len(path) - 1)]
            ty, tz = b[0] - a[0], b[1] - a[1]
            ln = math.hypot(ty, tz) or 1.0
            ny, nz = -tz / ln, ty / ln  # the path's normal in the y-z plane (up along the top)
            if nz < 0:
                ny, nz = -ny, -nz
            if abs(y) > whw - 0.1:  # the legs: thickness points outward, not up
                ny, nz = (math.copysign(1.0, y), 0.0) if nz < 0.5 else (ny, nz)
            # the legs rake forward a touch at the foot and the chord grows into the deck
            foot = max(0.0, 1.0 - (z - zb) / (zw - zb))
            lead = wx1 + 0.08 * foot
            c = chord + 0.1 * foot
            for u, t in prof:
                verts.append((lead - u * c, y + ny * t, z + nz * t))
        n = len(prof)
        for i in range(len(path) - 1):
            for j in range(n):
                a, b = i * n + j, i * n + (j + 1) % n
                faces.append([a, b, b + n, a + n])
        faces.append(list(range(n))[::-1])
        faces.append([(len(path) - 1) * n + j for j in range(n)])
        hoop = obj_from("wing", verts, faces, ["paint"])
        select_only(hoop)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        smooth(hoop, 60)
        parts.append(hoop)
    return parts



# ---------------------------------------------------------------------------------------------
# A wheel: a rounded tyre, a five-spoke rim, a disc behind it. Axle along y, centre at the origin.

def wheel(m):
    r, w = m["wheel_r"], m["wheel_w"]
    # tyre: a lathe of a rounded section
    seg = 40
    prof = []
    for k in range(13):
        a = -math.pi / 2 + math.pi * k / 12
        prof.append((r - 0.03 + 0.03 * math.cos(a), w / 2 * math.sin(a) * 0.98))
    prof = [(r * 0.7, -w / 2 * 0.92)] + prof + [(r * 0.7, w / 2 * 0.92)]
    verts, faces = [], []
    for s in range(seg):
        a = 2 * math.pi * s / seg
        for rad, y in prof:
            verts.append((rad * math.cos(a), y, rad * math.sin(a)))
    n = len(prof)
    for s in range(seg):
        for k in range(n - 1):
            a0, a1 = s * n + k, s * n + k + 1
            b0, b1 = ((s + 1) % seg) * n + k, ((s + 1) % seg) * n + k + 1
            faces.append([a0, b0, b1, a1])
    tyre = obj_from("tyre", verts, faces, ["tyre"])
    smooth(tyre)
    select_only(tyre)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    parts = [tyre]
    # rim face: a dish, five spokes, a hub (on the outer side, +y)
    face_y = w / 2 * 0.82
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=r * 0.7, depth=0.02, location=(0, face_y - 0.04, 0),
                                        rotation=(math.pi / 2, 0, 0))
    disc = bpy.context.active_object
    disc.data.materials.append(mat("disc"))
    parts.append(disc)
    bpy.ops.mesh.primitive_torus_add(major_radius=r * 0.66, minor_radius=0.016, major_segments=40, minor_segments=8,
                                     location=(0, face_y - 0.01, 0), rotation=(math.pi / 2, 0, 0))
    lip = bpy.context.active_object
    lip.data.materials.append(mat("rim"))
    smooth(lip)
    parts.append(lip)
    for k in range(5):
        a = 2 * math.pi * k / 5
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(math.cos(a) * r * 0.34, face_y, math.sin(a) * r * 0.34),
                                        rotation=(0, -a, 0))
        sp = bpy.context.active_object
        sp.scale = (r * 0.66, 0.025, 0.05)
        bpy.ops.object.transform_apply(scale=True)
        bv = sp.modifiers.new("b", "BEVEL")
        bv.width = 0.01
        bv.segments = 2
        apply_mods(sp)
        sp.data.materials.append(mat("rim"))
        smooth(sp, 35)
        parts.append(sp)
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=r * 0.15, depth=0.05, location=(0, face_y + 0.005, 0),
                                        rotation=(math.pi / 2, 0, 0))
    hub = bpy.context.active_object
    hub.data.materials.append(mat("rim"))
    smooth(hub, 40)
    parts.append(hub)
    return join(parts, "wheel")


def join(parts, name):
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    ob.data.name = name
    return ob


# ---------------------------------------------------------------------------------------------
# Ambient occlusion baked into the vertex colours (the game multiplies it in)

def bake_ao(obs, samples=160):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.world = sc.world or bpy.data.worlds.new("w")
    # a ground for the car to sit on: the sills and the underside darken toward it
    bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, 0))
    ground = bpy.context.active_object
    for ob in obs:
        if not ob.data.color_attributes.get("ao"):
            ob.data.color_attributes.new("ao", "FLOAT_COLOR", "POINT")
        ob.data.color_attributes.active_color = ob.data.color_attributes["ao"]
        select_only(ob)
        bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
        soften_ao(ob)
    bpy.data.objects.remove(ground)


def soften_ao(ob, passes=4):
    """Average the baked occlusion with each vertex's neighbours: a per-vertex bake is grainy, and the
    grain read as speckles on the paint and a ragged line round the glass."""
    me = ob.data
    att = me.color_attributes["ao"]
    n = len(me.vertices)
    col = np.zeros(n * 4, np.float32)
    att.data.foreach_get("color", col)
    ao = col.reshape(n, 4)[:, 0].copy()
    e = np.zeros(len(me.edges) * 2, np.int64)
    me.edges.foreach_get("vertices", e)
    e = e.reshape(-1, 2)
    deg = np.bincount(e.ravel(), minlength=n).astype(np.float32)
    for _ in range(passes):
        acc = np.zeros(n, np.float32)
        np.add.at(acc, e[:, 0], ao[e[:, 1]])
        np.add.at(acc, e[:, 1], ao[e[:, 0]])
        ao = np.where(deg > 0, 0.5 * ao + 0.5 * acc / np.maximum(deg, 1), ao)
    c = col.reshape(n, 4)
    c[:, 0] = c[:, 1] = c[:, 2] = ao
    att.data.foreach_set("color", c.ravel())


# ---------------------------------------------------------------------------------------------

def build(cid):
    reset()
    m = MODELS[cid]
    b = body(cid, m)
    arches = wheel_arches(b, m)
    parts = details(cid, m, b)
    car = join([b] + arches + parts, cid)
    wheels = []
    proto = wheel(m)
    for x in m["wheels_x"]:
        for sg in (-1, 1):
            w = proto.copy()
            w.data = proto.data.copy()
            bpy.context.scene.collection.objects.link(w)
            w.location = (x, sg * m["track"], m["wheel_r"])
            if sg < 0:
                w.rotation_euler = (0, 0, math.pi)  # rim outward
            w.name = f"wheel_{'f' if x > 0 else 'r'}{'l' if sg < 0 else 'r'}"
            wheels.append(w)
    bpy.data.objects.remove(proto)
    bake_ao([car] + wheels)
    return car, wheels


def export(cid, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_normals=True, export_texcoords=False, export_materials="EXPORT",
                              export_yup=True)


def preview(cid, path, view="three_quarter", size=(1200, 800), samples=48):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.film_transparent = False
    w = sc.world
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.34, 0.37, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    for mname in ("paint",):
        bsdf = bpy.data.materials[mname].node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (0.9, 0.22, 0.03, 1)
    bpy.ops.mesh.primitive_plane_add(size=40)
    g = bpy.context.active_object
    gm = bpy.data.materials.new("ground")
    gm.diffuse_color = (0.12, 0.12, 0.13, 1)
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.12, 0.12, 0.13, 1)
    g.data.materials.append(gm)
    bpy.ops.object.light_add(type="SUN", rotation=(math.radians(35), math.radians(-20), math.radians(30)))
    bpy.context.active_object.data.energy = 3.0
    cams = {"three_quarter": ((5.2, -4.4, 2.6), (0.1, 0, 0.5)), "top": ((0.0, -3.2, 9.5), (0, 0, 0.4)),
            "side": ((0.0, -7.5, 0.9), (0, 0, 0.6)), "rear": ((-5.2, 3.8, 2.4), (-0.2, 0, 0.5))}
    loc, aim = cams[view]
    bpy.ops.object.camera_add(location=loc)
    cam = bpy.context.active_object
    d = Vector(aim) - Vector(loc)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 50 if view != "top" else 60
    sc.camera = cam
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    for o in (g, cam):
        bpy.data.objects.remove(o)


def main(argv):
    prev = None
    if "--preview" in argv:
        i = argv.index("--preview")
        prev = argv[i + 1]
        argv = argv[:i] + argv[i + 2:]
    ids = argv or list(MODELS)
    for cid in ids:
        build(cid)
        path = os.path.join(OUT, f"{cid}.glb")
        export(cid, path)
        print("wrote", os.path.normpath(path))
        if prev:
            os.makedirs(prev, exist_ok=True)
            for v in ("three_quarter", "rear", "top", "side"):
                preview(cid, os.path.join(prev, f"{cid}_{v}.png"), v)


if __name__ == "__main__":
    main(sys.argv[1:])
