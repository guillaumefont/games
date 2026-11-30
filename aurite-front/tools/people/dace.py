import sys; sys.path.insert(0, "/home/user/tools/people")
import bpy, bmesh, math
from mathutils import Vector
import mh
from chars import *

LOOK = {"skin": "d4a17f", "hair": "8d8f92", "coat": "33404c", "shirt": "26303a", "acc": "d6b054", "iris": "4a5a6a", "moustache": True}

def make(L=LOOK, **mac):
    ob, arm, info = mh.build("body", **mac)
    me = ob.data; B = arm.data.bones
    eL = B["eye.L"].head_local.copy(); eR = B["eye.R"].head_local.copy(); ec = (eL + eR) / 2
    mouth = (B["oris04.L"].head_local.copy() + B["oris04.R"].head_local.copy()) / 2
    neck = B["neck01"].head_local.copy(); headb = B["head"].head_local.copy()
    skin = hexc(L["skin"]); lip = hexc("b8735f"); cheek = hexc("d98f78")
    cols = []
    for v in me.vertices:
        c = Vector(skin)
        dm = ((v.co.x - mouth.x) / .026) ** 2 + ((v.co.z - mouth.z) / .009) ** 2
        if dm < 1 and v.co.y < mouth.y + .012: c = c.lerp(Vector(lip), min(1, (1 - dm) * 2.2))
        for e in (eL, eR):
            dc = (v.co - (e + Vector((math.copysign(.01, e.x), -.01, -.035)))).length
            if dc < .03: c = c.lerp(Vector(cheek), (1 - dc / .03) * .35)
        cols.append(list(c[:3]) + [1])
    paint(me, cols)
    bvh = body_bvh(ob); kd = body_kd(ob)
    hcol = hexc(L["hair"]); dark = [x * .55 for x in hcol[:3]] + [1]
    for e in (eL, eR):
        sx = 1 if e.x > 0 else -1
        pts = [Vector((e.x + sx * (-.016 + .036 * t), e.y, e.z + .021 + .006 * math.sin(math.pi * min(1, t * 1.3)) - .004 * t)) for t in [k / 7 for k in range(8)]]
        b = ribbon("brow", bvh, pts, [.0095 - .005 * (k / 7) ** 1.5 for k in range(8)], .0022, dark); skin_to_body(b, ob, kd)
    # face profile down the middle: nose tip, then the mouth slit (deepest point below it)
    prof = []
    for k in range(120):
        z = ec.z - .02 - k * .001
        h = bvh.ray_cast(Vector((0, -.5, z)), Vector((0, 1, 0)))[0]
        if h: prof.append((z, h.y))
    nose_z = min(prof, key=lambda q: q[1])[0]
    below = [q for q in prof if nose_z - .04 < q[0] < nose_z - .02]
    slit_z = max(below, key=lambda q: q[1])[0]
    mw = .024; mtop = slit_z + .007
    if L.get("moustache"):
        n = 13; pts = []; wd = []
        for k in range(n):
            u = -1 + 2 * k / (n - 1)
            pts.append(Vector((u * (mw + .006), mouth.y, mtop + .004 - .012 * abs(u) ** 2.2)))
            wd.append(.009 * (1 - .5 * abs(u) ** 1.5))
        mu = ribbon("moustache", bvh, pts, wd, .0028, [x * .7 for x in hcol[:3]] + [1], front=Vector((0, -.9, -.44)).normalized()); skin_to_body(mu, ob, kd)
    def scalp(v):
        if wsum(ob, v, HEADB) < .6: return False
        z, y = v.co.z, v.co.y
        if z > ec.z + .045: return True
        if y > ec.y + .1: return z > ec.z - .05 and abs(v.co.x) < .07
        if abs(v.co.x) > .055 and z > ec.z - .012 and y > ec.y + .022: return True
        return z > ec.z + .02 and y > ec.y + .035
    hair = shell(ob, "hair", scalp, .0045, thick=.002, col=hcol,
          colf=lambda co, c: [x * (0.78 + 0.3 * max(0, min(1, (co.z - ec.z) / .1))) for x in c[:3]] + [1])
    smooth_mesh(hair, 2, .3, 10)
    def tunic(v):
        return wsum(ob, v, TORSO) > .45 and wsum(ob, v, HANDS) < .3 and wsum(ob, v, HEADB) < .35 and v.co.z < neck.z + .035
    coat = hexc(L["coat"])
    t = shell(ob, "tunic", tunic, .011, thick=.003, col=coat, colf=lambda co, c: [x * (0.72 + 0.32 * max(0, min(1, (co.z - neck.z + .55) / .55))) for x in c[:3]] + [1])
    sb = smoothed_bvh(ob, 30); drape(t, sb, .009); smooth_mesh(t, 0, .5, 6); remesh_cloth(t, ob, kd, .005, coat, lambda co, c: [x * (0.72 + 0.32 * max(0, min(1, (co.z - neck.z + .55) / .55))) for x in c[:3]] + [1], target=9000)
    npk = lambda v: abs(v.co.x) < .07 and abs(v.co.y - neck.y) < .07
    col_ = neck_ring(ob, neck.z - .012, neck.z + .042, .007, "collar", coat, flare=.003, pick=npk, tilt=.03)
    skin_to_body(col_, ob, kd)
    gold = hexc(L["acc"])
    pass
    pass
    for side in ("L", "R"):
        lo = B["lowerarm02." + side]; w = lo.tail_local.copy()
        cf = ring_around(ob, 0, 0, lambda v: False, 0, name="x") if False else None
    def legs(v): return wsum(ob, v, LEGS) > .6 and v.co.z < neck.z - .45
    tr = shell(ob, "trousers", legs, .007, thick=.002, col=hexc(L["shirt"])); drape(tr, sb, .007); remesh_cloth(tr, ob, kd, .006, hexc(L["shirt"]), target=5000)
    def shoes(v): return wsum(ob, v, ["foot", "toe"]) > .4
    sh = shell(ob, "shoes", shoes, .008, thick=.003, col=hexc("1a1b1e")); smooth_mesh(sh, 6, .5, 4)
    tb = body_bvh(t)
    bm = bmesh.new()
    for k in range(5):
        z = neck.z - .05 - k * .075
        loc, n, i, d = tb.ray_cast(Vector((0, -.5, z)), Vector((0, 1, 0)))
        if loc is None: continue
        bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=.0065, matrix=Matrix.Translation(loc + n * .004) @ Matrix.Diagonal((1, .6, 1, 1)))
    bt = mesh_obj("buttons", bm, gold); skin_to_body(bt, ob, kd)
    for k, rc in enumerate(["a8342a", "2d6fb0", "d6b054"]):
        z = neck.z - .1 - (k // 2) * .016; x = .07 + (k % 2) * .03 - (k // 2) * .015
        loc, n, i, d = tb.ray_cast(Vector((x, -.5, z)), Vector((0, 1, 0)))
        if loc is None: continue
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation(loc + n * .003) @ Matrix.Diagonal((.028, .006, .013, 1)))
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=.0015, segments=2, affect="EDGES")
        rb = mesh_obj("ribbon%d" % k, bm, hexc(rc)); skin_to_body(rb, ob, kd)
    for side in ("L", "R"):
        sh_ = B["upperarm01." + side].head_local.copy(); cl = B["clavicle." + side].head_local.copy()
        mid = sh_.lerp(cl, .3)
        loc, n, i, d = tb.ray_cast(Vector((mid.x, mid.y, mid.z + .3)), Vector((0, 0, -1)))
        if loc is None: continue
        bm = bmesh.new(); ang = math.atan2(sh_.z - cl.z, abs(sh_.x - cl.x))
        bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation(loc + Vector((0, 0, .004))) @ Matrix.Rotation(-ang if side == "L" else ang, 4, "Y") @ Matrix.Diagonal((.1, .065, .016, 1)))
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=.006, segments=3, affect="EDGES")
        ep = mesh_obj("epaulette" + side, bm, gold); skin_to_body(ep, ob, kd)
    # peaked cap sized on the skull
    zb = ec.z + .038
    ring = [v.co for v in me.vertices if abs(v.co.z - zb) < .005 and wsum(ob, v, HEADB) > .6]
    cx = (min(p.x for p in ring) + max(p.x for p in ring)) / 2; cy = (min(p.y for p in ring) + max(p.y for p in ring)) / 2
    rx = (max(p.x for p in ring) - min(p.x for p in ring)) / 2 + .009; ry = (max(p.y for p in ring) - min(p.y for p in ring)) / 2 + .009
    def oval(bm, rad1, rad2, depth, z, tilt=0.0, sy=1.0):
        bmesh.ops.create_cone(bm, cap_ends=True, segments=40, radius1=rad1, radius2=rad2, depth=depth,
            matrix=Matrix.Translation((cx, cy - (1 - sy) * .0, z)) @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Diagonal((1, ry / rx * sy, 1, 1)))
    bm = bmesh.new(); oval(bm, rx, rx * 1.03, .04, zb + .016, -.06)
    cb = mesh_obj("capband", bm, hexc("17181b")); skin_to_body(cb, ob, kd)
    bm = bmesh.new(); oval(bm, rx * 1.03, rx * 1.22, .022, zb + .046, -.1)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=.005, segments=3, affect="EDGES")
    cc = mesh_obj("capcrown", bm, coat); skin_to_body(cc, ob, kd)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=32, radius1=rx * .95, radius2=rx * .95, depth=.005,
        matrix=Matrix.Translation((cx, cy - ry * .78, zb - .004)) @ Matrix.Rotation(.32, 4, "X") @ Matrix.Diagonal((1, .55, 1, 1)))
    for v in bm.verts: v.co.y = min(v.co.y, cy - ry * .78 + .012)
    vi = mesh_obj("visor", bm, hexc("0f1013")); skin_to_body(vi, ob, kd)
    bm = bmesh.new()
    loc = Vector((cx, cy - ry * 1.02, zb + .02))
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=.012, radius2=.012, depth=.004, matrix=Matrix.Translation(loc) @ Matrix.Rotation(math.pi / 2 - .06, 4, "X"))
    bg = mesh_obj("badge", bm, gold); skin_to_body(bg, ob, kd)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=24, radius1=rx * 1.0, radius2=rx * 1.0, depth=.004, matrix=Matrix.Translation((cx, cy, zb + .036)) @ Matrix.Diagonal((1, ry / rx, 1, 1)))
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if abs(f.normal.z) > .5], context="FACES_ONLY")
    gt = mesh_obj("captrim", bm, gold); skin_to_body(gt, ob, kd)
    hide_under(ob, [tunic, legs, shoes])
    eyes(info, arm, L["iris"])
    return ob, arm, info

