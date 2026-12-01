import sys; sys.path.insert(0, "/home/user/tools/people")
# The briefing cast on the MakeHuman CC0 base: one face/body recipe, hair styles and outfits picked per speaker.
import bpy, bmesh, math
from mathutils import Vector, Matrix
import mh
from chars import *

CAST = {
    "roe": {"mac": dict(gender=1, age=.7, muscle=.5, weight=.55), "skin": "e2bba6", "lip": "c79080", "iris": "5a6f86",
            "hair": ("swept", "c9ccd1"), "outfit": "suit", "coat": "2a3a5c", "shirt": "eef1f4", "acc": "b0242a"},
    "quill": {"mac": dict(gender=0, age=.55, muscle=.45, weight=.45), "skin": "c99273", "lip": "a8604f", "iris": "4a3020",
              "hair": ("curly", "4a3020"), "outfit": "field", "coat": "56603e", "shirt": "d9c9a6", "acc": "2c2420",
              "specs": True, "phones": True},
    "harrow": {"mac": dict(gender=0, age=.62, muscle=.6, weight=.45), "skin": "e0b08e", "lip": "b9786a", "iris": "4a6a5a",
               "hair": ("tied", "2a2420"), "outfit": "field", "coat": "4c573a", "shirt": "38412b", "acc": "d6b054", "beret": "2b3a52"},
    "brann": {"mac": dict(gender=1, age=.85, muscle=.75, weight=.75), "skin": "c99a7c", "lip": "a8705c", "iris": "4a3a2a",
              "hair": ("bald", "d8d4cc"), "beard": "d8d4cc", "outfit": "apron", "coat": "4a3426", "shirt": "6c4a34", "acc": "e8742c", "soot": True},
    "vey": {"mac": dict(gender=0, age=.55, muscle=.65, weight=.4), "skin": "e3b897", "lip": "b06a5a", "iris": "3a5a3a",
            "hair": ("short", "a8342a"), "outfit": "field", "coat": "3a2a24", "shirt": "5a2a22", "acc": "e0782e", "scarf": "e0782e", "freckles": True},
    "cantor": {"mac": dict(gender=0, age=.58, muscle=.4, weight=.38), "skin": "c9c2aa", "lip": "8a7e76", "iris": "8dffad",
               "hair": ("hood", "343a31"), "outfit": "robe", "coat": "343a31", "shirt": "2a2e28", "acc": "8dffad", "crystals": True},
}

