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
AMBER = mat('amber', 'FF8A2A', .3, em=3); kinds['amber'] = 'glow'; colour['amber'] = (1, .5, .14, 1)
# Guillaume, 2027-01-02: simpler, one understood nothing any more. One rule for the colours: plates of the robot are white (tinted
# by team), joints are nearly black, what is fixed on it (weapons, modules) is gunmetal, and one orange mark each.
for n_, c_ in (('gun', '77818F'), ('gun2', '444C59')):
    m = mat(n_, c_, .35, .6); kinds[n_] = 'metal'; colour[n_] = tuple(int(c_[i:i + 2], 16) / 255 for i in (0, 2, 4)) + (1,)
ROBOT = s.M; GEAR = dict(s.M, main=bpy.data.materials['gun'], blue=bpy.data.materials['gun2'], yel=s.M['red'])
finals = {n: bpy.data.materials.new(n) for n in ('paint', 'metal', 'glow')}
made, ports = [], {}
LONE = {'roue', 'lame', 'roquette', 'minigun_canons', 'pilon_tete'}   # seen on their own, or turning: little shade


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
    bpy.context.view_layer.update()
    lit = [(l, o.data.color_attributes['Col'].data[l].color[:]) for p in o.data.polygons if o.data.materials[p.material_index].name.startswith('glow') for l in p.loop_indices]
    ao([o], .7 if name not in LONE else .3, .6, 30)
    for l, c in lit: o.data.color_attributes['Col'].data[l].color = c
    tri = sum(len(p.vertices) - 2 for p in o.data.polygons)
    made.append((name, tri))


# ---- bottoms (origin at the top of the hub, where the body sits)
ALL = [0, 60, 120, 180, 240, 300]
W4 = [(x, y) for x in (-.98, .98) for y in (-.72, .72)]
part('base_jambes', lambda k: s.chassis(k, [(.82, 0), (-.82, 0)]))
part('base_roues', lambda k: s.chassis(k, W4))
part('base_pattes', lambda k: s.chassis(k, [pol(RB + .05, a)[:2] for a in ALL]))
HIP, KNEE = (.84, 0, -.32), (.98, -.46, -.98)     # also in scripts/robot_view.gd
for side, m in (('d', 1), ('g', -1)):
    k2 = lambda k, m=m: s.leg(k.at((0, 0, 0), m))
    part('cuisse_' + side, k2, lambda i, _: i < 2, (HIP[0] * m, *HIP[1:]))
    part('tibia_' + side, k2, lambda i, _: i >= 2, (KNEE[0] * m, *KNEE[1:]))
part('garde_boue', lambda k: s.wheel(k, (0, 0, 0)), lambda i, _: i < 3)
part('roue', lambda k: s.wheel(k, (0, 0, 0)), lambda i, _: i >= 3)
part('patte', lambda k: s.insect(k, -90), None, pol(RB + .08, -90, -.18))

# ---- bodies: a bare armoured hull. Two shoulder sockets, and 2, 3 or 4 sockets for weapons, glowing when empty
#          half width, half depth, height, scale of the details
BODY = dict(petit=(.86, .82, 1.22, .86), moyen=(1.04, .98, 1.45, 1.0), grand=(1.36, 1.2, 1.75, 1.25))


# seen from above: a pointed prow with straight sides, wide shoulders, a cut back
PROW = [(0, -1.15), (1, -.2), (.94, .5), (.5, 1), (-.5, 1), (-.94, .5), (-1, -.2)]
# the hull from the waist to the neck: height, half width, half depth, how far it leans forward
HULL = [(.1, .42, .5, .02), (.22, .56, .62, -.02), (.62, 1.1, 1.08, -.1), (1, .56, .54, .08)]

def hull(t, x):
    """A point on the front of the hull: t up, x from the middle (0) to the shoulder (1 or -1)."""
    for a, b in zip(HULL, HULL[1:]):
        if t <= b[0]:
            f = (t - a[0]) / (b[0] - a[0]); w_, d, o = (a[i] + (b[i] - a[i]) * f for i in (1, 2, 3))
            return V((x * w_, o + d * (-1.15 + .95 * abs(x)), t))


