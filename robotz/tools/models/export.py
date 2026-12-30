"""Builds every robot part and exports them to models/parts.glb and scripts/part_data.gd.

    pip install bpy && python3 tools/models/export.py

The shapes are the "Mécha blindé" drawings Guillaume chose (styles.py, weapons.py). Each part becomes one
mesh with at most three surfaces (paint, metal, glow) and its colours in the vertices, so a whole robot is
cheap to draw on a phone. Blender's -Y (the front) becomes +Z in Godot.
"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from kit import *
from styles import *
import weapons as w
ROOT = os.path.join(HERE, '..', '..')
HL = dict(jambes=2.1, roues=1.25, pattes=.6)
METAL = {'dark', 'plate', 'steel'}
GLOW = {'pin', 'eye', 'fire'}

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
s = w.W(); s.init()
CFG.update(seg=14, bs=1, bevel=.02)
_tor, _cap = K.tor, K.cap   # rings and capsules drawn with fewer sides than in the still images
K.tor = lambda self, c, ax, R, r, mat, n=None, m=12, bevel=0, sq=None: _tor(self, c, ax, R, r, mat, min(n or 40, 20), min(m, 5), bevel, sq)
K.cap = lambda self, a, b, r, mat, r1=None, m=8, n=None: _cap(self, a, b, r, mat, r1, min(m, 3), min(n or 14, 10))
kinds = {}
for name, m in list(s.M.items()) + [('fire', s.fire)]:
    kinds[m.name] = 'metal' if name in METAL else 'glow' if name in GLOW else 'paint'
# stored as sRGB: the game's materials read them with vertex_color_is_srgb
colour = {m.name: tuple(c ** (1 / 2.2) for c in m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value) for m in list(s.M.values()) + [s.fire]}
finals = {n: bpy.data.materials.new(n) for n in ('paint', 'metal', 'glow')}
made, ports = [], {}


def part(name, draw, keep=None, pivot=(0, 0, 0)):
    """Draws a part, keeps the pieces keep(index, material) accepts, joins them around pivot."""
    e = bpy.data.objects.new('e', None); sc.collection.objects.link(e)
    k = K(e); draw(k)
    obs = [o for o in sc.collection.objects if o.parent == e]
    sel = []
    for i, o in enumerate(obs):
        if keep and not keep(i, o.data.materials[0].name): bpy.data.objects.remove(o)
        else: sel.append(o)
    bpy.ops.object.select_all(action='DESELECT')
    for o in sel:
        o.parent = None; o.select_set(True)
    bpy.context.view_layer.objects.active = sel[0]
    bpy.ops.object.convert(target='MESH')
    for o in sel:
        me = o.data; old = me.materials[0].name
        ca = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER')
        ca.data.foreach_set('color', list(colour[old]) * len(me.loops))
        me.materials.clear(); me.materials.append(finals[kinds[old]])
    if len(sel) > 1: bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    for v in o.data.vertices: v.co -= V(pivot)
    o.name = o.data.name = name
    bpy.data.objects.remove(e)
    tri = sum(len(p.vertices) - 2 for p in o.data.polygons)
    made.append((name, tri))


# ---- bottoms (origin at the top of the hub, where the body sits)
ALL = [0, 60, 120, 180, 240, 300]
W4 = [(x, y) for x in (-.98, .98) for y in (-.72, .72)]
part('base_jambes', lambda k: s.chassis(k, [(.82, 0), (-.82, 0)]))
part('base_roues', lambda k: s.chassis(k, W4))
part('base_pattes', lambda k: s.chassis(k, [pol(RB + .05, a)[:2] for a in ALL]))
HIP, KNEE = (.8, 0, -.3), (.9, -.1, -1.08)
for side, m in (('d', 1), ('g', -1)):
    k2 = lambda k, m=m: s.leg(k.at((0, 0, 0), m))
    part('cuisse_' + side, k2, lambda i, _: i < 6, (HIP[0] * m, *HIP[1:]))
    part('tibia_' + side, k2, lambda i, _: i >= 6, (KNEE[0] * m, *KNEE[1:]))
part('garde_boue', lambda k: s.wheel(k, (0, 0, 0)), lambda i, _: not 3 <= i <= 9)
part('roue', lambda k: s.wheel(k, (0, 0, 0)), lambda i, _: 3 <= i <= 9)
part('patte', lambda k: s.insect(k, -90), None, pol(RB + .08, -90, -.18))

# ---- bodies: a bare armoured hull. Two shoulder sockets, and 2, 3 or 4 sockets for weapons, glowing when empty
#          half width, half depth, height, scale of the details
BODY = dict(petit=(.86, .82, 1.22, .86), moyen=(1.04, .98, 1.45, 1.0), grand=(1.36, 1.2, 1.75, 1.25))


# seen from above: a pointed prow with straight sides, wide shoulders, a cut back
PROW = [(0, -1.15), (1, -.2), (.94, .5), (.5, 1), (-.5, 1), (-.94, .5), (-1, -.2)]
# the hull from the waist to the neck: height, half width, half depth, how far it leans forward
HULL = [(.1, .42, .52, .02), (.36, .78, .82, -.03), (.62, 1.08, 1.04, -.08), (.74, 1.06, 1.02, -.08), (1, .56, .54, .06)]


def hull(t, x):
    """A point on the front of the hull: t up, x from the middle (0) to the shoulder (1 or -1)."""
    for a, b in zip(HULL, HULL[1:]):
        if t <= b[0]:
            f = (t - a[0]) / (b[0] - a[0]); w_, d, o = (a[i] + (b[i] - a[i]) * f for i in (1, 2, 3))
            return V((x * w_, o + d * (-1.15 + .95 * abs(x)), t))


def body(name, k):
    """Narrow at the waist, wide and sharp at the chest, leaning forward. Guillaume, 2026-12-30: not a ball, more aggressive."""
    M, (rx, ry, h, g) = s.M, BODY[name]
    z = lambda t: .16 * g + (h - .16 * g) * t
    on = lambda t, x, out=0: (lambda p: V((p.x * rx, p.y * ry - out * g, z(p.z))))(hull(t, x))
    k.cyl((0, 0, 0), (0, 0, .12), RB - .12, M['dark'], n=12)
    k.loft((0, .04, .08), (0, .05, z(.4)), [(0, .5 * rx, .5 * ry), (1, .7 * rx, .74 * ry)], cham(.3), M['dark'])
    ring = lambda t, o: [(x * rx * w_ * o, (off + y * d * o) * ry, z(t)) for (x, y) in PROW for w_, d, off in [[(a[i] + (b[i] - a[i]) * (t - a[0]) / (b[0] - a[0])) for i in (1, 2, 3)] for a, b in zip(HULL, HULL[1:]) if a[0] <= t <= b[0]][:1]]

    def shell(ts, mat, o=1., bevel=.03):
        n = len(PROW); vs = [v for t in ts for v in ring(t, o)]
        k.mesh([V(v) for v in vs], [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(len(ts) - 1) for j in range(n)]
               + [tuple(range(n)), tuple(range((len(ts) - 1) * n, len(ts) * n))], mat, bevel, False)
    shell([.1, .36, .63], M['main']); shell([.62, .735], M['dark'], 1.03, .015); shell([.73, 1], M['main'])
    k.cyl((0, 0, h - .06), (0, 0, h + .14), .3, M['dark']); k.cyl((0, 0, h - .14), (0, 0, h + .05), .42 * g, M['blue'], n=6)
    # a blade down the prow, with the heart in it
    k.loft(on(.99, 0, .0), on(.7, 0, .06), [(0, .05 * g, .05), (.6, .14 * g, .09 * g), (1, .11 * g, .08 * g)], w.P, M['red'])
    k.loft(on(.7, 0, .05), on(.14, 0, .02), [(0, .13 * g, .08 * g), (.35, .16 * g, .1 * g), (1, .03 * g, .04 * g)], w.P, M['blue'])
    k.loft(on(.6, 0, .13), on(.36, 0, .13), [(0, .02, .03), (.4, .08 * g, .05), (1, .015, .03)], w.P, M['pin'])
    for x in (-1, 1):
        # eyes: two slits that frown, under a heavy brow
        a, b = on(.47, x * .2), on(.585, x * .8)
        k.loft(a, b, [(0, .05 * g, .08 * g), (.5, .07 * g, .13 * g), (1, .04 * g, .05 * g)], SQ, M['hole'])
        n = V((x * .62, -.75, -.2)).normalized() * .065 * g
        k.loft(a.lerp(b, .12) + n, a.lerp(b, .86) + n, [(0, .03, .03 * g), (.6, .03, .06 * g), (1, .02, .012)], SQ, M['yel'])
        # plates on the hood, and a tooth on each corner of the prow
        k.loft(on(.8, x * .2), on(.8, x * .94), [(0, .05 * g, .08 * g), (.55, .07 * g, .15 * g), (1, .03 * g, .05 * g)], SQ, M['blue'])
        k.loft(on(.68, x * .62, -.05), on(.63, x * .72, .42), [(0, .12 * g, .09 * g), (.5, .09 * g, .06 * g), (1, .012, .01)], w.P, M['steel'])
        # blades that rise from the collar
        k.loft((x * .52 * rx, .1 * ry, z(.78)), (x * .86 * rx, .62 * ry, h + .34 * g), [(0, .16 * g, .3 * g), (.45, .1 * g, .2 * g), (1, .012, .02)], w.P, M['blue'])
        k.loft((x * .66 * rx, .02 * ry, z(.86)), (x * .87 * rx, .52 * ry, h + .3 * g), [(0, .04 * g, .07 * g), (.5, .05 * g, .06 * g), (1, .01, .012)], w.P, M['red'])
        # fins under the shoulders, pointing back
        k.loft((x * .72 * rx, -.1 * ry, z(.34)), (x * 1.02 * rx, 1.12 * ry, z(.42)), [(0, .04, .06 * g), (.3, .06 * g, .17 * g), (1, .01, .02)], w.P, M['blue'])
        c = V((x * rx, 0, SHZ[name]))
        k.cyl(c - V((x * .2, 0, 0)), c + V((x * .06, 0, 0)), .24 * g, M['plate'], n=6)
        k.tor(c + V((x * .06, 0, 0)), (1, 0, 0), .15 * g, .035, M['pin'], n=6)
        # exhausts at the back
        k.cyl((x * .3 * rx, .8 * ry, z(.62)), (x * .34 * rx, 1.14 * ry, z(.7)), .11 * g, M['dark'], n=6); k.cyl((x * .335 * rx, 1.1 * ry, z(.69)), (x * .342 * rx, 1.16 * ry, z(.705)), .07 * g, M['pin'], n=6)
    for i, (x, y, zz) in enumerate(MOUNTS[name]):
        if i < 2:   # under the chest, one on each side
            k.beam((x, -.35 * ry, zz - .06), (x, y - .1, zz - .04), .17, .06, M['plate'], .15, .05)
        else:       # on a mast behind the shoulder
            k.beam((x * .62, .5 * ry, h - .5), (x, y + .5, zz - .16), .13, .13, M['dark'], .11, .11); k.beam((x, y + .62, zz - .2), (x, y - .14, zz - .06), .17, .08, M['blue'])
        s.port(k, (x, y, zz)); ports['torse_%s_%d' % (name, i)] = V((x, y, zz + .02))
    ports['epaule_' + name] = V((rx + .08, 0, SHZ[name])); ports['cou_' + name] = V((0, 0, h + .03))


SHZ = dict(petit=.76, moyen=.95, grand=1.18)
MOUNTS = dict(petit=[(-.46, -1.12, .2), (.46, -1.12, .2)], moyen=[(-.52, -1.3, .24), (.52, -1.3, .24), (-.95, .45, 2.08)],
              grand=[(-.64, -1.52, .3), (.64, -1.52, .3), (-1.12, .5, 2.42), (1.12, .5, 2.42)])
for b in BODY: part('corps_' + b, lambda k: body(b, k))
part('tete_casque', lambda k: s.helm(k))
part('tete_antenne', lambda k: s.ant(k))

# ---- arms: origin at the shoulder. The forearm ends in a cradle where a weapon takes the place of the hand
ARM = dict(petit=.95, moyen=1.25, grand=1.7)


def upper(k, g, name):
    M = s.M
    k.cyl((-.08, 0, 0), (.14 * g, 0, 0), .15 * g, M['dark']); k.sph((.2 * g, 0, -.02), .2 * g, M['dark'])
    k.loft((.17 * g, 0, .24 * g), (.28 * g, 0, -.34 * g), [(0, .17 * g, .22 * g), (.35, .28 * g, .33 * g), (1, .17 * g, .22 * g)], w.P, M['blue'])
    k.cyl((.26 * g, 0, -.2 * g), (.28 * g, .1 * g, -.62 * g), .1 * g, M['dark'])
    if name != 'petit': k.beam((.45 * g, -.12 * g, .02 * g), (.45 * g, .16 * g, .1 * g), .03, .06 * g, M['yel'], .02, .02)
    if name == 'grand':
        k.loft((.24 * g, .3 * g, .2 * g), (.24 * g, -.3 * g, .2 * g), [(0, .1 * g, .05), (.3, .24 * g, .09 * g), (.7, .24 * g, .09 * g), (1, .1 * g, .05)], w.P, M['red'])
        p = (.24 * g, 0, .29 * g); s.port(k, p); PORT(k, name, 0, p)


def fore(k, g, name):
    M = s.M; x = .28 * g; z = -.62 * g
    k.cyl((x - .16 * g, .1 * g, z), (x + .16 * g, .1 * g, z), .14 * g, M['steel'])
    k.loft((x, .24 * g, z), (x, -.34 * g, z + .01), [(0, .13 * g, .13 * g), (.35, .22 * g, .22 * g), (1, .17 * g, .18 * g)], w.P, M['main'])
    k.beam((x + .2 * g, .08 * g, z), (x + .19 * g, -.28 * g, z), .025, .09 * g, M['red'])
    k.cyl((x, -.3 * g, z), (x, -.4 * g, z), .16 * g, M['dark'], n=8)
    # the cradle: a tray with two jaws that close on the weapon
    k.loft((x, -.34 * g, z - .16 * g), (x, -.84 * g, z - .16 * g), [(0, .15 * g, .07 * g), (.4, .2 * g, .06 * g), (1, .13 * g, .035 * g)], SQ, M['blue'])
    for m in (-1, 1):
        k.loft((x + m * .17 * g, -.34 * g, z - .06 * g), (x + m * .19 * g, -.92 * g, z - .07 * g), [(0, .045 * g, .15 * g), (.5, .04 * g, .11 * g), (1, .012, .03 * g)], SQ, M['steel'])
    if name != 'petit':
        p = (x, -.56 * g, z - .1 * g); s.port(k, p); PORT(k, name, 0 if name == 'moyen' else 1, p)


def PORT(k, name, i, p):
    if k.m > 0: ports['bras_%s_%d' % (name, i)] = V((p[0], p[1], p[2] + .02))


for a, g in ARM.items():
    for side, m in (('d', 1), ('g', -1)):
        part('bras_%s_%s' % (a, side), lambda k: upper(k.at((0, 0, 0), m), g, a))
        part('avant_%s_%s' % (a, side), lambda k: fore(k.at((0, 0, 0), m), g, a))

# ---- weapon mount on the head
for h, z in (('casque', 1.0), ('antenne', .64)):
    part('support_tete_' + h, lambda k: (k.box((0, .05, z), (.3, .34, .1), s.M['dark'], prof=cham(.25)), s.port(k, (0, .05, z + .05))))
    ports['support_tete_' + h] = V((0, .05, z + .07))

# ---- decorations Guillaume chose on the images of 2026-12-29: shoulder plates, wings, horns, spikes. No effect in a fight
def plate(k, g, name):
    """Over the shoulder block. On the big arm it stays low and open: a weapon sits on top of that shoulder."""
    M = s.M; q = lambda x, y, z: V(((.85 * x + .1) * g, .85 * y * g, (.85 * z + .07) * g)); f = .85 * g
    secs = [(0, .42, .56), (.45, .44, .55), (1, .2, .34)] if name != 'grand' else [(0, .42, .56), (.6, .45, .56), (1, .38, .48)]
    top = .62 if name != 'grand' else .24
    k.loft(q(.1, 0, .02), q(.1 + (.14 if name != 'grand' else .03), 0, top), [(t, a * f, b * f) for t, a, b in secs], w.P, M['main'])
    k.loft(q(.14, 0, -.05), q(.165, 0, .09), [(0, .5 * f, .63 * f), (1, .48 * f, .61 * f)], w.P, M['red'])
    k.loft(q(.46, 0, .1), q(.68, 0, .7), [(0, .1 * f, .38 * f), (.5, .11 * f, .32 * f), (1, .03 * f, .1 * f)], w.P, M['blue'])
    k.cyl(q(.1, -.5, .2), q(.1, -.6, .2), .1 * f, M['pin'], n=6)


def spike(k, a, b, r):
    a, b = V(a), V(b)
    k.cyl(a, a.lerp(b, .22), r * 1.25, s.M['dark'], n=6); k.cyl(a.lerp(b, .15), b, r, s.M['steel'], r1=.006, n=6)


def wings(k, name):
    M, (rx, ry, h, g) = s.M, BODY[name]; g = g ** .7; z0 = .5 * h
    for m in (1, -1):
        q = k.at((0, 0, 0), m)
        q.box((.62 * g, ry * .93, z0 + .12), (.4 * g, .34 * g, .5 * g), M['dark'], prof=cham(.25)); q.cyl((.62 * g, ry + .08, z0 + .15), (.62 * g, ry + .16 * g, z0 + .15), .12 * g, M['pin'], n=6)

        def sheet(L, mat, y, d=.05):
            n = len(L)
            q.mesh([V((a * g, ry + (y - 1.12 + (b - 1.1) * .16 + o) * g, z0 + (b - 1.1) * g)) for o in (-d, d) for a, b in L],
                   [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], mat, .015)
        sheet([(.6, 1.0), (.95, 1.0), (1.72, 1.95), (2.2, 3.1), (1.62, 2.72), (1.02, 1.95), (.6, 1.35)], M['blue'], 1.2)
        sheet([(1.62, 1.83), (1.78, 1.93), (2.3, 3.2), (2.02, 3.06)], M['red'], 1.2, .075)
        sheet([(.72, 1.42), (.8, 1.4), (1.55, 2.45), (1.52, 2.55)], M['pin'], 1.2, .07)
        sheet([(.7, .95), (1.0, .9), (1.75, 1.35), (2.15, 1.85), (1.6, 1.68), (.95, 1.3)], M['main'], 1.32)


def horns(k):
    """From the middle of the ear, at the height of the horns' base."""
    M = s.M
    for m in (1, -1):
        q = k.at((0, 0, 0), m)
        q.cyl((.4, .05, -.02), (.6, .05, 0), .17, M['dark'], n=8); q.cyl((.58, .05, 0), (.66, .05, .02), .15, M['pin'], n=8)
        pts = [V((.55, .05, 0)), V((.9, 0, .06)), V((1.14, -.08, .32)), V((1.2, -.2, .68)), V((1.06, -.34, 1.04))]; rs = [.17, .155, .12, .075, .012]
        for i in range(4): q.cap(pts[i], pts[i + 1], rs[i], M['main'] if i < 2 else M['red'], r1=rs[i + 1], n=10)
        d = (pts[3] - pts[2]).normalized(); q.cyl(pts[2] - d * .04, pts[2] + d * .05, .135, M['dark'], n=10)