def make(who):
    S = CAST[who]
    ob, arm, info = mh.build("body", **S["mac"])
    me = ob.data; B = arm.data.bones
    eL = B["eye.L"].head_local.copy(); eR = B["eye.R"].head_local.copy(); ec = (eL + eR) / 2
    mouth = (B["oris04.L"].head_local.copy() + B["oris04.R"].head_local.copy()) / 2
    neck = B["neck01"].head_local.copy()
    skin = Vector(hexc(S["skin"])); lip = Vector(hexc(S["lip"])); cheek = skin.lerp(Vector(hexc("d06a5a")), .35)
    soot = Vector(hexc("3a3430")); fr = Vector(hexc("a0603a"))
    cols = []
    for v in me.vertices:
        c = Vector(skin)
        dm = ((v.co.x - mouth.x) / .025) ** 2 + ((v.co.z - mouth.z) / .0085) ** 2
        if dm < 1 and v.co.y < mouth.y + .012: c = c.lerp(lip, min(.6, (1 - dm) * 1.5))
        for e in (eL, eR):
            dc = (v.co - (e + Vector((math.copysign(.01, e.x), -.01, -.035)))).length
            if dc < .03: c = c.lerp(cheek, (1 - dc / .03) * .3)
            if S.get("freckles") and dc < .035 and math.sin(v.co.x * 900) * math.sin(v.co.z * 1100) > .7: c = c.lerp(fr, .35)
        if S.get("soot") and v.co.z > mouth.z - .03:
            n = math.sin(v.co.x * 140 + 1.3) * math.sin(v.co.z * 120) + math.sin(v.co.x * 61 - v.co.z * 77)
            if n > .9: c = c.lerp(soot, min(.45, (n - .9) * .6))
        if S.get("crystals"):  # pale, a faint green vein under the skin near the crystals
            dv = (v.co - (eL + Vector((.03, -.005, -.02)))).length
            if dv < .04: c = c.lerp(Vector(hexc("9bbfa6")), (1 - dv / .04) * .5)
        cols.append(list(c[:3]) + [1])
    paint(me, cols)
    bvh = body_bvh(ob); kd = body_kd(ob); sb = smoothed_bvh(ob, 30, .075 if S["mac"]["gender"] < .5 else .022)
    hcol = hexc(S["hair"][1]); style = S["hair"][0]
    browc = [x * .6 for x in hcol[:3]] + [1] if style != "hood" else hexc("2a2622")
    fem = S["mac"]["gender"] < .5
    for e in (eL, eR):
        sx = 1 if e.x > 0 else -1
        arch = .007 if fem else .005
        pts = [Vector((e.x + sx * (-.016 + .036 * t), e.y, e.z + .022 + arch * math.sin(math.pi * min(1, t * 1.3)) - .003 * t)) for t in [k / 7 for k in range(8)]]
        wd = [(.006 if fem else .0085) - .004 * (k / 7) ** 1.5 for k in range(8)]
        b = ribbon("brow", bvh, pts, wd, .002, browc); skin_to_body(b, ob, kd)
    def scalp(v, low=0.0):
        if wsum(ob, v, HEADB) < .6: return False
        z, y = v.co.z, v.co.y
        if z > ec.z + .045: return True
        if y > ec.y + .1: return z > ec.z - .06 - low and abs(v.co.x) < .07 + low
        if abs(v.co.x) > .055 and z > ec.z - .012 - low and y > ec.y + .022: return True
        return z > ec.z + .02 and y > ec.y + .035
    def hshade(co, c, k=1.0):
        k *= 0.8 + 0.28 * max(0, min(1, (co.z - ec.z) / .1))
        k *= 1 + .07 * math.sin(co.y * 260 + co.x * 90) * math.sin(co.x * 170 - co.z * 60)
        return [x * k for x in c[:3]] + [1]
    hair = None
    if style == "swept":
        part = .028
        def cf(co, c):
            k = .7 if (co.z > ec.z + .05 and abs(co.x - part) < .005 and co.y < ec.y + .09) else 1
            return hshade(co, c, k)
        hair = shell(ob, "hair", scalp, .007, thick=.002, col=hcol, colf=cf)
        for v in hair.data.vertices:
            top = max(0, min(1, (v.co.z - (ec.z + .03)) / .06)); front = max(0, min(1, (ec.y + .07 - v.co.y) / .07))
            push = top * ((.004 if v.co.x < part else .0015) + .007 * front)
            v.co.z += push * .8; v.co.y -= push * .35 * front
            if v.co.z > ec.z + .05 and abs(v.co.x - part) < .004 and v.co.y < ec.y + .09: v.co.z -= .002
    elif style == "curly":
        hair = shell(ob, "hair", lambda v: scalp(v, .03), .012, thick=.002, col=hcol, colf=hshade)
        bm = bmesh.new(); import random; rnd = random.Random(5); taken = []
        hv = [(v.co.copy(), v.normal.copy()) for v in hair.data.vertices]
        rnd.shuffle(hv)
        for co, n in hv:
            if any((co - t).length < .014 for t in taken): continue
            taken.append(co); r = .011 + rnd.random() * .005
            bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r, matrix=Matrix.Translation(co + n * .004))
        cu = mesh_obj("curls", bm, hcol)
        paint(cu.data, [hshade(v.co, hcol) for v in cu.data.vertices]); skin_to_body(cu, ob, kd)
    elif style in ("tied", "short"):
        hair = shell(ob, "hair", scalp, .006 if style == "tied" else .008, thick=.002, col=hcol, colf=hshade)
        if style == "short":  # choppy tufts swept back and to one side
            bm = bmesh.new(); import random; rnd = random.Random(9); taken = []
            hv = [(v.co.copy(), v.normal.copy()) for v in hair.data.vertices]; rnd.shuffle(hv)
            for co, n in hv:
                if any((co - t).length < .016 for t in taken): continue
                taken.append(co)
                d = (Vector((-.4, .8, -.5)) - n * n.dot(Vector((-.4, .8, -.5)))).normalized()
                q = d.to_track_quat("Y", "Z").to_matrix().to_4x4()
                r = .011 + rnd.random() * .004
                bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r, matrix=Matrix.Translation(co + n * .003 + d * .006) @ q @ Matrix.Diagonal((1, 2.2, .55, 1)))
            tu = mesh_obj("tufts", bm, hcol)
            paint(tu.data, [hshade(v.co, hcol) for v in tu.data.vertices]); skin_to_body(tu, ob, kd)
    if hair is not None: smooth_mesh(hair, 2, .3, 10)
    if style == "tied":  # a low bun at the back
        hb = B["head"].head_local.copy()
        back = max((v.co for v in me.vertices if wsum(ob, v, HEADB) > .6 and abs(v.co.x) < .02 and abs(v.co.z - (ec.z - .01)) < .01), key=lambda p: p.y)
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=.032, matrix=Matrix.Translation(back + Vector((0, .022, -.005))) @ Matrix.Diagonal((1.1, .85, .9, 1)))
        bn = mesh_obj("bun", bm, [x * .85 for x in hcol[:3]] + [1]); skin_to_body(bn, ob, kd)
    if style == "bald":  # a grey fringe round the back of the head
        fringe = shell(ob, "fringe", lambda v: wsum(ob, v, HEADB) > .6 and ec.z - .03 < v.co.z < ec.z + .025 and v.co.y > ec.y + .055, .004, thick=.002, col=hcol, colf=hshade)
        smooth_mesh(fringe, 2, .3, 10)
    if S.get("beard"):
        bc = hexc(S["beard"])
        def beard(v):
            if wsum(ob, v, HEADB) < .6: return False
            co = v.co
            if co.y > ec.y + .055 or co.z > ec.z - .045 or co.z < neck.z + .015: return False
            if abs(co.x - mouth.x) < .03 and abs(co.z - mouth.z) < .011 and co.y < mouth.y + .02: return False  # lips stay clear
            return abs(co.x) < .075
        bd = shell(ob, "beard", beard, .005, thick=.002, col=bc, colf=lambda co, c: hshade(co, c, .9))
        for v in bd.data.vertices:
            v.co += (v.normal if v.normal.length else Vector((0, -1, 0))) * (.003 * (1 + math.sin(v.co.x * 400) * math.sin(v.co.z * 380)))
        smooth_mesh(bd, 2, .3, 10)
    # ---- clothes
    def torso(v):
        return wsum(ob, v, TORSO) > .45 and wsum(ob, v, HANDS) < .3 and wsum(ob, v, HEADB) < .35 and v.co.z < neck.z + .035
    coat = hexc(S["coat"]); shirt = hexc(S["shirt"]); acc = hexc(S["acc"])
    shade = lambda co, c: [x * (0.74 + 0.3 * max(0, min(1, (co.z - neck.z + .55) / .55))) for x in c[:3]] + [1]
    npk = lambda v: abs(v.co.x) < .07 and abs(v.co.y - neck.y) < .07
    out = S["outfit"]
    if out == "suit":
        sh = shell(ob, "shirt", torso, .008, thick=.002, col=shirt, colf=shade)
        drape(sh, sb, .007); smooth_mesh(sh, 0, .5, 6); remesh_cloth(sh, ob, kd, .006, shirt, shade, target=2000)
        vb = neck.z - .30; vt = neck.z + .04; front_y = neck.y - .02
        def vneck(co):
            if co.y > front_y or co.z < vb or co.z > vt: return False
            return abs(co.x) < .012 + .075 * (co.z - vb) / (vt - vb)
        jk = shell(ob, "jacket", lambda v: torso(v) and not vneck(v.co), .014, thick=.003, col=coat, colf=shade)
        drape(jk, sb, .013); smooth_mesh(jk, 0, .5, 6); remesh_cloth(jk, ob, kd, .005, coat, shade, target=4000)
        bm = bmesh.new(); bm.from_mesh(jk.data)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if vneck(f.calc_center_median())], context="FACES")
        bm.to_mesh(jk.data); bm.free()
        jb = body_bvh(jk); shb = body_bvh(sh)
        lap = [min(1, x * 1.3) for x in coat[:3]] + [1]
        for sx in (1, -1):
            pts = []; wd = []
            for k in range(12):
                t = k / 11; z = vt - .05 - (vt - vb - .05) * t
                x = sx * (.012 + .075 * (z - vb) / (vt - vb) + .014)
                h = jb.ray_cast(Vector((x, -.6, z)), Vector((0, 1, 0)))[0]
                if h is None: continue
                pts.append(h); wd.append(.03 - .018 * t)
            if len(pts) > 2: skin_to_body(ribbon("lapel", jb, pts, wd, .005, lap), ob, kd)
        for k in range(2):
            h = jb.ray_cast(Vector((.03, -.6, vb - .02 - k * .09)), Vector((0, 1, 0)))
            if h[0] is None: continue
            bm = bmesh.new()
            bmesh.ops.create_cone(bm, cap_ends=True, segments=14, radius1=.008, radius2=.008, depth=.003, matrix=Matrix.Translation(h[0] + h[1] * .004) @ Matrix.Rotation(math.pi / 2, 4, "X"))
            skin_to_body(mesh_obj("button", bm, hexc("15192a")), ob, kd)
        cl = neck_ring(ob, neck.z - .015, neck.z + .026, .006, "collar", shirt, flare=.004, pick=npk, tilt=.045)
        _open_front(cl, .011)
        skin_to_body(cl, ob, kd)
        red = acc; pts = [Vector((0, neck.y - .2, neck.z - .025 - k * .03)) for k in range(11)]
        skin_to_body(ribbon("tie", shb, pts, [.02 + .02 * (k / 10) for k in range(11)], .004, red), ob, kd)
        loc, n, i, d = shb.ray_cast(Vector((0, -.5, neck.z - .028)), Vector((0, 1, 0)))
        if loc is not None:
            bm = bmesh.new()
            bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=.012, matrix=Matrix.Translation(loc + n * .008) @ Matrix.Diagonal((1.15, .7, 1, 1)))
            skin_to_body(mesh_obj("knot", bm, [x * .8 for x in red[:3]] + [1]), ob, kd)
        loc, n, i, d = jb.ray_cast(Vector((.075, -.5, neck.z - .1)), Vector((0, 1, 0)))
        if loc is not None:
            bm = bmesh.new()
            bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=.007, radius2=.007, depth=.003, matrix=Matrix.Translation(loc + n * .005) @ Matrix.Rotation(math.pi / 2, 4, "X"))
            skin_to_body(mesh_obj("pin", bm, hexc("d6b054")), ob, kd)
    elif out == "field":
        # a field jacket closed to the throat, a stand collar, chest pockets, epaulette tabs
        sh = shell(ob, "jacket", torso, .013, thick=.003, col=coat, colf=shade)
        drape(sh, sb, .012); smooth_mesh(sh, 0, .5, 6); remesh_cloth(sh, ob, kd, .005, coat, shade, target=4500)
        jb = body_bvh(sh)
        cl = neck_ring(ob, neck.z - .012, neck.z + .03, .009, "collar", [x * .85 for x in coat[:3]] + [1], flare=.006, pick=npk, tilt=.03)
        skin_to_body(cl, ob, kd)
        # placket down the middle
        pts = [Vector((0, -.5, neck.z - .02 - k * .035)) for k in range(10)]
        skin_to_body(ribbon("placket", jb, pts, [.016] * 10, .003, [x * .8 for x in coat[:3]] + [1]), ob, kd)
        for sx in (1, -1):
            loc, n, i, d = jb.ray_cast(Vector((sx * .07, -.6, neck.z - .13)), Vector((0, 1, 0)))
            if loc is None: continue
            bm = bmesh.new()
            bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation(loc + n * .004) @ Matrix.Diagonal((.055, .008, .05, 1)))
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=.002, segments=2, affect="EDGES")
            skin_to_body(mesh_obj("pocket", bm, [x * 1.12 for x in coat[:3]] + [1]), ob, kd)
            if S.get("beret"):  # officer's brass buttons on the pockets
                bm = bmesh.new()
                bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=6, radius=.005, matrix=Matrix.Translation(loc + n * .01 + Vector((0, 0, .018))))
                skin_to_body(mesh_obj("pbtn", bm, acc), ob, kd)
        if S.get("scarf"):
            sc = neck_ring(ob, neck.z - .03, neck.z + .035, .02, "scarf", hexc(S["scarf"]), flare=.008, pick=npk, rows=5)
            for v in sc.data.vertices: v.co.z += .004 * math.sin(math.atan2(v.co.y, v.co.x) * 5)
            skin_to_body(sc, ob, kd)
            pts = [Vector((-.035, -.5, neck.z - .04 - k * .03)) for k in range(5)]
            skin_to_body(ribbon("scarftail", jb, pts, [.04 - .005 * k for k in range(5)], .008, [x * .85 for x in hexc(S["scarf"])[:3]] + [1]), ob, kd)
    elif out == "apron":
        sh = shell(ob, "shirt", torso, .01, thick=.002, col=shirt, colf=shade)
        drape(sh, sb, .009); smooth_mesh(sh, 0, .5, 6); remesh_cloth(sh, ob, kd, .006, shirt, shade, target=3500)
        cl = neck_ring(ob, neck.z - .015, neck.z + .02, .008, "collar", [x * .85 for x in shirt[:3]] + [1], flare=.004, pick=npk)
        skin_to_body(cl, ob, kd)
        leather = hexc(S["coat"])
        bm = bmesh.new(); grid = []
        nx, nz = 12, 20
        for j in range(nz):
            z = neck.z - .1 - j * .65 / (nz - 1); row = []
            hw = .1 + .04 * j / (nz - 1)
            for i in range(nx):
                x = -hw + 2 * hw * i / (nx - 1)
                loc, n, fi, d = sb.ray_cast(Vector((x, -.6, z)), Vector((0, 1, 0)))
                if loc is None: loc, n = Vector((x, neck.y - .12, z)), Vector((0, -1, 0))
                row.append(bm.verts.new(loc + n * .022 + Vector((0, -.01 * j / nz, 0))))
            grid.append(row)
        for j in range(nz - 1):
            for i in range(nx - 1): bm.faces.new((grid[j][i], grid[j + 1][i], grid[j + 1][i + 1], grid[j][i + 1]))
        lc = lambda co, c: [x * (0.8 + .12 * math.sin(co.z * 90) * math.sin(co.x * 70)) for x in c[:3]] + [1]
        ap = mesh_obj("apron", bm, leather); paint(ap.data, [lc(v.co, leather) for v in ap.data.vertices])
        _thick(ap, .005); skin_to_body(ap, ob, kd)
        abv = body_bvh(sh)
        for sx in (1, -1):  # straps up to the neck
            pts = [Vector((sx * (.085 - .012 * k), -.5, neck.z - .11 + .025 * k)) for k in range(5)]
            skin_to_body(ribbon("strap", abv, pts, [.02] * 5, .006, [x * .8 for x in leather[:3]] + [1]), ob, kd)
        loc, n, i, d = body_bvh(ap).ray_cast(Vector((.05, -.6, neck.z - .3)), Vector((0, 1, 0)))
        if False:
            bm = bmesh.new()
            bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation(loc + n * .004) @ Matrix.Diagonal((.06, .008, .02, 1)))
            skin_to_body(mesh_obj("loop", bm, acc), ob, kd)
    elif out == "robe":
        rc = hexc(S["coat"])
        sh = shell(ob, "robe", torso, .02, thick=.003, col=rc, colf=shade)
        drape(sh, sb, .022); smooth_mesh(sh, 0, .5, 6); remesh_cloth(sh, ob, kd, .006, rc, shade, target=3500)
        # the hood: a loose shell over skull and neck, open round the face
        def hood(v):
            if wsum(ob, v, HEADB + ["neck"]) < .5: return False
            co = v.co
            if co.y < ec.y + .03 and co.z < ec.z + .05 and abs(co.x) < .065: return False
            return co.z > neck.z - .02
        hd = shell(ob, "hood", hood, .026, thick=.004, col=[x * .9 for x in rc[:3]] + [1])
        for v in hd.data.vertices:
            if v.co.z > ec.z + .06: v.co.z += .012 * (v.co.z - ec.z - .06) / .05; v.co.y += .006
        smooth_mesh(hd, 4, .5, 6); skin_to_body(hd, ob, kd)
        # the crystals on her cheek and temple
        for k, (dx, dz, r) in enumerate(((.035, -.02, .016), (.045, .01, .012), (.04, .03, .018), (.028, -.035, .011), (.05, -.005, .01))):
            p = eL + Vector((dx - .02, -.04, dz))
            loc, n, i, d = bvh.ray_cast(p + Vector((0, -.2, 0)), Vector((0, 1, 0)))
            if loc is None: continue
            bm = bmesh.new()
            bmesh.ops.create_cone(bm, cap_ends=True, segments=5, radius1=r * .6, radius2=0, depth=r * 2.6,
                                  matrix=Matrix.Translation(loc + n * r * .9) @ n.to_track_quat("Z", "Y").to_matrix().to_4x4() @ Matrix.Rotation(k * .7, 4, "Z"))
            skin_to_body(mesh_obj("crystal", bm, [.6, 1.0, .75, .5]), ob, kd)  # alpha .5 = glow
    if S.get("specs"):
        for e in (eL, eR):
            bm = bmesh.new()
            bmesh.ops.create_circle(bm, cap_ends=False, segments=20, radius=.017, matrix=Matrix.Translation(e + Vector((0, -.022, -.003))) @ Matrix.Rotation(math.pi / 2, 4, "X"))
            bmesh.ops.extrude_edge_only(bm, edges=bm.edges[:])
            for v in bm.verts[20:]: v.co = e + Vector((0, -.022, -.003)) + (v.co - e - Vector((0, -.022, -.003))) * 1.18
            skin_to_body(_thick(mesh_obj("specs", bm, hexc("2c2420")), .002), ob, kd)
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation(ec + Vector((0, -.026, .002))) @ Matrix.Diagonal((.016, .003, .003, 1)))
        skin_to_body(mesh_obj("bridge", bm, hexc("2c2420")), ob, kd)
    if False and S.get("phones"):
        for sx in (1, -1):
            c = Vector((sx * .07, neck.y - .025, neck.z - .02))
            bm = bmesh.new()
            bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=.024, radius2=.02, depth=.018, matrix=Matrix.Translation(c) @ Matrix.Rotation(sx * math.pi / 2, 4, "Y") @ Matrix.Rotation(.3, 4, "X"))
            skin_to_body(mesh_obj("cup", bm, hexc("2a2a2c")), ob, kd)
        bm = bmesh.new()
        bmesh.ops.create_circle(bm, cap_ends=False, segments=24, radius=.07, matrix=Matrix.Translation((0, neck.y, neck.z - .01)) @ Matrix.Rotation(-.5, 4, "X"))
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y < neck.y - .02], context="VERTS")
        bmesh.ops.extrude_edge_only(bm, edges=bm.edges[:])
        n0 = len(bm.verts) // 2
        for v in bm.verts[n0:]: v.co.z += .012
        skin_to_body(_thick(mesh_obj("band", bm, hexc("3a3a3e")), .004), ob, kd)
    if S.get("beret"):
        zb = ec.z + .045
        ring = [v.co for v in me.vertices if abs(v.co.z - zb) < .005 and wsum(ob, v, HEADB) > .6]
        cx = (min(p.x for p in ring) + max(p.x for p in ring)) / 2; cy = (min(p.y for p in ring) + max(p.y for p in ring)) / 2
        rx = (max(p.x for p in ring) - min(p.x for p in ring)) / 2 + .012
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=12, radius=rx * 1.12,
                                  matrix=Matrix.Translation((cx - .012, cy + .008, zb + .028)) @ Matrix.Rotation(.16, 4, "Y") @ Matrix.Diagonal((1.1, 1.06, .42, 1)))
        skin_to_body(mesh_obj("beret", bm, hexc(S["beret"])), ob, kd)
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=.011, radius2=.011, depth=.004,
                              matrix=Matrix.Translation((cx + .035, cy - rx * .9, zb + .03)) @ Matrix.Rotation(math.pi / 2 - .15, 4, "X"))
        skin_to_body(mesh_obj("badge", bm, acc), ob, kd)
    def legs(v): return wsum(ob, v, LEGS) > .6 and v.co.z < neck.z - .45
    trc = hexc(S["coat"]) if out in ("suit", "robe") else hexc("2c2a28")
    tr = shell(ob, "trousers", legs, .007, thick=.002, col=trc); drape(tr, sb, .007); remesh_cloth(tr, ob, kd, .008, trc, target=600)
    hide_under(ob, [torso, legs] + ([hood] if out == "robe" else []))
    eyes(info, arm, S["iris"])
    if S.get("crystals"):  # her eyes glow faintly
        e = bpy.data.objects["eyes"]; a = e.data.color_attributes["Col"]
        for d in a.data:
            if d.color[1] > .5 and d.color[0] < .5: d.color = (.5, 1, .7, .5)
    return ob, arm, info

def _open_front(cl, w):
    cy0 = min(v.co.y for v in cl.data.vertices)
    bm = bmesh.new(); bm.from_mesh(cl.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if abs(f.calc_center_median().x) < w and f.calc_center_median().y < cy0 + .02], context="FACES")
    bm.to_mesh(cl.data); bm.free()

def _thick(ob, t):
    m = ob.modifiers.new("thick", "SOLIDIFY"); m.thickness = t; m.offset = 0
    return ob