def body(name, k):
    """Few big shapes: a prow, two shoulder slabs, an engine. No face: the head has the only one. Guillaume wants it aggressive, not
    round (2026-12-30), and simple (2027-01-02)."""
    M, (rx, ry, h, g) = s.M, BODY[name]
    z = lambda t: .16 * g + (h - .16 * g) * t
    on = lambda t, x, out=0: (lambda p: V((p.x * rx, p.y * ry - out * g, z(p.z))))(hull(t, x))
    k.cyl((0, 0, 0), (0, 0, .12), RB - .12, M['dark'], n=12)
    k.loft((0, .04, .08), (0, .05, z(.45)), [(0, .5 * rx, .5 * ry), (1, .68 * rx, .7 * ry)], cham(.3), M['dark'])
    ring = lambda t, o: [(x * rx * w_ * o, (off + y * d * o) * ry, z(t)) for (x, y) in PROW for w_, d, off in [[(a[i] + (b[i] - a[i]) * (t - a[0]) / (b[0] - a[0])) for i in (1, 2, 3)] for a, b in zip(HULL, HULL[1:]) if a[0] <= t <= b[0]][:1]]
    ts = [.22, .62, 1]; n = len(PROW); vs = [V(v) for t in ts for v in ring(t, 1.)]
    k.mesh(vs, [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(len(ts) - 1) for j in range(n)]
           + [tuple(range(n)), tuple(range((len(ts) - 1) * n, len(ts) * n))], M['main'], .03, False)
    k.cyl((0, 0, h - .1), (0, 0, h + .14), .34 * g, M['dark'], n=8)
    # the only mark: a blade down the prow
    k.loft(on(.97, 0, -.02), on(.6, 0, .05), [(0, .07 * g, .05), (.75, .2 * g, .1 * g), (1, .17 * g, .08 * g)], w.P, M['red'], .015, False)
    k.loft(on(.6, 0, .05), on(.3, 0, .0), [(0, .17 * g, .08 * g), (1, .015, .02)], w.P, M['red'], .015, False)
    for x in (-1, 1):
        # the arm hangs on a thick axle, a little away from the body: the lower weapon fits between them
        k.cyl((x * .6 * rx, 0, SHZ[name]), (x * (rx + (OUT + .03) * g), 0, SHZ[name]), .17 * g, M['dark'], n=8)
        # the shoulder: one slab that rises outwards, a weapon on top and another one hanging in front
        k.loft((x * .42 * rx, .06 * ry, h - .2 * g), (x * 1.3 * rx, .12 * ry, h + .01 * g), [(0, .44 * g, .1 * g), (.55, .6 * g, .2 * g), (1, .34 * g, .04 * g)], [(1, .2), (.3, 1), (-.3, 1), (-1, .2), (-.5, -1), (.5, -1)], M['main'], .02, False)
        k.box((x * 1.0 * rx, .08 * ry, h + .08 * g), (.44 * g, .48 * g, .16 * g), M['dark'], prof=cham(.25))
        k.loft((x * rx, -.05 * ry, h - .2 * g), (x * rx, -.45 * ry, LOW[name] + .04), [(0, .13 * g, .2 * g), (1, .15 * g, .2 * g)], SQ, M['dark'])
        for i, p in ((0, (x * 1.02 * rx, .06 * ry, h + .15 * g)), (2, (x * rx, -.45 * ry, LOW[name] + .08 * g))):
            ports['arme_%s_%d' % (name, i + (x > 0))] = V((p[0], p[1], p[2] + .02))
    # the back, which the player sees all the time: one block, one wide nozzle
    yb = .8 * ry
    k.loft((0, yb - .2 * g, z(.52)), (0, yb + .32 * g, z(.56)), [(0, .68 * g, .44 * g), (.6, .62 * g, .4 * g), (1, .5 * g, .28 * g)], cham(.3), M['dark'], .03)
    a = V((0, yb + .2 * g, z(.55)))
    k.loft(a, a + V((0, .28 * g, -.03 * g)), [(0, .36 * g, .12 * g), (1, .44 * g, .17 * g)], cham(.35), M['steel'])
    k.loft(a + V((0, .2 * g, -.02 * g)), a + V((0, .29 * g, -.03 * g)), [(0, .36 * g, .1 * g), (1, .36 * g, .1 * g)], cham(.35), AMBER, 0)
    ports['epaule_' + name] = V((rx + OUT * g, 0, SHZ[name])); ports['dos_' + name] = V((0, yb + .1 * g, z(.52) + .6 * g)); ports['cou_' + name] = V((0, 0, h + .03))


