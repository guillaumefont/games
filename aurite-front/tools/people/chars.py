# Aurite people: scripted characters on the MakeHuman CC0 base (mh.py). Everything is vertex coloured, no textures.
import bpy, bmesh, math, json
from mathutils import Vector, Matrix
import mh
from rigutil import *
D = mh.D

def hexc(h, a=1.0):
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c] + [a]

def wsum(ob, v, names):
    s = 0.0
    for g in v.groups:
        n = ob.vertex_groups[g.group].name
        if any(n.startswith(p) for p in names): s += g.weight
    return s

TORSO = ["spine", "clavicle", "shoulder", "breast", "pelvis", "upperarm", "lowerarm", "neck01", "root"]
LEGS = ["upperleg", "lowerleg", "pelvis", "root"]
HEADB = ["head", "neck03", "special", "temporalis", "oculi", "levator", "orbicularis", "eye", "jaw", "oris", "risorius", "tongue", "neck02"]
HANDS = ["wrist", "finger", "metacarpal"]

def paint(me, cols):
    """cols: per-vertex RGBA list -> COLOR point attribute"""
    a = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, c in enumerate(cols): a.data[i].color = c

def shell(src, name, pick, off, thick=0.0, col=None, colf=None):
    """Copies the faces of src whose every vertex passes pick(v), pushed out along the normals by off (m)."""
    me = src.data
    keep = [p for p in me.polygons if all(pick(me.vertices[i]) for i in p.vertices)]
    vids = sorted({i for p in keep for i in p.vertices}); rm = {o: n for n, o in enumerate(vids)}
    nm = bpy.data.meshes.new(name)
    nm.from_pydata([me.vertices[i].co + me.vertices[i].normal * off for i in vids], [], [[rm[i] for i in p.vertices] for p in keep])
    for p in nm.polygons: p.use_smooth = True
    ob = bpy.data.objects.new(name, nm); bpy.context.scene.collection.objects.link(ob)
    for vg in src.vertex_groups: ob.vertex_groups.new(name=vg.name)
    for i in vids:
        for g in me.vertices[i].groups: ob.vertex_groups[g.group].add([rm[i]], g.weight, "REPLACE")
    if col: paint(nm, [col] * len(vids) if colf is None else [colf(nm.vertices[k].co, col) for k in range(len(vids))])
    if thick > 0:
        s = ob.modifiers.new("thick", "SOLIDIFY"); s.thickness = thick; s.offset = -1; s.use_rim = True
    ob.parent = src.parent
    m = ob.modifiers.new("rig", "ARMATURE"); m.object = src.parent
    return ob

def rigid(name, bm, arm, bone, col):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for p in me.polygons: p.use_smooth = True
    paint(me, [col] * len(me.vertices) if not isinstance(col, list) or len(col) != len(me.vertices) else col)
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    vg = ob.vertex_groups.new(name=bone); vg.add(list(range(len(me.vertices))), 1.0, "REPLACE")
    ob.parent = arm; m = ob.modifiers.new("rig", "ARMATURE"); m.object = arm
    return ob

def fit_proxy(info, path, scale_axes=True):
    """MakeHuman .mhclo fitting (eyes): each proxy vertex = 3 weighted base vertices + scaled offset."""
    V = info["V"]; lines = open(path).read().split("\n")
    sc = {}; refs = []; objf = None; on = False
    for ln in lines:
        p = ln.split()
        if not p or p[0] == "#": continue
        if p[0] in ("x_scale", "y_scale", "z_scale"): sc[p[0][0]] = (int(p[1]), int(p[2]), float(p[3]))
        elif p[0] == "obj_file": objf = p[1]
        elif p[0] == "verts": on = True; continue
        elif on and len(p) == 9: refs.append(p)
        elif on and p[0] in ("delete_verts",): on = False
    def s(ax, k):
        a, b, d = sc[ax]; return abs(V[a][k] - V[b][k]) / d
    sx, sy, sz = s("x", 0), s("y", 1), s("z", 2)
    pos = []
    for r in refs:
        a, b, c = int(r[0]), int(r[1]), int(r[2]); w = [float(x) for x in r[3:6]]; o = [float(x) for x in r[6:9]]
        pos.append([w[0] * V[a][k] + w[1] * V[b][k] + w[2] * V[c][k] + o[k] * (sx, sy, sz)[k] for k in range(3)])
    import os
    F = []
    for ln in open(os.path.join(os.path.dirname(path), objf)):
        if ln.startswith("f "): F.append([int(q.split("/")[0]) - 1 for q in ln.split()[1:]])
    return [mh.to_bl(p) for p in pos], F

