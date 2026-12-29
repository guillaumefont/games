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

# ---- bodies: a bare armoured ball. Two shoulder sockets, and 2, 3 or 4 sockets for weapons, glowing when empty
#          half width, half depth, height, scale of the details
BODY = dict(petit=(.86, .82, 1.22, .86), moyen=(1.04, .98, 1.45, 1.0), grand=(1.36, 1.2, 1.75, 1.25))


def body(name, k):
    M, (rx, ry, h, g) = s.M, BODY[name]
    k.cyl((0, 0, 0), (0, 0, .12), RB - .12, M['dark'], n=12)
    k.loft((0, 0, .1), (0, 0, .42 * g), [(0, .5, .44), (1, .7 * rx, .66 * ry)], cham(.3), M['dark'])
    k.loft((0, 0, .2 * g), (0, 0, h - .02), [(0, .5 * rx, .5 * ry), (.18, .84 * rx, .84 * ry), (.45, rx, ry), (.7, .97 * rx, .96 * ry), (.88, .78 * rx, .78 * ry), (1, .5 * rx, .5 * ry)], cham(.42), M['main'])
    k.cyl((0, 0, h - .04), (0, 0, h + .14), .3, M['dark'])
    k.cyl((0, 0, h - .1), (0, 0, h + .04), .4 * g, M['blue'], n=8)
    z = .56 * h
    for x in (-1, 1):
        # chest plates, with the lights of the style
        k.loft((x * .4 * rx, -.8 * ry, .42 * h), (x * .5 * rx, -.8 * ry, .84 * h), [(0, .2 * g, .1), (.5, .34 * g, .24 * g), (1, .24 * g, .1)], w.P, M['blue'])
        for i in range(2 if name == 'petit' else 3 if name == 'grand' else 2):
            k.beam((x * .52 * rx, -.92 * ry, z + (i * .11 - .02) * g), (x * .5 * rx, -1.07 * ry - .02, z + (i * .11 - .03) * g), .17 * g, .034 * g, M['yel'], .14 * g, .02)
        c = V((x * rx, 0, SHZ[name]))
        k.cyl(c - V((x * .12, 0, 0)), c + V((x * .06, 0, 0)), .24 * g, M['plate'], n=6)
        k.tor(c + V((x * .06, 0, 0)), (1, 0, 0), .15 * g, .035, M['pin'], n=6)
        if name == 'grand': k.loft((x * .55, .95, .7), (x * .7, 1.3, 1.55), [(0, .2, .2), (.5, .26, .24), (1, .1, .1)], w.P, M['blue'])
    k.cyl((0, -.85 * ry, z), (0, -ry - .05, z), .2 * g, M['dark'], n=6); k.cyl((0, -ry - .03, z), (0, -ry - .08, z), .14 * g, M['pin'], n=6)
    k.beam((0, -.5 * ry, .3 * g), (0, -.78 * ry, .17 * g), .2 * g, .1 * g, M['red'], .12 * g, .06)
    for i, (x, y, zz) in enumerate(MOUNTS[name]):
        if i < 2:   # under the chest, one on each side
            k.beam((x, -.45 * ry, zz - .06), (x, y - .1, zz - .04), .17, .06, M['plate'], .15, .05)
        else:       # on a mast behind the shoulder
            k.beam((x * .72, .62 * ry, h - .55), (x, y + .5, zz - .16), .13, .13, M['dark'], .11, .11); k.beam((x, y + .62, zz - .2), (x, y - .14, zz - .06), .17, .08, M['blue'])
        s.port(k, (x, y, zz)); ports['torse_%s_%d' % (name, i)] = V((x, y, zz + .02))
    ports['epaule_' + name] = V((rx + .08, 0, SHZ[name])); ports['cou_' + name] = V((0, 0, h + .03))


SHZ = dict(petit=.76, moyen=.95, grand=1.18)
MOUNTS = dict(petit=[(-.46, -1.12, .2), (.46, -1.12, .2)], moyen=[(-.52, -1.3, .24), (.52, -1.3, .24), (-.95, .45, 2.08)],
              grand=[(-.64, -1.52, .3), (.64, -1.52, .3), (-1.12, .5, 2.42), (1.12, .5, 2.42)])
for b in BODY: part('corps_' + b, lambda k: body(b, k))
part('tete_casque', lambda k: s.helm(k))
part('tete_antenne', lambda k: s.ant(k))

# ---- arms with a fist: origin at the shoulder. The forearm is apart, it shoots forward to punch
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
    k.loft((x, .2 * g, z), (x, -.5 * g, z + .02), [(0, .13 * g, .13 * g), (.3, .21 * g, .21 * g), (1, .2 * g, .2 * g)], w.P, M['main'])
    k.beam((x + .2 * g, .05 * g, z), (x + .2 * g, -.42 * g, z), .025, .09 * g, M['red'])
    k.cyl((x, -.46 * g, z), (x, -.56 * g, z), .17 * g, M['dark'], n=8)
    # the fist: a block of armour, four knuckles and a thumb
    k.box((x, -.72 * g, z), (.48 * g, .36 * g, .46 * g), M['blue'], prof=cham(.2))
    for i in range(4): k.box((x - .165 * g + i * .11 * g, -.93 * g, z + .06 * g), (.095 * g, .12 * g, .26 * g), M['steel'])
    k.box((x, -.95 * g, z - .13 * g), (.4 * g, .06 * g, .09 * g), M['dark']); k.box((x - .25 * g, -.8 * g, z + .05 * g), (.09 * g, .3 * g, .13 * g), M['steel'])
    if name != 'petit':
        p = (x, -.14 * g, z + .2 * g); s.port(k, p); PORT(k, name, 0 if name == 'moyen' else 1, p)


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
        part('pointes_poing_%s_%s' % (a, side), lambda k: [spike(k.at((0, 0, 0), m), V((.28 - .165 + i * .11, -.97, -.54)) * g, V((.28 - .165 + i * .11, -1.24, -.52)) * g, .045 * g) for i in range(4)])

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