SHZ = dict(petit=.62, moyen=.78, grand=.95)
LOW = dict(petit=.3, moyen=.36, grand=.42)     # where the lower weapons stand
OUT = .36
for b in BODY: part('corps_' + b, lambda k: body(b, k))
part('tete_casque', lambda k: s.helm(k))
part('tete_antenne', lambda k: s.ant(k))

# ---- arms: origin at the shoulder. They carry nothing (Guillaume, 2027-01-01) and end in a claw
ARM = dict(petit=.95, moyen=1.25, grand=1.7)


def upper(k, g, name):
    """One pointed plate over the joint."""
    M = s.M
    k.cyl((-.08, 0, 0), (.3 * g, 0, 0), .17 * g, M['dark'], n=8)
    k.slab([(x * g, z * g) for x, z in [(.0, .2), (.3, .36), (.7, .6), (.6, .06), (.4, -.44), (.14, -.3)]], 1, 0, .46 * g, M['main'], .4, .6)
    k.cyl((.27 * g, 0, -.2 * g), (.28 * g, .1 * g, -.62 * g), .11 * g, M['dark'], n=8)


def fore(k, g, name):
    """One plate, and a claw of three blades."""
    M = s.M; x = .28 * g; z = -.62 * g
    k.slab([(y * g, z + w_ * g) for y, w_ in [(.62, .42), (.0, .26), (-.4, .17), (-.4, -.17), (-.02, -.27), (.28, -.1)]], 0, x, .25 * g, M['main'], .4, .66)
    k.cyl((x, -.3 * g, z), (x, -.48 * g, z), .17 * g, M['dark'], n=8)
    for a, b in (((-.1, -.44, .09), (-.07, -.94, .02)), ((.1, -.44, .09), (.07, -.94, .02)), ((0, -.44, -.12), (0, -.86, -.08))):
        k.beam((x + a[0] * g, a[1] * g, z + a[2] * g), (x + b[0] * g, b[1] * g, z + b[2] * g), .065 * g, .08 * g, M['steel'], .015 * g, .02 * g)


for a, g in ARM.items():
    for side, m in (('d', 1), ('g', -1)):
        part('bras_%s_%s' % (a, side), lambda k: upper(k.at((0, 0, 0), m), g, a))
        part('avant_%s_%s' % (a, side), lambda k: fore(k.at((0, 0, 0), m), g, a))

# ---- decorations Guillaume chose on the images of 2026-12-29: shoulder plates, wings, horns, spikes. No effect in a fight
def plate(k, g, name):
    """Over the shoulder of the arm, low enough to leave the weapon above it free."""
    M = s.M; q = lambda x, y, z: V(((.85 * x + .1) * g, .85 * y * g, (.85 * z + .07) * g)); f = .85 * g
    secs = [(0, .42, .56), (.45, .44, .55), (1, .2, .34)] if name != 'grand' else [(0, .42, .56), (.6, .45, .56), (1, .38, .48)]
    top = .62 if name != 'grand' else .24
    k.loft(q(.1, 0, .02), q(.1 + (.14 if name != 'grand' else .03), 0, top), [(t, a * f, b * f) for t, a, b in secs], w.P, M['main'])
    k.loft(q(.14, 0, -.05), q(.165, 0, .09), [(0, .5 * f, .63 * f), (1, .48 * f, .61 * f)], w.P, M['red'])