def eyes(info, arm, iris="3a2a1e"):
    pts, F = fit_proxy(info, D + "eyes/high-poly/high-poly.mhclo")
    me = bpy.data.meshes.new("eyes"); me.from_pydata(pts, [], F)
    for p in me.polygons: p.use_smooth = True
    ob = bpy.data.objects.new("eyes", me); bpy.context.scene.collection.objects.link(ob)
    cols = []
    for side in ("L", "R"): pass
    eL = arm.data.bones["eye.L"].head_local.copy(); eR = arm.data.bones["eye.R"].head_local.copy()
    vgL = ob.vertex_groups.new(name="eye.L"); vgR = ob.vertex_groups.new(name="eye.R")
    for v in me.vertices:
        c = eL if (v.co - eL).length < (v.co - eR).length else eR
        (vgL if c is eL else vgR).add([v.index], 1.0, "REPLACE")
        d = (v.co - c); d.normalize()
        f = -d.y  # facing forward (-Y)
        if f > .955: col = hexc("0a0a0c")
        elif f > .86: col = hexc(iris)
        elif f > .845: col = hexc("1a1410")
        else: col = hexc("e9e4dc")
        cols.append(col)
    paint(me, cols)
    ob.parent = arm; m = ob.modifiers.new("rig", "ARMATURE"); m.object = arm
    return ob

from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

def smooth_mesh(ob, iters=8, fac=.5, boundary=6):
    """Irons out anatomy under cloth (iters) and straightens the zigzag edge left by picking whole faces (boundary)."""
    bm = bmesh.new(); bm.from_mesh(ob.data)
    inner = [v for v in bm.verts if not v.is_boundary]
    for _ in range(iters):
        bmesh.ops.smooth_vert(bm, verts=inner, factor=fac, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bnd = [v for v in bm.verts if v.is_boundary]
    for _ in range(boundary):
        new = {}
        for v in bnd:
            nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
            if len(nb) == 2: new[v] = v.co * .4 + (nb[0].co + nb[1].co) * .3
        for v, c in new.items(): v.co = c
    bm.to_mesh(ob.data); bm.free()

def body_kd(body):
    me = body.data; kd = KDTree(len(me.vertices))
    for v in me.vertices: kd.insert(v.co, v.index)
    kd.balance(); return kd

def skin_to_body(acc, body, kd=None):
    """Gives an accessory (built at rest) the weights of the nearest body vertex, then binds it to the rig."""
    kd = kd or body_kd(body); bme = body.data
    acc.vertex_groups.clear()
    for vg in body.vertex_groups: acc.vertex_groups.new(name=vg.name)
    for v in acc.data.vertices:
        co, i, d = kd.find(v.co)
        for g in bme.vertices[i].groups: acc.vertex_groups[g.group].add([v.index], g.weight, "REPLACE")
    acc.parent = body.parent
    if "rig" not in acc.modifiers:
        m = acc.modifiers.new("rig", "ARMATURE"); m.object = body.parent

def mesh_obj(name, bm, col):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for p in me.polygons: p.use_smooth = True
    paint(me, [col] * len(me.vertices))
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob); return ob

def body_bvh(body):
    me = body.data
    return BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [list(p.vertices) for p in me.polygons])

