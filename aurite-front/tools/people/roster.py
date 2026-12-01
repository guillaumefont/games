import sys; sys.path.insert(0, "/home/user/tools/people")
# Every human infantry type on the map, from one recipe: body, clothes, team paint, headgear, kit, a weapon on its own bone
# held by IK (rifle across the chest, launcher on the shoulder, heavy weapon at the hip) or a robed Choir figure.
import bpy, bmesh, math, random
from mathutils import Vector, Matrix, Quaternion, Euler
from units import *
from build_units import common, pose_gun, gem, OUT
D_ = "2e3238"; G_ = "5a6068"

# weapon parts in the gun bone's frame at rest (forward = -y): (kind, centre, size, colour)
RIFLE = [("box", (0, .12, -.03), (.04, .16, .07), D_), ("box", (0, -.08, 0), (.05, .3, .08), G_), ("box", (0, -.38, .01), (.022, .32, .022), D_),
         ("box", (0, -.05, -.07), (.035, .05, .08), D_)]
SPECS = {
    # ---- Vanguard
    "lancer": dict(mac=dict(gender=1, age=.5, muscle=.7, weight=.55, height=.55), skin="d9a882", top="8a9a74", pants="7a8766", vest=True,
                   head=("helmet", "team"), visor="49d6ff", hold="shoulder", pack="tubes",
                   gun=[("cyl", (0, -.1, 0), (.055, .62), "6d7a5c"), ("cyl", (0, -.43, 0), (.065, .05), D_), ("box", (0, -.05, -.07), (.03, .06, .08), D_),
                        ("box", (.05, -.15, .03), (.03, .08, .04), glow("49d6ff"))]),
    "ranger": dict(mac=dict(gender=1, age=.55, muscle=.55, weight=.45, height=.6), skin="c99a7c", top="5f6b4a", pants="4f5a3c", vest=False,
                   head=("boonie", "5f6b4a"), band=True, hold="rifle", pack="roll", cloak="56603e",
                   gun=RIFLE[:2] + [("box", (0, -.5, .01), (.02, .5, .02), D_), ("cyl", (0, -.06, .065), (.022, .16), D_), ("box", (0, -.12, -.06), (.02, .02, .07), D_)]),
    "medic": dict(mac=dict(gender=0, age=.45, muscle=.5, weight=.45, height=.5), skin="e0b090", top="e8e8e2", pants="7a8766", vest=False, band=True,
                  head=("helmet", "e8e8e2"), cross=True, hold="rifle", pack="med",
                  gun=[("box", (0, -.02, 0), (.04, .18, .06), D_), ("box", (0, -.15, .01), (.02, .12, .02), D_), ("box", (0, .0, -.06), (.03, .04, .07), D_)]),
    "engineer": dict(mac=dict(gender=1, age=.6, muscle=.6, weight=.65, height=.5), skin="d4a17f", top="8a9a74", pants="7a8766", vest=True, vestcol="d6a23a",
                     head=("hardhat", "e2b33a"), hold="rifle", pack="tools",
                     gun=[("box", (0, -.05, 0), (.06, .2, .07), "c46a2a"), ("cyl", (0, -.22, 0), (.02, .16), "9aa0a6"), ("box", (0, -.31, 0), (.06, .03, .03), glow("ffd35a"))]),
    "jump": dict(mac=dict(gender=1, age=.45, muscle=.75, weight=.5, height=.6), skin="e0b090", top="e6e8ea", pants="c9ccd0", vest=True,
                 head=("helmet", "e6e8ea"), visor="49d6ff", hold="rifle", pack="jets",
                 gun=RIFLE[:3] + [("box", (0, -.08, .055), (.025, .07, .025), glow("49d6ff"))]),
    "harrow": dict(mac=dict(gender=0, age=.6, muscle=.6, weight=.45, height=.65), skin="e0b08e", top="4c573a", pants="38412b", vest=False, band=True,
                   head=("beret", "team"), hair="2a2420", hold="rifle", cloak="56603e", scale=1.0,
                   gun=RIFLE[:2] + [("box", (0, -.55, .01), (.02, .6, .02), D_), ("cyl", (0, -.06, .065), (.024, .2), "6a7078"),
                                    ("box", (0, -.4, .03), (.008, .5, .01), glow("49d6ff"))]),
    # ---- the Iron Pact
    "militia": dict(mac=dict(gender=1, age=.55, muscle=.55, weight=.45, height=.55), skin="d4a383", top="9a7450", pants="5a4838", vest=False, band=True,
                    head=("flatcap", "b0602e"), scarf="e8742c", hold="rifle", pack="sack",
                    gun=[("box", (0, .12, -.02), (.04, .2, .07), "6a4a32"), ("box", (0, -.1, 0), (.045, .34, .06), "6a4a32"), ("box", (0, -.45, .015), (.02, .4, .02), D_)]),
    "grenadier": dict(mac=dict(gender=1, age=.5, muscle=.8, weight=.65, height=.55), skin="c99a7c", top="9a6444", pants="5a4838", vest=False, band=True,
                      head=("goggles", "2a2826"), hold="shoulder", bandolier=True,
                      gun=[("cyl", (0, -.1, 0), (.06, .5), "8f8a82"), ("box", (0, .0, -.08), (.03, .06, .09), D_), ("cyl", (0, -.36, 0), (.07, .04), "b0602e")]),
    "scrapper": dict(mac=dict(gender=1, age=.6, muscle=.6, weight=.6, height=.5), skin="d4a383", top="8a7a64", pants="5a4838", vest=False, band=True,
                     head=("welder", "b0602e"), hold="rifle", pack="scrap", apron="4a3426",
                     gun=[("box", (0, -.02, 0), (.045, .2, .06), D_), ("cyl", (0, -.22, .01), (.018, .26), "8f8a82"), ("box", (0, -.36, .01), (.03, .03, .03), glow("ff8a2a"))]),
    "pyro": dict(mac=dict(gender=1, age=.5, muscle=.7, weight=.6, height=.55), skin="3a3430", top="6a5e54", pants="4a4440", vest=True, vestcol="team",
                 head=("gasmask", "2c2826"), hold="hip", pack="tanks",
                 gun=[("box", (0, -.02, 0), (.07, .26, .09), "4a4642"), ("cyl", (0, -.26, .01), (.03, .26), D_), ("box", (0, -.4, .01), (.05, .04, .05), glow("ff7a2a"))]),
    "vey": dict(mac=dict(gender=0, age=.55, muscle=.65, weight=.4, height=.65), skin="e3b897", top="3a2a24", pants="2a1e1a", vest=False, band=True,
                head=("hood", "2a1e1a"), visor="c070ff", scarf="e0782e", coat="3a2a24", hold="rifle",
                gun=RIFLE[:2] + [("box", (0, -.4, .01), (.025, .3, .03), D_), ("cyl", (0, -.25, .045), (.03, .14), glow("c070ff"))]),
}
# Weapons drawn big and each with its own silhouette and glowing accent, so the types read at map zoom
# (Guillaume 2026-12-01: emphasise the weapon to tell units apart). gs = scale of the weapon.
W = lambda h: glow(h)
GUNS = {
    "lancer": (1.6, [("cyl", (0, -.1, 0), (.085, .7), "8a9a74"), ("cyl", (0, -.48, 0), (.1, .08), D_), ("cyl", (0, .27, 0), (.09, .05), D_),
                     ("cyl", (0, -.56, 0), (.07, .1), W("ff8a2a")), ("box", (0, -.05, -.1), (.03, .06, .1), D_), ("box", (.07, -.15, .05), (.04, .1, .05), W("49d6ff"))]),
    "ranger": (1.45, RIFLE[:2] + [("box", (0, -.62, .01), (.025, .75, .025), D_), ("cyl", (0, -.08, .085), (.035, .26), D_),
                                  ("cyl", (0, -.22, .085), (.03, .02), W("49d6ff")), ("box", (.0, -.6, -.06), (.015, .02, .1), D_), ("box", (0, -.98, .01), (.04, .05, .04), D_)]),
    "medic": (1.6, [("box", (0, -.02, 0), (.05, .2, .07), "e8e8e2"), ("box", (0, -.17, .01), (.025, .14, .025), D_), ("box", (0, .0, -.07), (.03, .05, .08), D_),
                    ("cyl", (.0, -.05, .07), (.04, .14), W("5aff7a")), ("box", (0, -.05, .07), (.1, .02, .03), "2fa84f")]),
    "engineer": (1.9, [("box", (0, -.05, 0), (.07, .22, .08), "e2b33a"), ("cyl", (0, -.25, 0), (.03, .2), "9aa0a6"), ("box", (0, -.36, 0), (.12, .04, .05), "9aa0a6"),
                       ("box", (0, -.4, 0), (.05, .03, .03), W("ffd35a")), ("box", (0, .07, -.05), (.04, .05, .09), D_)]),
    "jump": (1.6, RIFLE[:3] + [("box", (0, -.08, .06), (.03, .09, .03), W("49d6ff")), ("box", (0, -.5, .01), (.03, .04, .03), W("49d6ff"))]),
    "harrow": (1.5, RIFLE[:2] + [("box", (0, -.62, .01), (.025, .75, .03), "6a7078"), ("cyl", (0, -.06, .08), (.03, .24), D_),
                                 ("box", (0, -.55, .035), (.012, .7, .012), W("49d6ff")), ("box", (0, -1.0, .01), (.05, .03, .05), W("49d6ff"))]),
    "militia": (1.6, [("box", (0, .14, -.02), (.045, .22, .07), "8a5a32"), ("box", (0, -.1, 0), (.05, .36, .065), "8a5a32"), ("box", (0, -.52, .015), (.022, .5, .022), D_),
                      ("box", (0, -.1, .045), (.012, .1, .012), "c8c0b0"), ("box", (0, -.78, .015), (.012, .08, .012), "c8c0b0")]),
    "grenadier": (1.7, [("cyl", (0, -.1, 0), (.08, .46), "8f8a82"), ("cyl", (0, .05, -.1), (.09, .08), "b0602e"), ("box", (0, .0, -.09), (.03, .06, .1), D_),
                        ("cyl", (0, -.35, 0), (.095, .06), "b0602e"), ("cyl", (0, -.39, 0), (.06, .02), W("ff8a2a"))]),
    "scrapper": (1.8, [("box", (0, -.02, 0), (.05, .2, .07), "4a4642"), ("cyl", (0, -.25, .01), (.022, .3), "8f8a82"), ("cyl", (0, -.42, .01), (.04, .06), "8f8a82"),
                       ("cyl", (0, -.5, .01), (.035, .08), W("ffb040")), ("cyl", (0, .05, -.08), (.05, .12), "e8742c")]),
    "pyro": (1.7, [("box", (0, -.02, 0), (.08, .28, .1), "6a5e54"), ("cyl", (0, -.3, .01), (.04, .3), D_), ("cyl", (0, -.47, .01), (.06, .05), "e8742c"),
                   ("cyl", (0, -.52, .01), (.05, .06), W("ff7a2a")), ("box", (0, .0, .07), (.025, .14, .025), W("ff7a2a"))]),
    "vey": (1.6, RIFLE[:2] + [("box", (0, -.45, .01), (.03, .34, .035), D_), ("cyl", (0, -.25, .05), (.045, .18), W("c070ff")),
                              ("cyl", (0, -.36, .05), (.045, .02), D_), ("cyl", (0, -.62, .01), (.03, .03), W("c070ff"))]),
}
for k, (gs, g) in GUNS.items(): SPECS[k]["gun"] = g; SPECS[k]["gs"] = gs
ROBES = {
    # ---- the Choir
    "keener": dict(mac=dict(gender=.3, age=.55, muscle=.2, weight=.15, height=.6), robe="4c5646", hunch=10, halo=True, chest=True),
    "sapper": dict(mac=dict(gender=.8, age=.6, muscle=.4, weight=.35, height=.45), robe="8a7458", hunch=28, sack=True),
    "cantor": dict(mac=dict(gender=0, age=.58, muscle=.4, weight=.38, height=.7), robe="4a5446", hunch=0, staff=True, halo=True, stole=True),
}