if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob, arm, info = make(gender=1, age=.76, muscle=.62, weight=.58)
    sc = bpy.context.scene
    # quick look material: vertex colour
    mat = bpy.data.materials.new("vc"); mat.use_nodes = True
    nt = mat.node_tree; bsdf = nt.nodes["Principled BSDF"]; ca = nt.nodes.new("ShaderNodeVertexColor"); ca.layer_name = "Col"
    nt.links.new(ca.outputs[0], bsdf.inputs["Base Color"]); bsdf.inputs["Roughness"].default_value = .6
    for o in sc.objects:
        if o.type == "MESH": o.data.materials.append(mat)
    from rigutil import rot_world
    for sd, sg in (("L", 1), ("R", -1)):
        rot_world(arm, "upperarm01." + sd, (0, 1, 0), sg * 48); rot_world(arm, "lowerarm01." + sd, (1, 0, 0), 0)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
    h = arm.data.bones["head"].head_local.copy()
    cam.location = (h.x + .35, h.y - 1.0, h.z - .05); cam.data.lens = 60
    d = (h + Vector((0, 0, -.12))) - cam.location; cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    for nm, rot, e, c in (("key", (50, 0, 35), 3.5, (1, .95, .88)), ("rim", (70, 0, 200), 2.5, (.6, .75, 1))):
        l = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN")); sc.collection.objects.link(l)
        l.rotation_euler = [math.radians(a) for a in rot]; l.data.energy = e; l.data.color = c
    sc.render.engine = "CYCLES"; sc.cycles.samples = 24; w = bpy.data.worlds.new("w"); sc.world = w; w.color = (.12, .12, .15)
    sc.render.resolution_x = 700; sc.render.resolution_y = 800
    sc.view_settings.view_transform = "AgX"
    sc.render.filepath = sys.argv[-1]
    bpy.ops.render.render(write_still=True)