def spike(k, a, b, r):
    a, b = V(a), V(b)
    k.cyl(a, a.lerp(b, .22), r * 1.25, s.M['dark'], n=6); k.cyl(a.lerp(b, .15), b, r, s.M['steel'], r1=.006, n=6)


def wings(k, name):
    M, (rx, ry, h, g) = s.M, BODY[name]; g = g ** .7; z0 = .5 * h
    for m in (1, -1):
        q = k.at((0, 0, 0), m)
        q.box((.62 * g, ry * .93, z0 + .12), (.4 * g, .34 * g, .5 * g), M['dark'], prof=cham(.25))

        def sheet(L, mat, y, d=.05):
            n = len(L)
            q.mesh([V((a * g, ry + (y - 1.12 + (b - 1.1) * .16 + o) * g, z0 + (b - 1.1) * g)) for o in (-d, d) for a, b in L],
                   [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], mat, .015)
        sheet([(.6, 1.0), (.95, 1.0), (1.72, 1.95), (2.2, 3.1), (1.62, 2.72), (1.02, 1.95), (.6, 1.35)], M['main'], 1.2)
        sheet([(1.62, 1.83), (1.78, 1.93), (2.3, 3.2), (2.02, 3.06)], M['red'], 1.2, .075)
        sheet([(.7, .95), (1.0, .9), (1.75, 1.35), (2.15, 1.85), (1.6, 1.68), (.95, 1.3)], M['dark'], 1.32)


def horns(k):
    """From the middle of the ear, at the height of the horns' base."""
    M = s.M
    for m in (1, -1):
        q = k.at((0, 0, 0), m)
        q.cyl((.4, .05, -.02), (.6, .05, 0), .17, M['dark'], n=8)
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
s.M = GEAR
BLADE = (0, -.62, .32)
part('fusil', lambda k: w.fusil(s, k))
part('scie', lambda k: w.scie(s, k), lambda i, _: not 4 <= i <= 18)
part('lame', lambda k: w.scie(s, k), lambda i, _: 4 <= i <= 18, BLADE)
part('flammes', lambda k: w.flammes(s, k))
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

# ---- movement modules, on the back behind the head (Guillaume, 2027-01-01). Origin on the hump, +Y is the back
def jet(k, a, d, r, L):
    """A flared nozzle that glows inside."""
    a, d = V(a), V(d).normalized()
    k.cyl(a, a + d * L, r * .72, s.M['steel'], r1=r, n=12); k.tor(a + d * L, d, r * .9, r * .16, s.M['dark'], n=12); k.cyl(a + d * L * .8, a + d * (L + .01), r * .74, AMBER, n=12, bevel=0)