def part(kind, nm, c, sz, col, arm):
    col = col if isinstance(col, list) else (TEAM if col == "team" else hexc(col))
    if kind == "box": boxm("gun_" + nm, c, sz, col, bevel=.003, bone="gun", arm=arm)
    else: cylm("gun_" + nm, c, sz[0], sz[0], sz[1], col, rot=Matrix.Rotation(math.pi / 2, 3, "X"), segs=10, bone="gun", arm=arm)

def soldier(name):
    S = SPECS[name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob, arm, info = base(**S["mac"])
    B = arm.data.bones; ec = (B["eye.L"].head_local.copy() + B["eye.R"].head_local.copy()) / 2
    kd, sb, o = common(ob, arm, info, S["skin"], S["top"], S["pants"], "2a2c2e", gloves="3a3d40")
    neck = B["neck01"].head_local.copy(); sp = neck + Vector((0, 0, -.22))
    hide = list(o["hide"])
    if S.get("vest"):
        vc = TEAM if S.get("vestcol", "team") == "team" else hexc(S["vestcol"])
        vest = lambda v: wsum(ob, v, ["spine", "breast", "clavicle", "pelvis", "root"]) > .6 and wsum(ob, v, ["upperarm", "shoulder"]) < .25 and neck.z - .40 < v.co.z < neck.z + .0
        vs = shell(ob, "vest", vest, .03); drape(vs, sb, .03, 4); remesh_cloth(vs, ob, kd, .01, vc, target=900); hide.append(vest)
        if S.get("vestcol", "team") != "team":   # team pads when the vest is not team coloured
            for sd, sg in (("L", 1), ("R", -1)):
                sphm("pad" + sd, B["upperarm01." + sd].head_local.copy() + Vector((sg * .02, 0, .03)), .075, TEAM, scale=(1, 1.05, .8), ob=ob, kd=kd, segs=10)
        elif name != "pyro":
            for sd, sg in (("L", 1), ("R", -1)):
                sphm("pad" + sd, B["upperarm01." + sd].head_local.copy() + Vector((sg * .02, 0, .03)), .075, hexc(S["top"]), scale=(1, 1.05, .8), ob=ob, kd=kd, segs=10)
    hide_under(ob, hide)
    if S.get("band"):   # team armbands and a team chest patch
        for sd, sg in (("L", 1), ("R", -1)):
            u = B["upperarm01." + sd]; c = u.head_local.copy().lerp(u.tail_local.copy(), .55)
            cylm("band" + sd, c, .052, .052, .05, TEAM, rot=(u.tail_local - u.head_local).to_track_quat("Z", "Y").to_matrix(), segs=10, ob=ob, kd=kd)
        tb = body_bvh(o["top"]) if "top" in o else body_bvh(ob)
        loc, n, i, d = tb.ray_cast(Vector((0, -.6, neck.z - .14)), Vector((0, 1, 0)))
        if loc: boxm("patch", loc + n * .006, (.12, .012, .07), TEAM, ob=ob, kd=kd)
    belt = neck_ring(ob, neck.z - .45, neck.z - .41, .034, "belt", hexc("2a2c2e"), rows=2, segs=16, pick=lambda v: abs(v.co.x) < .19 and wsum(ob, v, ["upperarm", "lowerarm", "wrist", "finger"]) < .2)
    skin_to_body(belt, ob, kd)
    for sd in ("L", "R"):
        kn = B["lowerleg01." + sd].head_local.copy()
        sphm("knee" + sd, kn + Vector((0, -.055, 0)), .05, hexc("2a2c2e"), scale=(1, .7, 1), ob=ob, kd=kd, segs=8)
    # ---- headgear
    kind, hc = S["head"]; hcol = TEAM if hc == "team" else hexc(hc)
    if S.get("hair"):
        cx, cy, zb, rx, ry, hz = helmet(ob, arm, kd, hexc(S["hair"]), ec, grow=.006, low=.02, name="hair")
        sphm("bun", Vector((cx, cy + ry + .01, ec.z - .01)), .04, hexc(S["hair"]), bone="head", arm=arm, segs=10)
    if kind in ("helmet", "hardhat"):
        cx, cy, zb, rx, ry, hz = helmet(ob, arm, kd, hcol, ec, grow=.016, brim=.03 if kind == "hardhat" else 0.0)
        if kind == "hardhat": boxm("ridge", Vector((cx, cy, zb + hz * .95)), (.03, ry * 1.6, .025), hcol, bone="head", arm=arm)
        if S.get("cross"):
            for sz in ((.07, .012, .022), (.022, .012, .07)):
                boxm("cross", Vector((cx, cy - ry - .004, zb + hz * .45)), sz, hexc("2fa84f"), bevel=.002, bone="head", arm=arm)
    elif kind == "boonie":
        cx, cy, zb, rx, ry, hz = helmet(ob, arm, kd, hcol, ec, grow=.012, low=-.005, brim=.06)
    elif kind == "beret":
        cx, cy, zb, rx, ry, hz = helmet(ob, arm, kd, hexc("2a2420"), ec, grow=.006, low=.0, name="hairtop")
        sphm("beret", Vector((cx - .02, cy + .01, zb + hz * .8)), rx * 1.2, hcol, scale=(1.1, 1.05, .35), bone="head", arm=arm, segs=14)
        boxm("badge", Vector((cx + .04, cy - ry * .8, zb + hz * .75)), (.03, .01, .03), hexc("d6b054"), bone="head", arm=arm)
    elif kind == "flatcap":
        cx, cy, zb, rx, ry, hz = helmet(ob, arm, kd, hcol, ec, grow=.01, low=-.02)
        boxm("peak", Vector((cx, cy - ry - .02, zb + .005)), (rx * 1.6, .06, .012), hcol, rot=Matrix.Rotation(-.25, 3, "X"), bone="head", arm=arm)
    elif kind == "goggles":
        cx, cy, zb, rx, ry, hz = helmet(ob, arm, kd, hcol, ec, grow=.012, low=-.01)
        for sg in (1, -1):
            cylm("goggle", Vector((cx + sg * .04, cy - ry - .002, ec.z + .005)), .028, .028, .03, hexc("8f8a82"), rot=Matrix.Rotation(math.pi / 2, 3, "X"), bone="head", arm=arm)
            cylm("lens", Vector((cx + sg * .04, cy - ry - .018, ec.z + .005)), .02, .02, .006, glow("ff8a2a"), rot=Matrix.Rotation(math.pi / 2, 3, "X"), bone="head", arm=arm)
    elif kind == "welder":
        cx, cy, zb, rx, ry, hz = helmet(ob, arm, kd, hexc("2a2826"), ec, grow=.01, low=-.01)
        boxm("mask", Vector((cx, cy - ry * .75, ec.z - .025)), (rx * 2.1, .05, .16), hcol, bone="head", arm=arm)
        boxm("slit", Vector((cx, cy - ry * .75 - .027, ec.z + .005)), (rx * 1.4, .008, .022), glow("ffb040"), bevel=.002, bone="head", arm=arm)
    elif kind == "gasmask":
        cx, cy, zb, rx, ry, hz = helmet(ob, arm, kd, hcol, ec, grow=.014, low=.08, name="hood")
        for sg in (1, -1): sphm("lens", Vector((cx + sg * .035, cy - ry - .002, ec.z)), .02, glow("ff8a2a"), scale=(1, .5, 1), bone="head", arm=arm, segs=8)
        cylm("filter", Vector((cx, cy - ry - .02, ec.z - .07)), .03, .035, .05, hexc("4a4642"), rot=Matrix.Rotation(math.pi / 2, 3, "X"), bone="head", arm=arm)
    elif kind == "hood":
        cx, cy, zb, rx, ry, hz = helmet(ob, arm, kd, hcol, ec, grow=.02, low=.06, name="hood")
    if S.get("visor"):
        cxx, cyy = (cx, cy)
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=8, radius=1, matrix=Matrix.Translation((cxx, cyy - .006, ec.z + .002)) @ Matrix.Diagonal((rx * 1.0, ry * 1.02, .02, 1)))
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y > cyy - ry * .35], context="VERTS")
        rigid_to(mesh_obj("visor", bm, glow(S["visor"])), arm, "head")
    if S.get("scarf"):
        sc = neck_ring(ob, neck.z - .03, neck.z + .03, .03, "scarf", hexc(S["scarf"]), rows=3, segs=14, flare=.01)
        skin_to_body(sc, ob, kd)
    if S.get("cloak") or S.get("coat"):   # a cape or coat tail hanging behind from the shoulders
        cc = hexc(S.get("cloak") or S.get("coat"))
        bm = bmesh.new(); rows = []
        for r in range(5):
            z = neck.z - .02 - r * (.55 if S.get("cloak") else .75) / 4; w = .2 + r * .03
            rows.append([bm.verts.new((-w + 2 * w * k / 6, neck.y + .11 + .02 * r + .02 * math.sin(k / 6 * math.pi), z)) for k in range(7)])
        for r in range(4):
            for k in range(6): bm.faces.new((rows[r][k], rows[r][k + 1], rows[r + 1][k + 1], rows[r + 1][k]))
        cl = mesh_obj("cloak", bm, cc); m = cl.modifiers.new("thick", "SOLIDIFY"); m.thickness = .01; m.offset = 0
        skin_to_body(cl, ob, kd)
    if S.get("apron"):
        boxm("apron", sp + Vector((0, -.16, -.2)), (.3, .02, .4), hexc(S["apron"]), ob=ob, kd=kd)
    if S.get("bandolier"):
        for k in range(5):
            c = sp + Vector((-.12 + k * .06, -.17, .1 - k * .07))
            cylm("bomb%d" % k, c, .022, .022, .07, hexc("b0602e" if k % 2 else "8f8a82"), rot=Matrix.Rotation(-.8, 3, "Y"), segs=6, ob=ob, kd=kd)
    pk = S.get("pack")
    back = sp + Vector((0, .17, -.05))
    if pk == "tubes":
        boxm("pack", back, (.22, .12, .26), hexc("6d7a5c"), ob=ob, kd=kd)
        for sg in (1, -1): cylm("tube", back + Vector((sg * .07, .06, .12)), .035, .035, .4, hexc("6d7a5c"), segs=8, ob=ob, kd=kd)
    elif pk == "roll":
        boxm("pack", back, (.24, .12, .24), hexc("4f5a3c"), ob=ob, kd=kd)
        cylm("roll", back + Vector((0, 0, .16)), .05, .05, .3, hexc("6d7a5c"), rot=Matrix.Rotation(math.pi / 2, 3, "Y"), segs=8, ob=ob, kd=kd)
    elif pk == "med":
        boxm("pack", back, (.26, .14, .3), hexc("e8e8e2"), ob=ob, kd=kd)
        for sz in ((.14, .012, .045), (.045, .012, .14)): boxm("pcross", back + Vector((0, .075, 0)), sz, hexc("2fa84f"), bevel=.002, ob=ob, kd=kd)
    elif pk == "tools":
        boxm("pack", back, (.26, .13, .28), hexc("c46a2a"), ob=ob, kd=kd)
        cylm("wrench", back + Vector((.1, .06, .1)), .015, .015, .3, hexc("9aa0a6"), segs=6, ob=ob, kd=kd)
    elif pk == "jets":
        boxm("pack", back, (.24, .12, .26), hexc("c9ccd0"), ob=ob, kd=kd)
        for sg in (1, -1):
            cylm("jet", back + Vector((sg * .08, .07, -.05)), .05, .065, .28, hexc("6a7078"), segs=10, ob=ob, kd=kd)
            cylm("burn", back + Vector((sg * .08, .07, -.2)), .05, .05, .03, glow("49d6ff"), segs=10, ob=ob, kd=kd)
    elif pk == "sack":
        sphm("sack", back + Vector((0, .02, -.02)), .14, hexc("6b5a44"), scale=(1, .7, 1.1), ob=ob, kd=kd, segs=10)
    elif pk == "scrap":
        sphm("sack", back + Vector((0, .03, 0)), .16, hexc("6b5a44"), scale=(1, .75, 1.1), ob=ob, kd=kd, segs=10)
        for k in range(3): boxm("scrap%d" % k, back + Vector((-.06 + k * .06, .05, .17)), (.05, .03, .12), hexc("8f8a82"), rot=Matrix.Rotation(-.4 + k * .4, 3, "Y"), ob=ob, kd=kd)
    elif pk == "tanks":
        for sg in (1, -1): cylm("tank", back + Vector((sg * .07, .03, 0)), .07, .07, .4, hexc("e8742c"), segs=12, ob=ob, kd=kd)
        cylm("hose", back + Vector((-.12, -.05, -.25)), .015, .015, .3, D_ and hexc(D_), rot=Matrix.Rotation(.9, 3, "X"), segs=6, ob=ob, kd=kd)
    # ---- weapon on its own bone; hands by IK
    hold = S["hold"]
    if hold == "rifle":
        g0 = sp + Vector((-.06, -.21, -.1)); parent = "spine01"
        grips = {"R": Vector((.0, -.2, -.04)), "L": Vector((0, .1, -.05))}
        poles = {"R": sp + Vector((-.45, .35, -.35)), "L": sp + Vector((.4, .1, -.45))}
        aimz = ec.z - .06
        low = lambda: pose_gun(arm, g0, pitch=-12, yaw=-14)
        up = lambda k: pose_gun(arm, (-.06, g0.y - .04 + .03 * k, aimz), pitch=6 * k)
    elif hold == "shoulder":
        shR = B["upperarm01.R"].head_local.copy()
        g0 = Vector((shR.x * .7, shR.y - .02, shR.z + .06)); parent = "spine01"
        grips = {"R": Vector((.0, -.05, -.07)), "L": Vector((0, .28, -.07))}
        poles = {"R": sp + Vector((-.5, .3, -.4)), "L": sp + Vector((.45, .0, -.45))}
        low = lambda: pose_gun(arm, g0 + Vector((0, 0, -.02)), pitch=-6)
        up = lambda k: pose_gun(arm, g0 + Vector((0, .02 * k, 0)), pitch=3 + 8 * k)
    else:  # hip
        g0 = neck + Vector((-.12, -.2, -.48)); parent = "spine05"
        grips = {"R": Vector((0, -.15, .02)), "L": Vector((0, .02, .1))}
        poles = {"R": neck + Vector((-.5, .35, -.5)), "L": neck + Vector((.45, .1, -.5))}
        low = lambda: pose_gun(arm, g0, pitch=-8, yaw=-8)
        up = lambda k: pose_gun(arm, g0 + Vector((.04, -.06 + .03 * k, .12)), pitch=4 + 6 * k)
    add_gun_bone(arm, g0, parent=parent)
    sc_ = S.get("gs", 1.6)
    for k, (kd_, c, sz, col) in enumerate(S["gun"]):
        if kd_ == "box": part("box", "p%d" % k, g0 + Vector(c) * sc_, Vector(sz) * sc_, col, arm)
        else: part("cyl", "p%d" % k, g0 + Vector(c) * sc_, (sz[0] * sc_, sz[1] * sc_), col, arm)
    hand_ik(arm, grips, poles)
    bake_actions(arm, [
        ("idle-loop", 48, lambda t: (low(), idle(arm, t)), 4),
        ("walk-loop", 24, lambda t: (low(), walk(arm, t)), 2),
        ("aim-loop", 48, lambda t: (up(0), idle(arm, t * .5)), 8),
        ("fire", 10, lambda t: (up(max(0, 1 - t * 3)), idle(arm, 0)), 1)])
    finish_unit(arm, ob, "u_" + name, OUT + "u_%s.glb" % name, 3400 if name not in ("harrow", "vey") else 3800)