def ribbon(name, bvh, pts, widths, lift, col, front=Vector((0, -1, 0))):
    """A strip laid on the skin through pts (cast from the front), width per point, raised by lift: brows, scars, straps."""
    bm = bmesh.new(); rows = []
    hits = []
    for p in pts:
        loc, n, i, d = bvh.ray_cast(p + front * .3, -front)
        if loc is None: loc, n = p, front
        hits.append((loc, n))
    for k, (loc, n) in enumerate(hits):
        a = hits[max(0, k - 1)][0]; b = hits[min(len(hits) - 1, k + 1)][0]
        t = (b - a).normalized(); s = n.cross(t).normalized()
        w = widths[k] / 2; c = loc + n * lift
        rows.append((bm.verts.new(c + s * w), bm.verts.new(c - s * w), bm.verts.new(c + n * lift * .8)))
    for k in range(len(rows) - 1):
        a, b = rows[k], rows[k + 1]
        bm.faces.new((a[0], b[0], b[2], a[2])); bm.faces.new((a[2], b[2], b[1], a[1]))
    bm.normal_update()
    for f in bm.faces:
        if f.normal.dot(front) < 0: f.normal_flip()
    return mesh_obj(name, bm, col)

def ring_around(body, z0, z1, pick, grow, segs=24, name="ring", col=None, rows=4, flare=0.0):
    """A sleeve fitted around the body between heights z0..z1 (collars, cuffs, belts): radius per angle from the body."""
    me = body.data
    vs = [v.co for v in me.vertices if z0 - .01 <= v.co.z <= z1 + .01 and pick(v)]
    cx = sum(v.x for v in vs) / len(vs); cy = sum(v.y for v in vs) / len(vs)
    bm = bmesh.new(); grid = []
    for r in range(rows):
        z = z0 + (z1 - z0) * r / (rows - 1); row = []
        near = [v for v in vs if abs(v.z - z) < (z1 - z0) / rows + .006] or vs
        for s in range(segs):
            a = 2 * math.pi * s / segs; d = Vector((math.cos(a), math.sin(a), 0))
            rad = max([(v.x - cx) * d.x + (v.y - cy) * d.y for v in near] + [.01])
            rad += grow + flare * r / (rows - 1)
            row.append(bm.verts.new((cx + d.x * rad, cy + d.y * rad, z)))
        grid.append(row)
    for r in range(rows - 1):
        for s in range(segs):
            bm.faces.new((grid[r][s], grid[r][(s + 1) % segs], grid[r + 1][(s + 1) % segs], grid[r + 1][s]))
    ob = mesh_obj(name, bm, col)
    m = ob.modifiers.new("thick", "SOLIDIFY"); m.thickness = .003; m.offset = 1
    return ob

def clear_body(cloth, bvh, off):
    """After smoothing, pushes cloth back out so it stays at least off above the skin."""
    for v in cloth.data.vertices:
        loc, n, i, d = bvh.find_nearest(v.co)
        if loc is None: continue
        dv = v.co - loc
        if dv.dot(n) < off: v.co = loc + n * off + (dv - n * dv.dot(n)) * 0

def hide_under(body, picks):
    """Removes body faces covered by clothes (so skin never pokes through when posed)."""
    bm = bmesh.new(); bm.from_mesh(body.data); bm.verts.ensure_lookup_table()
    me = body.data
    dead = [f for f in bm.faces if all(any(p(me.vertices[v.index]) for p in picks) for v in f.verts)]
    bmesh.ops.delete(bm, geom=dead, context="FACES_ONLY")
    bm.to_mesh(me); bm.free()

