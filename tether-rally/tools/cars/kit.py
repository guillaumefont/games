# Blender modelling kit for Tether Rally vehicles (run with the bpy module).
# Units are the game's car units (a car is ~145 long). Blender axes: x = forward (nose +x),
# y = across (left +y), z = up. glTF export turns z-up into Godot's y-up.
import bpy, bmesh, math
from mathutils import Vector, Matrix

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)

MATS = {}
def mat(name):
    if name not in MATS:
        m = bpy.data.materials.new(name)
        MATS[name] = m
    return MATS[name]

def _obj(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob

def set_mat(ob, name):
    ob.data.materials.clear()
    ob.data.materials.append(mat(name))
    for p in ob.data.polygons:
        p.material_index = 0
    return ob

# a polygon in one plane, extruded along the remaining axis.
#   plane "xz" (side view, extruded along y), "xy" (plan view, along z), "yz" (front view, along x)
def prism(name, pts, plane, a, b):
    bm = bmesh.new()
    def v3(p, t):
        if plane == "xz": return Vector((p[0], t, p[1]))
        if plane == "xy": return Vector((p[0], p[1], t))
        return Vector((t, p[0], p[1]))
    lo = [bm.verts.new(v3(p, a)) for p in pts]
    hi = [bm.verts.new(v3(p, b)) for p in pts]
    n = len(pts)
    bm.faces.new(lo)
    bm.faces.new(list(reversed(hi)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([lo[i], lo[j], hi[j], hi[i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _obj(name, bm)

def box(name, x0, x1, y0, y1, z0, z1):
    return prism(name, [(x0, z0), (x1, z0), (x1, z1), (x0, z1)], "xz", y0, y1)

def rrect(x0, x1, y0, y1, r, n=5):
    # rounded rectangle outline (counter-clockwise), r may be a 4-tuple (x1y0, x1y1, x0y1, x0y0)
    rs = r if isinstance(r, (tuple, list)) else (r, r, r, r)
    pts = []
    corners = [(x1, y0, -90), (x1, y1, 0), (x0, y1, 90), (x0, y0, 180)]
    for (cx, cy, a0), rr in zip(corners, rs):
        sx = -1 if cx == x1 else 1
        sy = 1 if cy == y0 else -1
        ccx, ccy = cx + sx * rr, cy + sy * rr
        if rr <= 0:
            pts.append((cx, cy)); continue
        for k in range(n + 1):
            a = math.radians(a0 + 90 * k / n)
            pts.append((ccx + rr * math.cos(a), ccy + rr * math.sin(a)))
    return pts

def cyl(name, x, z, r, y0, y1, seg=32):
    pts = [(x + r * math.cos(2 * math.pi * k / seg), z + r * math.sin(2 * math.pi * k / seg)) for k in range(seg)]
    return prism(name, pts, "xz", y0, y1)

def cyl_x(name, y, z, r, x0, x1, seg=12):
    pts = [(y + r * math.cos(2 * math.pi * k / seg), z + r * math.sin(2 * math.pi * k / seg)) for k in range(seg)]
    return prism(name, pts, "yz", x0, x1)

def _apply(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev)
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    bpy.data.meshes.remove(old)
    return ob

def boolean(ob, cutter, op="DIFFERENCE", keep=False):
    if ob.data.materials and not cutter.data.materials:
        cutter.data.materials.append(ob.data.materials[0])
    m = ob.modifiers.new("b", "BOOLEAN")
    m.operation = op
    m.object = cutter
    m.solver = "EXACT"
    _apply(ob)
    if not keep:
        bpy.data.objects.remove(cutter)
    return ob

def bevel(ob, width, segs=2, angle=35.0, profile=0.5, clamp=True):
    m = ob.modifiers.new("bv", "BEVEL")
    m.width = width
    m.segments = segs
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle)
    m.profile = profile
    m.use_clamp_overlap = clamp
    m.harden_normals = False
    _apply(ob)
    return ob

def bevel_edges(ob, pred, width, segs=3, profile=0.5):
    # bevel only the edges for which pred(v0, v1) is true
    bm = bmesh.new(); bm.from_mesh(ob.data)
    es = [e for e in bm.edges if pred(e.verts[0].co, e.verts[1].co)]
    if es:
        bmesh.ops.bevel(bm, geom=es, offset=width, segments=segs, profile=profile, affect="EDGES", clamp_overlap=True)
    bm.to_mesh(ob.data); bm.free()
    return ob

# intersect two or three orthographic silhouettes (side "xz", plan "xy", front "yz")
def three_view(name, side=None, plan=None, front=None, ext=400):
    parts = []
    if side: parts.append(prism(name + "_s", side, "xz", -ext, ext))
    if plan: parts.append(prism(name + "_p", plan, "xy", -ext, ext))
    if front: parts.append(prism(name + "_f", front, "yz", -ext, ext))
    ob = parts[0]
    ob.name = name
    for c in parts[1:]:
        boolean(ob, c, "INTERSECT")
    return ob

def union(ob, other):
    return boolean(ob, other, "UNION")

def faces_where(ob, pred):
    return [p.index for p in ob.data.polygons if pred(p)]

# inset faces chosen by pred(normal, centre, area) and give the inner faces a material
def inset(ob, pred, thick, depth, mat_name):
    if mat_name not in [m.name for m in ob.data.materials]:
        ob.data.materials.append(mat(mat_name))
    mi = [m.name for m in ob.data.materials].index(mat_name)
    bm = bmesh.new(); bm.from_mesh(ob.data)
    fs = [f for f in bm.faces if pred(f.normal, f.calc_center_median(), f.calc_area())]
    for f in fs:
        bmesh.ops.inset_individual(bm, faces=[f], thickness=thick, depth=-depth, use_even_offset=True)
        f.material_index = mi
    bm.to_mesh(ob.data); bm.free()
    return len(fs)

def mirror_y(ob):
    m = ob.modifiers.new("mir", "MIRROR")
    m.use_axis[0] = False; m.use_axis[1] = True
    m.use_bisect_axis[1] = False
    return _apply(ob)

def dup(ob, dy=0.0, dx=0.0, dz=0.0, flip_y=False, name=None):
    me = ob.data.copy()
    o2 = bpy.data.objects.new(name or ob.name + "_d", me)
    bpy.context.scene.collection.objects.link(o2)
    bm = bmesh.new(); bm.from_mesh(me)
    for v in bm.verts:
        if flip_y: v.co.y = -v.co.y
        v.co += Vector((dx, dy, dz))
    if flip_y:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    return o2

def join(name, obs):
    # one mesh, one material slot per material name
    bm = bmesh.new()
    names = []
    for ob in obs:
        for m in ob.data.materials:
            if m.name not in names: names.append(m.name)
    for ob in obs:
        tmp = bmesh.new(); tmp.from_mesh(ob.data)
        remap = [names.index(m.name) for m in ob.data.materials]
        for f in tmp.faces:
            f.material_index = remap[f.material_index] if remap else 0
        me = bpy.data.meshes.new("t"); tmp.to_mesh(me); tmp.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    for ob in obs:
        bpy.data.objects.remove(ob)
    out = _obj(name, bm)
    for n in names:
        out.data.materials.append(mat(n))
    return out

def finish(ob, sharp_deg=32.0):
    # merge doubles, triangulate later in the exporter; smooth shading with sharp edges by angle
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.01)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.001)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data); bm.free()
    me = ob.data
    for p in me.polygons:
        p.use_smooth = True
    bm = bmesh.new(); bm.from_mesh(me)
    sharp = []
    for e in bm.edges:
        if len(e.link_faces) == 2:
            a, b = e.link_faces
            ang = a.normal.angle(b.normal, 0.0)
            sharp.append(ang > math.radians(sharp_deg) or a.material_index != b.material_index)
        else:
            sharp.append(True)
    bm.to_mesh(me); bm.free()
    attr = me.attributes.get("sharp_edge") or me.attributes.new("sharp_edge", "BOOLEAN", "EDGE")
    for i, s in enumerate(sharp):
        attr.data[i].value = s
    return ob

# a wheel lying in the xz plane at (x, z), its outer face at y = yo (sign gives the side)
def lathe(name, prof, seg, x, z, y_mid, side):
    # prof: [(radius, offset across, outward +)] from inner to outer
    bm = bmesh.new()
    rings = []
    for (r, o) in prof:
        ring = []
        for k in range(seg):
            a = 2 * math.pi * k / seg
            ring.append(bm.verts.new(Vector((x + r * math.cos(a), y_mid + o * side, z + r * math.sin(a)))))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(seg):
            j = (k + 1) % seg
            a, b, c, d = rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]
            if len({a, b, c, d}) == 4 and (a.co - d.co).length + (b.co - c.co).length > 1e-4:
                try: bm.faces.new([a, b, c, d])
                except ValueError: pass
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _obj(name, bm)

def wheel(x, z, y_mid, side, r, w, seg=24, rim_r=None, style="dish"):
    hw = w / 2
    sh = min(r * 0.2, hw * 0.55)
    rr = rim_r or r * 0.62
    tyre = lathe("tyre", [(rr - 1.0, -hw + 1.2), (r - sh, -hw), (r - sh * 0.25, -hw + sh * 0.5), (r, -hw + sh * 1.1),
                          (r, hw - sh * 1.1), (r - sh * 0.25, hw - sh * 0.5), (r - sh, hw), (rr + 0.4, hw - 0.4), (rr, hw - 1.0)],
                 seg, x, z, y_mid, side)
    set_mat(tyre, "tyre")
    if style == "dish":
        rim = lathe("rim", [(rr, hw - 1.0), (rr - 0.8, hw - 0.4), (rr - 1.6, hw - 1.6), (rr * 0.45, hw - 2.4),
                            (rr * 0.32, hw - 1.2), (rr * 0.18, hw - 0.6), (0.01, hw - 0.6)], seg, x, z, y_mid, side)
    else:  # deep steel rim with a big flat hub
        rim = lathe("rim", [(rr, hw - 1.0), (rr - 0.8, hw - 0.4), (rr - 1.2, hw - 2.6), (rr * 0.55, hw - 3.0),
                            (rr * 0.5, hw - 1.4), (0.01, hw - 1.4)], seg, x, z, y_mid, side)
    set_mat(rim, "rim")
    return [tyre, rim]

def export(path, obs):
    for o in bpy.context.scene.objects:
        o.select_set(o in obs)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True, export_normals=True,
                              export_materials="EXPORT")

