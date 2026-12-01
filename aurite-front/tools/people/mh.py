# MakeHuman (CC0) base -> Blender: mesh with macro targets, armature from default.mhskel, weights.
import bpy, json, math, os
from mathutils import Vector, Matrix
D = "/home/user/tools/mh/makehuman/data/"

def load_obj():
    V, VT, F = [], [], []
    g = None
    for ln in open(D + "3dobjs/base.obj"):
        if ln.startswith("v "): V.append([float(x) for x in ln.split()[1:4]])
        elif ln.startswith("vt "): VT.append([float(x) for x in ln.split()[1:3]])
        elif ln.startswith("g "): g = ln.split()[1]
        elif ln.startswith("f "):
            idx = [p.split("/") for p in ln.split()[1:]]
            F.append((g, [int(a[0]) - 1 for a in idx], [int(a[1]) - 1 for a in idx]))
    return V, VT, F

def target(path, w, V):
    if w == 0: return
    for ln in open(D + "targets/" + path):
        if ln[0] == "#" or not ln.strip(): continue
        p = ln.split(); i = int(p[0])
        V[i][0] += w * float(p[1]); V[i][1] += w * float(p[2]); V[i][2] += w * float(p[3])

def _lerp3(v, lo, mid, hi):
    # weights for (lo, mid, hi) given v in 0..1 with mid 0.5
    if v < .5: return {lo: 1 - v * 2, mid: v * 2, hi: 0}
    return {lo: 0, mid: 2 - v * 2, hi: v * 2 - 1}

def macro(V, gender=1.0, age=0.5, muscle=0.5, weight=0.5, height=0.5, prop=0.5):
    """age 0..1 with 0.5 = 25 years (young), 1 = 90 (old). Mixes the universal macro targets like MakeHuman."""
    G = {"female": 1 - gender, "male": gender}
    A = {"young": 1.0, "old": 0.0} if age <= .5 else {"young": (1 - age) * 2, "old": age * 2 - 1}
    M = _lerp3(muscle, "minmuscle", "averagemuscle", "maxmuscle")
    W = _lerp3(weight, "minweight", "averageweight", "maxweight")
    for g, gw in G.items():
        for a, aw in A.items():
            for m, mw in M.items():
                for w, ww in W.items():
                    k = gw * aw * mw * ww
                    if k > 1e-4: target("macrodetails/universal-%s-%s-%s-%s.target" % (g, a, m, w), k, V)
                    if k > 1e-4 and height != .5:
                        hv = "maxheight" if height > .5 else "minheight"
                        target("macrodetails/height/%s-%s-%s-%s-%s.target" % (g, a, m, w, hv), k * abs(height - .5) * 2, V)
                    if k > 1e-4 and prop != .5:
                        pv = "idealproportions" if prop > .5 else "uncommonproportions"
                        target("macrodetails/proportions/%s-%s-%s-%s-%s.target" % (g, a, m, w, pv), k * abs(prop - .5) * 2, V)
        for race in ["african", "asian", "caucasian"]:
            for a, aw in A.items():
                target("macrodetails/%s-%s-%s.target" % (race, g, a), gw * aw / 3, V)

def to_bl(p):  # MakeHuman y-up decimetres -> Blender z-up metres
    return Vector((p[0] * .1, -p[2] * .1, p[1] * .1))

def build(name, groups=("body",), **mac):
    V, VT, F = load_obj()
    macro(V, **mac)
    skel = json.load(open(D + "rigs/default.mhskel"))
    def joint(j):
        ids = skel["joints"][j]; s = Vector()
        for i in ids: s += to_bl(V[i])
        return s / len(ids)
    used = sorted({i for g, f, t in F if g in groups for i in f})
    remap = {o: n for n, o in enumerate(used)}
    me = bpy.data.meshes.new(name)
    faces = [[remap[i] for i in f] for g, f, t in F if g in groups]
    me.from_pydata([to_bl(V[i]) for i in used], [], faces)
    uv = me.uv_layers.new(name="UV")
    li = 0
    for g, f, t in F:
        if g not in groups: continue
        for k in t: uv.data[li].uv = VT[k]; li += 1
    gl = me.attributes.new("mhgroup", "INT", "FACE")
    fi = 0
    gid = {g: n for n, g in enumerate(groups)}
    for g, f, t in F:
        if g in groups: gl.data[fi].value = gid[g]; fi += 1
    for p in me.polygons: p.use_smooth = True
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    # armature
    ad = bpy.data.armatures.new(name + "_rig"); arm = bpy.data.objects.new(name + "_rig", ad)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode="EDIT")
    B = skel["bones"]
    for bn, b in B.items():
        eb = ad.edit_bones.new(bn); eb.head = joint(b["head"]); eb.tail = joint(b["tail"])
        if (eb.tail - eb.head).length < 1e-4: eb.tail = eb.head + Vector((0, 0, .01))
        pl = skel["planes"].get(b["rotation_plane"]) if b.get("rotation_plane") else None
        if pl:
            a, c, d = joint(pl[0]), joint(pl[1]), joint(pl[2])
            n = (c - a).cross(d - c)
            if n.length > 1e-6: eb.align_roll(n.normalized())
    for bn, b in B.items():
        if b["parent"]: ad.edit_bones[bn].parent = ad.edit_bones[b["parent"]]
    bpy.ops.object.mode_set(mode="OBJECT")
    W = json.load(open(D + "rigs/default_weights.mhw"))["weights"]
    for bn, lst in W.items():
        vg = ob.vertex_groups.new(name=bn)
        for i, w in lst:
            if i in remap: vg.add([remap[i]], w, "REPLACE")
    ob.parent = arm
    mod = ob.modifiers.new("rig", "ARMATURE"); mod.object = arm
    info = {"joint": joint, "V": V, "remap": remap, "skel": skel}
    return ob, arm, info