def neck_ring(body, z0, z1, grow, name, col, rows=4, flare=0.0, segs=28, pick=None, tilt=0.0):
    me = body.data; bm = bmesh.new(); grid = []
    for r in range(rows):
        z = z0 + (z1 - z0) * r / (rows - 1)
        vs = [v.co for v in me.vertices if abs(v.co.z - z) < .007 and (pick is None or pick(v))]
        cx = (min(p.x for p in vs) + max(p.x for p in vs)) / 2; cy = (min(p.y for p in vs) + max(p.y for p in vs)) / 2
        rx = (max(p.x for p in vs) - min(p.x for p in vs)) / 2 + grow + flare * r / (rows - 1)
        ry = (max(p.y for p in vs) - min(p.y for p in vs)) / 2 + grow + flare * r / (rows - 1)
        grid.append([bm.verts.new((cx + rx * math.cos(2 * math.pi * s / segs), cy + ry * math.sin(2 * math.pi * s / segs), z - tilt * (1 - math.sin(2 * math.pi * s / segs)) / 2)) for s in range(segs)])
    for r in range(rows - 1):
        for s in range(segs):
            bm.faces.new((grid[r][s], grid[r][(s + 1) % segs], grid[r + 1][(s + 1) % segs], grid[r + 1][s]))
    ob = mesh_obj(name, bm, col)
    m = ob.modifiers.new("thick", "SOLIDIFY"); m.thickness = .003; m.offset = 1
    return ob

def smoothed_bvh(body, iters=25, radius=.022):
    """The body with anatomy ironed out: spatial averaging (catches detached details like nipples), then topological."""
    me = body.data
    pts = [v.co.copy() for v in me.vertices]
    for _ in range(2):
        kd = KDTree(len(pts))
        for i, p in enumerate(pts): kd.insert(p, i)
        kd.balance()
        new = []
        for p in pts:
            near = kd.find_range(p, radius)
            new.append(sum((c for c, i, d in near), Vector()) / len(near))
        pts = new
    polys = [list(p.vertices) for p in me.polygons]
    return BVHTree.FromPolygons(pts, polys)

def conform(cloth, sbvh, off):
    """Lays the cloth on the smoothed body at a fixed height: no anatomy under the fabric."""
    for v in cloth.data.vertices:
        loc, n, i, d = sbvh.find_nearest(v.co)
        if loc is not None: v.co = loc + n * off

def drape(cloth, sbvh, off, rounds=8):
    """Relax + re-project: cloth sits on the smoothed body with evenly spread vertices (no folded slivers)."""
    for _ in range(rounds):
        conform(cloth, sbvh, off); smooth_mesh(cloth, 2, .5, 2)
    conform(cloth, sbvh, off)

def apply_mods(ob, keep=("rig",)):
    bpy.context.view_layer.objects.active = ob
    for m in list(ob.modifiers):
        if m.name in keep: continue
        with bpy.context.temp_override(object=ob, active_object=ob):
            bpy.ops.object.modifier_apply(modifier=m.name)

def remesh_cloth(cloth, body, kd, voxel=.005, col=None, colf=None, smooth=2, target=None):
    """Rebuilds a garment as an even, closed skin (voxel remesh), then skins it to the body again."""
    rig = cloth.modifiers.get("rig")
    if rig: cloth.modifiers.remove(rig)
    th = cloth.modifiers.get("thick")
    if th is None: th = cloth.modifiers.new("thick", "SOLIDIFY"); th.offset = -1
    th.thickness = max(th.thickness, voxel * 2.2)
    r = cloth.modifiers.new("remesh", "REMESH"); r.mode = "VOXEL"; r.voxel_size = voxel; r.use_smooth_shade = True
    apply_mods(cloth, keep=())
    if smooth: smooth_mesh(cloth, smooth, .5, 0)
    if target and len(cloth.data.polygons) > target:
        d = cloth.modifiers.new("dec", "DECIMATE"); d.ratio = target / len(cloth.data.polygons); apply_mods(cloth, keep=())
    for p in cloth.data.polygons: p.use_smooth = True
    me = cloth.data
    if col is not None:
        paint(me, [col if colf is None else colf(v.co, col) for v in me.vertices])
    skin_to_body(cloth, body, kd)
    return cloth