for b in BODY: part('ailes_' + b, lambda k: wings(k, b))
part('cornes', horns)
part('pointes_tete', lambda k: [spike(k, (0, y * 1.1, -.04), (0, y * 1.7, .45 - abs(y) * .4), .075) for y in (.0, .24, -.22)])
for side, m in (('d', 1), ('g', -1)):
    part('pointes_roue_' + side, lambda k: spike(k.at((0, 0, 0), m), (.36, 0, 0), (.8, 0, 0), .11))
    for a, g in ARM.items():
        part('epauliere_%s_%s' % (a, side), lambda k: plate(k.at((0, 0, 0), m), g, a))
        part('pointes_bras_%s_%s' % (a, side), lambda k: [spike(k.at((0, 0, 0), m), V(p) * g, V(q) * g, r * g) for p, q, r in
             [((.36, -.14, .1), (.78, -.22, .42), .09), ((.36, .16, .08), (.76, .28, .36), .09)] + ([((.2, 0, .2), (.26, 0, .66), .1)] if a != 'grand' else [((.42, 0, -.04), (.86, 0, .0), .09)])])
        part('pointes_avant_%s_%s' % (a, side), lambda k: [spike(k.at((0, 0, 0), m), V((.45, .1 - i * .15, -.62)) * g, V((.72 - i * .04, .12 - i * .15, -.6)) * g, .055 * g) for i in range(3)])

