import sys; sys.path.insert(0, "/home/user/tools/people")
import bpy, bmesh, math
from mathutils import Vector, Matrix, Quaternion, Euler
from units import *
OUT = "/home/user/guillaumefont/games/aurite-front/godot/art/people/"

def common(ob, arm, info, skin, top, pants, boots, gloves=None, top_off=.012, pants_off=.008):
    C = lambda c: hexc(c) if isinstance(c, str) else c
    top, pants, boots = C(top) if top else None, C(pants) if pants else None, C(boots) if boots else None
    me = ob.data; B = arm.data.bones
    kd = body_kd(ob); sb = smoothed_bvh(ob, 30)
    skin_paint(ob, skin)
    neck = B["neck01"].head_local.copy()
    tunic = lambda v: wsum(ob, v, TORSO) > .45 and wsum(ob, v, HANDS) < .3 and wsum(ob, v, HEADB) < .3 and v.co.z < neck.z + .03
    legs = lambda v: wsum(ob, v, LEGS) > .55 and v.co.z < neck.z - .42
    feet = lambda v: wsum(ob, v, ["foot", "toe"]) > .3 or (wsum(ob, v, ["lowerleg"]) > .5 and v.co.z < -.55)
    hands = lambda v: wsum(ob, v, HANDS) > .5
    out = {}
    if top:
        t = shell(ob, "top", tunic, top_off); drape(t, sb, top_off, 4); remesh_cloth(t, ob, kd, .009, top, target=1500); out["top"] = t
    if pants:
        p = shell(ob, "pants", legs, pants_off); drape(p, sb, pants_off, 4); remesh_cloth(p, ob, kd, .009, pants, target=1000)
    if boots:
        b = shell(ob, "boots", feet, .012); remesh_cloth(b, ob, kd, .009, boots, target=500)
    if gloves:
        g = shell(ob, "gloves", hands, .004); smooth_mesh(g, 4, .5, 2); paint(g.data, [hexc(gloves)] * len(g.data.vertices))
    out["hide"] = [p for p, c in ((tunic, top), (legs, pants), (feet, boots), (hands, gloves)) if c]
    return kd, sb, out

def eyes_dots(ob, arm, col, r=.0065, g=False):
    B = arm.data.bones
    for sd in ("L", "R"):
        e = B["eye." + sd].head_local.copy()
        sphm("eye" + sd, e + Vector((0, -.012, 0)), r, glow(col) if g else hexc(col), bone="head", arm=arm, segs=8)

def pose_gun(arm, at, pitch=0.0, yaw=0.0, name="gun"):
    """Puts the gun bone's head at an armature-space point, pitched (deg, + up) and yawed."""
    pb = arm.pose.bones[name]; b = arm.data.bones[name]; M = b.matrix_local.to_3x3()
    pb.location = M.inverted() @ (Vector(at) - b.head_local.copy())
    q = Quaternion((1, 0, 0), math.radians(pitch)) @ Quaternion((0, 0, 1), math.radians(yaw))
    pb.rotation_mode = "QUATERNION"; pb.rotation_quaternion = (M.inverted() @ q.to_matrix() @ M).to_quaternion()