def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)

# a smooth shell lofted through cross sections, then subdivided. Each section is
# (x, [(y, z), ...]) for the left half (y >= 0) from the bottom centre round to the top centre;
# every section has the same number of points. The right half is mirrored. crease(i) gives a
# crease (0..1) for the lengthwise edge through profile point i (a crisp character line).
def loft(name, sections, levels=2, crease=None, cap=True):
    bm = bmesh.new()
    rings = []
    for x, half in sections:
        full = list(half) + [(-y, z) for (y, z) in reversed(half[1:-1])]
        rings.append([bm.verts.new(Vector((x, y, z))) for (y, z) in full])
    n = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for k in range(n):
            j = (k + 1) % n
            bm.faces.new([a[k], a[j], b[j], b[k]])
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = _obj(name, bm)
    if crease:
        m = len(sections[0][1])
        me = ob.data
        attr = me.attributes.get("crease_edge") or me.attributes.new("crease_edge", "FLOAT", "EDGE")
        for e in me.edges:   # vertices were made ring by ring, n per ring
            ka, kb = e.vertices[0] % n, e.vertices[1] % n
            if ka == kb:
                k = ka if ka < m else n - ka   # mirrored point back to its half index
                attr.data[e.index].value = crease(k)
    if levels:
        md = ob.modifiers.new("ss", "SUBSURF")
        md.levels = levels
        md.render_levels = levels
        _apply(ob)
    return ob