def module(name, k):
    M = s.M; P = cham(.3)
    k.box((0, .04, .04), (.56, .42, .12), M['plate'], prof=cham(.25))
    if name == 'saut':
        for x in (-.2, .2):
            k.cyl((x, .05, .08), (x, .08, .42), .13, M['dark'], n=10); k.cyl((x, .08, .4), (x, .11, .78), .07, M['steel'], n=10); k.spring((x, .08, .42), (x, .11, .76), .11, .022, M['yel'], 3)
            k.loft((x, .11, .74), (x, .12, .92), [(0, .16, .17), (1, .11, .12)], P, M['red'])
    elif name == 'esquive':
        k.cyl((-.42, .1, .28), (.42, .1, .28), .17, M['main'], n=12); k.cyl((-.12, .1, .28), (.12, .1, .28), .2, M['blue'], n=12)
        for x in (-1, 1): jet(k, (x * .4, .1, .28), (x, 0, -.1), .22, .26); k.beam((x * .2, .1, .44), (x * .42, .12, .6), .03, .1, M['red'], .02, .04)
    elif name == 'ruee':
        k.loft((0, -.14, .32), (0, .3, .32), [(0, .2, .18), (.4, .32, .29), (1, .24, .24)], P, M['red']); jet(k, (0, .26, .32), (0, 1, -.15), .3, .3)
        for x in (-1, 1): k.loft((x * .26, .05, .4), (x * .5, .42, .74), [(0, .04, .18), (1, .01, .05)], SQ, M['blue'])
    elif name == 'turbo':
        for x in (-.24, .24):
            k.cyl((x, -.2, .3), (x, .34, .26), .17, M['blue'], n=12); k.cyl((x, -.26, .305), (x, -.18, .3), .19, M['red'], n=12); jet(k, (x, .32, .26), (0, 1, -.08), .2, .24)
        k.loft((0, -.1, .42), (0, .36, .72), [(0, .05, .1), (.6, .04, .16), (1, .02, .06)], SQ, M['main'])
    elif name == 'coussin':
        c, ax = V((0, .2, .42)), V((0, .75, .6)).normalized()
        k.tor(c, ax, .38, .1, M['main'], n=20); k.tor(c + ax * .07, ax, .33, .03, M['pin'], n=20); k.cyl(c - ax * .12, c + ax * .1, .1, M['red'], n=10); k.beam((0, .02, .08), c - ax * .05, .12, .08, M['dark'])
        u = ax.orthogonal().normalized(); v = ax.cross(u)
        for i in range(6): a = math.pi / 3 * i; d = u * math.cos(a) + v * math.sin(a); k.beam(c + d * .08, c + d * .31, .06, .012, M['steel'])
    elif name == 'grappin':
        k.cyl((-.28, .1, .28), (.28, .1, .28), .2, M['dark'], n=12); k.cyl((-.2, .1, .28), (.2, .1, .28), .225, M['yel'], n=12)
        for x in (-.3, .3): k.cyl((x - .04, .1, .28), (x + .04, .1, .28), .28, M['blue'], n=10)
        k.cyl((0, .1, .4), (0, -.14, .78), .09, M['steel'], n=10); hook(k, V((0, -.14, .78)), V((0, -.5, .8)).normalized())
    elif name == 'jetpack':
        for x in (-.27, .27):
            k.cap((x, .12, .22), (x, .12, .68), .2, M['main'], n=12); k.cyl((x, .12, .36), (x, .12, .46), .21, M['red'], n=12); jet(k, (x, .14, .1), (0, .25, -1), .19, .24)
        k.box((0, .14, .5), (.22, .24, .5), M['blue'], prof=cham(.25)); k.box((0, .27, .56), (.1, .03, .22), M['pin'], bevel=0)
    elif name == 'planeur':
        for x in (-1, 1):
            k.cyl((x * .16, .08, .1), (x * .2, .1, .34), .08, M['dark'], n=8); sail(k, x, (.2, .1, .3), [(0, 0), (.5, .75), (.55, 1.0), (.2, .85), (-.05, .3)], .0)
    elif name == 'semelles':
        pts = [V((.27 * math.cos(a), .12, .42 - .27 * math.sin(a))) for a in [math.pi * i / 8 for i in range(9)]]
        for a, b in zip(pts, pts[1:]): k.beam(a, b, .11, .1, M['red'])
        for x in (-.27, .27): k.beam((x, .12, .4), (x, .12, .62), .1, .11, M['red']); k.beam((x, .12, .62), (x, .12, .84), .1, .11, M['steel'])
        k.beam((-.14, .12, .78), (.14, .12, .78), .03, .03, M['pin'], bevel=0)
    elif name == 'teleport':
        c = V((0, .14, .5)); k.tor(c, (0, 1, 0), .34, .08, M['dark'], n=18); k.tor(c + V((0, .07, 0)), (0, 1, 0), .33, .035, M['pin'], n=18); k.sph(c, .15, M['eye'], n=10, m=6)
        for i in range(3): a = math.pi * (.5 + 2 * i / 3); k.box(c + V((.36 * math.cos(a), 0, .36 * math.sin(a))), (.2, .26, .2), M['main'], prof=cham(.3))
    elif name == 'balise':
        k.cyl((0, .1, .1), (0, .1, .3), .2, M['blue'], n=10); k.cyl((0, .1, .3), (0, .1, .95), .04, M['steel'], n=8); k.sph((0, .1, 1.0), .1, M['pin'], n=10, m=6)
        k.loft((0, .14, .5), (0, .34, .6), [(0, .06, .06), (1, .3, .3)], rnd(12), M['main']); k.cyl((0, .2, .53), (0, .4, .63), .025, M['red'], n=6)
    elif name == 'tremplin':
        k.box((0, .16, .42), (.78, .14, .66), M['dark'], prof=cham(.2)); k.box((0, .25, .42), (.66, .05, .54), M['blue'])
        for z in (.28, .44):
            for x in (-1, 1): k.beam((x * .22, .29, z), (0, .29, z + .15), .045, .02, M['yel'])