def trooper():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob, arm, info = base(gender=1, age=.5, muscle=.65, weight=.5, height=.55)
    B = arm.data.bones; ec = (B["eye.L"].head_local.copy() + B["eye.R"].head_local.copy()) / 2
    kd, sb, o = common(ob, arm, info, "e0b090", "8a9a74", "7a8766", "2a2c2e", gloves="3a3d40")
    neck = B["neck01"].head_local.copy()
    vest = lambda v: wsum(ob, v, ["spine", "breast", "clavicle", "pelvis", "root"]) > .6 and wsum(ob, v, ["upperarm", "shoulder"]) < .25 and neck.z - .40 < v.co.z < neck.z + .0
    vs = shell(ob, "vest", vest, .03); drape(vs, sb, .03, 4); remesh_cloth(vs, ob, kd, .01, TEAM, target=900)
    hide_under(ob, o["hide"] + [vest])
    belt = neck_ring(ob, neck.z - .45, neck.z - .41, .032, "belt", hexc("2a2c2e"), rows=2, segs=16, pick=lambda v: abs(v.co.x) < .19 and wsum(ob, v, ["upperarm", "lowerarm", "wrist", "finger"]) < .2)
    skin_to_body(belt, ob, kd)
    for sd, sg in (("L", 1), ("R", -1)):
        sh_ = B["upperarm01." + sd].head_local.copy()
        sphm("pad" + sd, sh_ + Vector((sg * .02, 0, .03)), .08, TEAM, scale=(1, 1.05, .8), ob=ob, kd=kd, segs=10)
        kn = B["lowerleg01." + sd].head_local.copy()
        sphm("knee" + sd, kn + Vector((0, -.055, 0)), .055, hexc("2a2c2e"), scale=(1, .7, 1), ob=ob, kd=kd, segs=8)
    sp = neck + Vector((0, 0, -.22))   # chest
    boxm("pack", sp + Vector((0, .17, -.05)), (.26, .12, .3), hexc("6d7a5c"), ob=ob, kd=kd)
    cylm("aerial", sp + Vector((.08, .19, .2)), .005, .003, .32, hexc("1c1e20"), segs=4, bone="spine01", arm=arm)
    cx, cy, zb, rx, ry, hz = helmet(ob, arm, kd, TEAM, ec, grow=.016, low=.0)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=8, radius=1, matrix=Matrix.Translation((cx, cy - .004, ec.z + .002)) @ Matrix.Diagonal((rx * 1.0, ry * 1.0, .02, 1)))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y > cy - ry * .35], context="VERTS")
    vz = mesh_obj("visor", bm, glow("49d6ff")); rigid_to(vz, arm, "head")
    # rifle on its own bone in front of the chest; hands reach it by IK
    g0 = sp + Vector((-.06, -.21, -.1))
    add_gun_bone(arm, g0, parent="spine01")
    S = 1.6
    for nm, c, sz, col in (("stock", (0, .12, -.03), (.04, .16, .07), "2e3238"), ("body", (0, -.08, 0), (.05, .3, .08), "5a6068"),
                           ("barrel", (0, -.38, .01), (.022, .32, .022), "1c1e20"), ("mag", (0, -.05, -.07), (.035, .05, .08), "1c1e20"),
                           ("sight", (0, -.08, .055), (.025, .07, .025), glow("49d6ff"))):
        boxm("gun_" + nm, g0 + Vector(c) * S, Vector(sz) * S, col if isinstance(col, list) else hexc(col), bevel=.003, bone="gun", arm=arm)
    hand_ik(arm, {"R": Vector((.0, -.2, -.04)), "L": Vector((0, .1, -.05))},
            {"R": sp + Vector((-.45, .35, -.35)), "L": sp + Vector((.4, .1, -.45))})
    aimz = ec.z - .06
    low = lambda: pose_gun(arm, g0, pitch=-12, yaw=-14)
    up = lambda k: pose_gun(arm, (-.06, g0.y - .04 + .03 * k, aimz), pitch=0 + 6 * k)
    bake_actions(arm, [
        ("idle-loop", 48, lambda t: (low(), idle(arm, t)), 4),
        ("walk-loop", 24, lambda t: (low(), walk(arm, t)), 2),
        ("aim-loop", 48, lambda t: (up(0), idle(arm, t * .5)), 8),
        ("fire", 10, lambda t: (up(max(0, 1 - t * 3)), idle(arm, 0)), 1)])
    finish_unit(arm, ob, "u_rifle", OUT + "u_rifle.glb", 3400)

def gem(name, c, h, r, col, tilt=(0, 0, 0), bone=None, arm=None, ob=None, kd=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=5, radius1=r, radius2=0, depth=h, matrix=Matrix.Translation(c) @ Euler(tilt).to_matrix().to_4x4() @ Matrix.Translation((0, 0, h / 2)))
    bmesh.ops.create_cone(bm, cap_ends=True, segments=5, radius1=r, radius2=0, depth=h * .35, matrix=Matrix.Translation(c) @ Euler(tilt).to_matrix().to_4x4() @ Matrix.Rotation(math.pi, 4, "X") @ Matrix.Translation((0, 0, h * .175)))
    o = mesh_obj(name, bm, col)
    if bone: rigid_to(o, arm, bone)
    else: skin_to_body(o, ob, kd)
    return o