# ---- weapons (origin at the port)
BLADE = (0, -.62, .32)
part('fusil', lambda k: w.fusil(s, k))
part('scie', lambda k: w.scie(s, k), lambda i, _: not 4 <= i <= 18)
part('lame', lambda k: w.scie(s, k), lambda i, _: 4 <= i <= 18, BLADE)
part('flammes', lambda k: w.flammes(s, k), lambda i, m: m != s.fire.name and m != s.M['yel'].name)
part('roquettes', lambda k: w.roquettes(s, k))
part('pistolet', lambda k: w.pistolet(s, k))
part('taser', lambda k: w.taser(s, k))
part('mitraillette', lambda k: w.mitraillette(s, k))
part('canon', lambda k: w.canon(s, k))
part('rail', lambda k: w.rail(s, k))
part('mega', lambda k: w.mega(s, k))
# moving pieces are apart: the hammer slides forward, the barrels turn round their axis
part('pilon', lambda k: w.pilon(s, k), lambda i, _: not (i == 4 or i >= 9))
part('pilon_tete', lambda k: w.pilon(s, k), lambda i, _: i == 4 or i >= 9)
part('minigun', lambda k: w.minigun(s, k), lambda i, _: not 5 <= i <= 12)
part('minigun_canons', lambda k: w.minigun(s, k), lambda i, _: 5 <= i <= 12, (0, 0, .38))
part('roquette', lambda k: (k.cyl((0, .3, 0), (0, -.15, 0), .1, s.M['main'], n=8), k.cyl((0, -.15, 0), (0, -.42, 0), .1, s.M['red'], r1=.012, n=8),
                            k.cyl((0, .3, 0), (0, .36, 0), .07, s.M['pin'], n=8), k.beam((0, .32, 0), (0, .1, 0), .2, .015, s.M['blue']), k.beam((0, .32, 0), (0, .1, 0), .015, .2, s.M['blue'])))