def hook(k, c, d):
    M = s.M; u = V((1, 0, 0)); v = d.cross(u)
    k.cyl(c - d * .05, c + d * .14, .06, M['steel'], n=8)
    for i in range(3):
        a = 2 * math.pi * i / 3 + .5; o = u * math.cos(a) + v * math.sin(a)
        k.beam(c + d * .12, c + d * .2 + o * .2, .04, .05, M['red'], .035, .04); k.beam(c + d * .2 + o * .2, c + d * .02 + o * .28, .035, .04, M['steel'], .012, .012)


def sail(k, x, o, L, lie, size=1.):
    """A thin wing through points (out, up), leaning back; lie = 1 makes it flat."""
    def put(a, b, y): return V((x * (o[0] + a * size), o[1] + y + b * (.3 + lie * .7) * size, o[2] + b * size * (1 - lie) + a * .12 * lie))
    n = len(L)
    for mat, grow, d in ((s.M['main'], 1, .025), (s.M['pin'], .55, .032)):
        mx, my = sum(a for a, _ in L) / n, sum(b for _, b in L) / n; Q = [(mx + (a - mx) * grow, my + (b - my) * grow) for a, b in L]
        up = V((0, 0, d)) if lie else V((0, d, 0))
        k.mesh([put(a, b, 0) - up for a, b in Q] + [put(a, b, 0) + up for a, b in Q], [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], mat, .01)


MODULES = ['saut', 'esquive', 'ruee', 'turbo', 'coussin', 'grappin', 'jetpack', 'planeur', 'semelles', 'teleport', 'balise', 'tremplin']
for m in MODULES: part('dos_' + m, lambda k: module(m, k))
part('planeur_ouvert', lambda k: (k.box((0, .04, .04), (.56, .42, .12), s.M['plate'], prof=cham(.25)),
     [sail(k, x, (.1, -.2, .34), [(0, 0), (1.7, .35), (2.3, .9), (1.5, .8), (.1, 1.0)], 1) for x in (-1, 1)], k.beam((0, -.2, .34), (0, .7, .34), .1, .06, s.M['red'])))
part('crochet', lambda k: hook(k, V((0, 0, 0)), V((0, -1, 0))))
part('balise_sol', lambda k: (k.cyl((0, 0, 0), (0, 0, .16), .6, s.M['dark'], r1=.45, n=10), k.tor((0, 0, .14), (0, 0, 1), .44, .05, s.M['pin'], n=16), k.cyl((0, 0, .1), (0, 0, 1.3), .07, s.M['steel'], n=8), k.sph((0, 0, 1.4), .17, s.M['pin'], n=10, m=6)))


def pad(k):
    M = s.M
    k.box((0, 0, .08), (2.6, 2.6, .16), M['dark'], prof=cham(.2)); k.box((0, 0, .2), (2.2, 2.2, .1), M['blue'], prof=cham(.2))
    for y in (.55, .1, -.35):
        for x in (-1, 1): k.beam((x * .6, y, .27), (0, y - .4, .27), .11, .02, M['yel'])
    for x in (-1, 1): k.beam((x * 1.05, -1, .2), (x * 1.05, 1, .2), .05, .05, M['pin'], bevel=0)


part('tremplin_sol', pad)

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