def hip_gun(arm, aim=0.0, kick=0.0, heavy=True):
    """A heavy weapon held at the hip (aim 0) or levelled forward (aim 1)."""
    arms_down(arm, 62)
    turn(arm, "upperarm01.R", X_, -(10 + 25 * aim)); turn(arm, "upperarm01.R", Z_, 12)
    turn(arm, "lowerarm01.R", X_, -(80 - 10 * aim) + kick * 18)
    turn(arm, "upperarm01.L", X_, -(30 + 25 * aim)); turn(arm, "upperarm01.L", Z_, -32)
    turn(arm, "lowerarm01.L", X_, -(70 - 10 * aim)); turn(arm, "lowerarm01.L", Z_, 35)
    if kick: turn(arm, "spine05", X_, -6 * kick)

def brute():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob, arm, info = base(gender=1, age=.55, muscle=1.0, weight=.8, height=.75)
    B = arm.data.bones; ec = (B["eye.L"].head_local.copy() + B["eye.R"].head_local.copy()) / 2
    kd, sb, o = common(ob, arm, info, "d4a383", None, "6a4c38", "2a2826", gloves="4a3a30")
    hide_under(ob, o["hide"])
    neck = B["neck01"].head_local.copy()
    iron = hexc("8f8a82"); rust = hexc("b0602e")
    plate = lambda v: wsum(ob, v, TORSO) > .45 and wsum(ob, v, HANDS) < .3 and wsum(ob, v, HEADB) < .3 and v.co.z < neck.z + .02
    pl = shell(ob, "plate", plate, .03); drape(pl, sb, .03, 4)
    remesh_cloth(pl, ob, kd, .012, iron, lambda co, c: [x * (.75 + .3 * abs(math.sin(co.z * 40 + co.x * 13))) for x in c[:3]] + [1], target=900)
    hide_under(ob, [plate])
    # a team band across the chest, rivets, big round pauldrons
    tb = body_bvh(pl)
    for k in range(3):
        z = neck.z - .12 - k * .1
        loc, n, i, d = tb.ray_cast(Vector((0, -.6, z)), Vector((0, 1, 0)))
        if loc: boxm("band%d" % k, loc + n * .004, (.26 - k * .02, .012, .03), TEAM if k == 0 else rust, ob=ob, kd=kd)
    for sd, sg in (("L", 1), ("R", -1)):
        sh_ = B["upperarm01." + sd].head_local.copy()
        sphm("pauldron" + sd, sh_ + Vector((sg * .05, 0, .07)), .115, TEAM, scale=(1.05, 1.1, .7), ob=ob, kd=kd, segs=12)
        sphm("rim" + sd, sh_ + Vector((sg * .05, 0, .05)), .118, iron, scale=(1.08, 1.13, .5), ob=ob, kd=kd, segs=12)
    # bucket helm with a burning slit
    cx, cy, zb, rx, ry, hz = helmet(ob, arm, kd, iron, ec, grow=.02, low=.03)
    cylm("helmtop", Vector((cx, cy, zb + hz * .45)), rx * 1.0, rx * .92, hz * .8, iron, segs=14, bone="head", arm=arm)
    boxm("slit", Vector((cx, cy - ry - .006, ec.z + .012)), (rx * 1.25, .012, .014), glow("ff8a2a"), bevel=.002, bone="head", arm=arm)
    # rivet gun carried at the hip on its own bone; hands by IK
    hip = neck + Vector((-.13, -.2, -.48))
    add_gun_bone(arm, hip, parent="spine05")
    S = 1.85
    for nm, c, sz, col, kind in (("body", (0, -.02, 0), (.12, .32, .14), iron, "box"), ("barrel", (0, -.3, .02), (.045, .045, .3), hexc("2a2826"), "cyl"),
                                 ("drum", (0, .02, -.09), (.08, .08, .07), rust, "cyl2"), ("glow", (0, -.05, .075), (.035, .16, .02), glow("ff8a2a"), "box"),
                                 ("handle", (0, -.12, .1), (.03, .12, .03), hexc("2a2826"), "box")):
        c = hip + Vector(c) * S
        if kind == "box": boxm("gun_" + nm, c, Vector(sz) * S, col, bevel=.006, bone="gun", arm=arm)
        elif kind == "cyl": cylm("gun_" + nm, c, sz[0] * S, sz[0] * S * .85, sz[2] * S, col, rot=Matrix.Rotation(math.pi / 2, 3, "X"), segs=10, bone="gun", arm=arm)
        else: cylm("gun_" + nm, c, sz[0] * S, sz[0] * S, sz[2] * S, col, rot=Matrix.Rotation(math.pi / 2, 3, "Y"), segs=10, bone="gun", arm=arm)
    hand_ik(arm, {"R": Vector((0, -.2, .02)), "L": Vector((0, -.02, .16))},
            {"R": neck + Vector((-.5, .35, -.5)), "L": neck + Vector((.45, .1, -.5))})
    lowc = lambda: pose_gun(arm, hip, pitch=-8, yaw=-8)
    lvl = lambda k: pose_gun(arm, hip + Vector((.04, -.06 + .04 * k, .14)), pitch=4 + 8 * k)
    bake_actions(arm, [
        ("idle-loop", 48, lambda t: (lowc(), idle(arm, t)), 4),
        ("walk-loop", 28, lambda t: (lowc(), walk(arm, t, stride=22, bob=.02, sway=7)), 2),
        ("aim-loop", 48, lambda t: (lvl(0), idle(arm, t * .5)), 8),
        ("fire", 12, lambda t: (lvl(max(0, 1 - t * 2.5)), idle(arm, 0)), 1)])
    finish_unit(arm, ob, "u_brute", OUT + "u_brute.glb", 3400)