# ---- arena
def pillar(k):
    M = s.M
    k.loft((0, 0, 0), (0, 0, .35), [(0, 1.35, 1.35), (.7, 1.35, 1.35), (1, 1.15, 1.15)], cham(.45), M['blue'])
    k.loft((0, 0, .3), (0, 0, 2.5), [(0, 1.0, 1.0), (.85, .95, .95), (1, .75, .75)], cham(.45), M['main'])
    k.cyl((0, 0, 1.55), (0, 0, 1.75), 1.0, M['dark'], n=8); k.cyl((0, 0, 1.6), (0, 0, 1.7), 1.03, M['pin'], n=8)
    k.cyl((0, 0, 2.45), (0, 0, 2.56), .45, M['red'], n=8)


def wall(k):
    M = s.M
    k.beam((-1.42, 0, .3), (1.42, 0, .3), .3, .3, M['blue']); k.beam((-1.36, -.05, .72), (1.36, -.05, .72), .22, .16, M['main'])
    k.beam((-1.1, -.29, .72), (1.1, -.29, .72), .03, .035, M['pin']); k.box((1.42, 0, .55), (.3, .75, 1.1), M['dark'], .8, .8); k.box((1.42, 0, 1.14), (.16, .3, .08), M['red'])


part('pilier', pillar)
part('mur', wall)

for o in sc.collection.objects: o.select_set(True)
os.makedirs(ROOT + '/models', exist_ok=True)
bpy.ops.export_scene.gltf(filepath=ROOT + '/models/parts.glb', export_format='GLB', export_yup=True, export_vertex_color='ACTIVE',
                          export_all_vertex_colors=False, export_animations=False, export_texcoords=False, export_materials='EXPORT')
g = lambda v: 'Vector3(%.3f, %.3f, %.3f)' % (v[0], v[2], -v[1])
with open(ROOT + '/scripts/part_data.gd', 'w') as f:
    f.write('class_name PartData\n## Written by tools/models/export.py: where the weapon goes on each arm and mount (Godot axes).\n\nconst PORTS := {\n')
    for k_, v in ports.items(): f.write('\t"%s": %s,\n' % (k_, g(v)))
    f.write('}\n')
for x in made: print(*x)
print('total', sum(t for _, t in made))