def robed(name):
    S = ROBES[name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob, arm, info = base(**S["mac"])
    B = arm.data.bones; ec = (B["eye.L"].head_local.copy() + B["eye.R"].head_local.copy()) / 2
    kd, sb, o = common(ob, arm, info, "b9b6a0", None, None, "1f221d", gloves=None)
    hide_under(ob, o["hide"])
    neck = B["neck01"].head_local.copy(); sp = neck + Vector((0, 0, -.2))
    robe_c = hexc(S["robe"])
    robe = lambda v: wsum(ob, v, HEADB) < .3 and wsum(ob, v, HANDS) < .3 and wsum(ob, v, ["foot", "toe"]) < .3 and v.co.z > -.5 and v.co.z < neck.z + .03
    rb = shell(ob, "robe", robe, .02); drape(rb, sb, .02, 4)
    remesh_cloth(rb, ob, kd, .012, robe_c, lambda co, c: [x * (.7 + .35 * max(0, min(1, (co.z + .5) / 1.0))) for x in c[:3]] + [1], target=1300)
    hide_under(ob, [robe])
    me = ob.data; wz = neck.z - .5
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
    cx, cy, zb, rx, ry, hz = helmet(ob, arm, kd, robe_c, ec, grow=.035, low=.1, name="hood")
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=6, radius=1, matrix=Matrix.Translation((cx, cy - ry * .55, ec.z - .01)) @ Matrix.Diagonal((rx * .75, .02, hz * .75, 1)))
    rigid_to(mesh_obj("hoodshade", bm, hexc("0b0d0b")), arm, "head")
    for sd, sg in (("L", 1), ("R", -1)):
        sphm("geye" + sd, Vector((cx + sg * .028, cy - ry * .55 - .022, ec.z)), .009, glow("8dffad"), bone="head", arm=arm, segs=8)
    rbb = body_bvh(rb)
    for k in range(5):  # team sash
        z = neck.z - .1 - k * .07
        loc, n, i, d = rbb.ray_cast(Vector((-.15 + k * .07, -.6, z)), Vector((0, 1, 0)))
        if loc: boxm("sash%d" % k, loc + n * .005, (.08, .01, .04), TEAM, rot=Matrix.Rotation(-.6, 3, "Y"), ob=ob, kd=kd)
    if S.get("stole"):
        for sg in (1, -1): boxm("stole", sp + Vector((sg * .07, -.14, -.1)), (.06, .015, .45), TEAM, ob=ob, kd=kd)
    if S.get("halo"):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=False, segments=14, radius1=rx * 2.4, radius2=rx * 2.4, depth=.02, matrix=Matrix.Translation((cx, cy + .05, zb + hz * .3)) @ Matrix.Rotation(-1.2, 4, "X"))
        h = mesh_obj("halo", bm, glow("6fe8c8")); mm = h.modifiers.new("thick", "SOLIDIFY"); mm.thickness = .012; rigid_to(h, arm, "head")
        for k in range(5):
            a = k / 5 * 2 * math.pi
            gem("hg%d" % k, Vector((cx + math.cos(a) * rx * 1.9, cy + .05 + math.sin(a) * .5 * rx, zb + hz * .3 + math.sin(a) * rx * 1.7)), .07, .015, glow("8dffad"), tilt=(0, a, 0), bone="head", arm=arm)
    if S.get("chest"):
        gem("heart", sp + Vector((0, -.16, .02)), .16, .055, glow("8dffad"), tilt=(math.pi / 2, 0, 0), bone="spine01", arm=arm)
    crystals = ((.03, .0, .22, (-.5, .3, 0)), (-.05, -.08, .16, (-.6, -.4, 0)), (.08, -.15, .12, (-.3, .6, 0)))
    if S.get("sack"):
        crystals = crystals + ((0, .05, .3, (-.2, 0, 0)), (.1, .1, .22, (-.1, .5, 0)), (-.1, .08, .24, (-.2, -.5, 0)), (.0, -.1, .2, (-.9, 0, 0)))
        sphm("sack", sp + Vector((0, .2, 0)), .17, hexc("4a3e30"), scale=(1, .8, 1), bone="spine01", arm=arm, segs=10)
    for k, (dx, dz, h, tl) in enumerate(crystals):
        gem("cryst%d" % k, sp + Vector((dx, .14 + (.08 if S.get("sack") else 0), dz)), h, .04, glow("6fe8c8") if k % 2 == 0 else hexc("2e8f7a"), tilt=tl, bone="spine01", arm=arm)
    w = B["wrist.R"]; wl = w.matrix_local
    H = S["hunch"]
    if S.get("staff"):
        st = cylm("staff", Vector((0, 0, 0)), .026, .022, 1.4, hexc("e8e0c8"), segs=6, bone="wrist.R", arm=arm)
        st.data.transform(wl @ Matrix.Translation((0, .05, 0)) @ Matrix.Rotation(math.radians(-90), 4, "X") @ Matrix.Translation((0, 0, -.2)))
        orb = sphm("orb", Vector((0, 0, 0)), .11, glow("8dffad"), bone="wrist.R", arm=arm, segs=10)
        orb.data.transform(wl @ Matrix.Translation((0, .05, 0)) @ Matrix.Rotation(math.radians(-90), 4, "X") @ Matrix.Translation((0, 0, .47)))
        pose = lambda a: (arms_down(arm, 66), turn(arm, "upperarm01.R", X_, -25 - 30 * a), turn(arm, "lowerarm01.R", X_, -60 + 20 * a))
    elif S.get("sack"):
        bomb = gem("bomb", Vector((0, 0, 0)), .28, .09, glow("8dffad"), bone="wrist.R", arm=arm)
        bomb.data.transform(wl @ Matrix.Translation((0, .1, 0)))
        pose = lambda a: (arms_down(arm, 66), turn(arm, "upperarm01.R", X_, -30 - 60 * a), turn(arm, "lowerarm01.R", X_, -40))
    else:   # the Keener sings: arms open
        pose = lambda a: (arms_down(arm, 66 - 40 * a), turn(arm, "upperarm01.R", X_, -20 * a), turn(arm, "upperarm01.L", X_, -20 * a), turn(arm, "head", X_, -12 * a))
    action(arm, "idle-loop", 48, lambda t: (pose(0), idle(arm, t, hunch=H)))
    action(arm, "walk-loop", 30, lambda t: (pose(0), walk(arm, t, stride=20, bob=.015, hunch=H, sway=6)))
    action(arm, "aim-loop", 48, lambda t: (pose(1), idle(arm, t * .5, hunch=H)))
    action(arm, "fire", 10, lambda t: (pose(1 - .5 * max(0, 1 - t * 3)), idle(arm, 0, hunch=H)), step=1)
    finish_unit(arm, ob, "u_" + name, OUT + "u_%s.glb" % name, 3600 if name == "cantor" else 3000)

if __name__ == "__main__":
    which = sys.argv[-1]
    (robed if which in ROBES else soldier)(which)