def thrall():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob, arm, info = base(gender=.7, age=.6, muscle=.25, weight=.2, height=.5)
    B = arm.data.bones; ec = (B["eye.L"].head_local.copy() + B["eye.R"].head_local.copy()) / 2
    kd, sb, o = common(ob, arm, info, "b9b6a0", None, None, "1f221d", gloves=None)
    hide_under(ob, o["hide"])
    neck = B["neck01"].head_local.copy()
    robe_c = hexc("56604f")
    robe = lambda v: wsum(ob, v, HEADB) < .3 and wsum(ob, v, HANDS) < .3 and wsum(ob, v, ["foot", "toe"]) < .3 and v.co.z > -.5 and v.co.z < neck.z + .03
    rb = shell(ob, "robe", robe, .02); drape(rb, sb, .02, 4)
    remesh_cloth(rb, ob, kd, .012, robe_c, lambda co, c: [x * (.7 + .35 * max(0, min(1, (co.z + .5) / 1.0))) for x in c[:3]] + [1], target=1300)
    hide_under(ob, [robe])
    # the robe falls loose from the waist to the ankles
    me = ob.data
    wz = neck.z - .5
    wv = [v.co for v in me.vertices if abs(v.co.z - wz) < .02 and abs(v.co.x) < .25]
    wr = max(abs(c.x) for c in wv) + .03
    bm = bmesh.new(); rows = []
    for r in range(5):
        z = wz - r * (wz + .78) / 4; rad = wr + r * .035
        rows.append([bm.verts.new((rad * math.cos(2 * math.pi * k / 16), (rad * .8) * math.sin(2 * math.pi * k / 16) + .01, z)) for k in range(16)])
    for r in range(4):
        for k in range(16): bm.faces.new((rows[r][k], rows[r][(k + 1) % 16], rows[r + 1][(k + 1) % 16], rows[r + 1][k]))
    sk = mesh_obj("skirt", bm, robe_c)
    paint(sk.data, [[x * (.6 + .4 * max(0, min(1, (v.co.z + .8) / 1.0))) for x in robe_c[:3]] + [1] for v in sk.data.vertices])
    m = sk.modifiers.new("thick", "SOLIDIFY"); m.thickness = .008; m.offset = 1
    skin_to_body(sk, ob, kd)
    # deep hood with two green eyes in the dark
    cx, cy, zb, rx, ry, hz = helmet(ob, arm, kd, robe_c, ec, grow=.035, low=.1, name="hood")
    cylm("hoodtip", Vector((cx, cy + ry * .4, zb + hz * .85)), rx * .55, 0, hz * .7, robe_c, rot=Matrix.Rotation(-.7, 3, "X"), segs=10, bone="head", arm=arm)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=6, radius=1, matrix=Matrix.Translation((cx, cy - ry * .55, ec.z - .01)) @ Matrix.Diagonal((rx * .75, .02, hz * .75, 1)))
    sh = mesh_obj("hoodshade", bm, hexc("0b0d0b")); rigid_to(sh, arm, "head")
    for sd, sg in (("L", 1), ("R", -1)):
        sphm("geye" + sd, Vector((cx + sg * .028, cy - ry * .55 - .022, ec.z)), .009, glow("8dffad"), bone="head", arm=arm, segs=8)
    # team sash, crystal growing out of the back and one shoulder
    rbb = body_bvh(rb)
    for k in range(5):
        z = neck.z - .1 - k * .07
        loc, n, i, d = rbb.ray_cast(Vector((-.15 + k * .07, -.6, z)), Vector((0, 1, 0)))
        if loc: boxm("sash%d" % k, loc + n * .005, (.08, .01, .04), TEAM, rot=Matrix.Rotation(-.6, 3, "Y"), ob=ob, kd=kd)
    sp = neck + Vector((0, 0, -.2))
    for k, (dx, dz, h, tl) in enumerate(((.03, .0, .22, (-.5, .3, 0)), (-.05, -.08, .16, (-.6, -.4, 0)), (.08, -.15, .12, (-.3, .6, 0)), (-.02, .06, .1, (-.2, -.2, 0)))):
        gem("cryst%d" % k, sp + Vector((dx, .12, dz)), h, .04, glow("6fe8c8") if k % 2 == 0 else hexc("2e8f7a"), tilt=tl, bone="spine01", arm=arm)
    gem("crystsh", B["upperarm01.L"].head_local.copy() + Vector((.02, .02, .06)), .12, .03, glow("6fe8c8"), tilt=(.2, .7, 0), bone="clavicle.L", arm=arm)
    # a crystal shard held like a weapon
    w = B["wrist.R"]; wl = w.matrix_local
    s_ = gem("shard", Vector((0, 0, 0)), .45, .05, glow("8dffad"), bone="wrist.R", arm=arm)
    s_.data.transform(wl @ Matrix.Translation((0, .08, 0)) @ Matrix.Rotation(math.radians(-90), 4, "X")); rigid_to(s_, arm, "wrist.R")
    H = 22
    action(arm, "idle-loop", 48, lambda t: (arms_down(arm, 66), turn(arm, "lowerarm01.R", X_, -40), idle(arm, t, hunch=H)))
    action(arm, "walk-loop", 30, lambda t: (arms_down(arm, 66), turn(arm, "lowerarm01.R", X_, -40), walk(arm, t, stride=20, bob=.015, hunch=H, sway=6)))
    action(arm, "aim-loop", 48, lambda t: (arms_down(arm, 66), turn(arm, "upperarm01.R", X_, -60), turn(arm, "lowerarm01.R", X_, -20), idle(arm, t * .5, hunch=H)))
    action(arm, "fire", 10, lambda t: (arms_down(arm, 66), turn(arm, "upperarm01.R", X_, -60 - 40 * max(0, 1 - t * 3)), turn(arm, "lowerarm01.R", X_, -20), idle(arm, 0, hunch=H)), step=1)
    finish_unit(arm, ob, "u_thrall", OUT + "u_thrall.glb", 3000)

if __name__ == "__main__":
    which = sys.argv[-1]
    {"rifle": trooper, "brute": brute, "thrall": thrall}[which]()
