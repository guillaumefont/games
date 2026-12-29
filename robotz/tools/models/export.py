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
HB = dict(compact=1.35, large=1.65)
RT = dict(compact=.62, large=.95)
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

# ---- bodies and heads
for b in HB: part('corps_' + b, lambda k: getattr(s, b)(k, HB[b]))
part('tete_casque', lambda k: s.helm(k))
part('tete_antenne', lambda k: s.ant(k))

# ---- arms: origin at the middle of the body's top; the weapon port is recorded for each
def arm(name, body, size, angs, phi):
    rt = RT[body]; got = []
    s.port = lambda k, c: (got.append(k.o + V((c[0] * k.m, c[1], c[2]))), W_port(k, c))
    part(name, lambda k: getattr(s, size)(k, angs, phi, rt))
    del s.port
    ports[name] = got[0] + V((0, 0, .02))


def W_port(k, c): w.W.port(s, k, c)


def over(k):
    """The third small arm of a large body: it reaches over the shoulder from the back."""
    M = s.M; s.armmount(k, [60, 120], RT['large'])
    k.beam((0, .82, .06), (.75, 1.0, .7), .14, .07, M['plate']); k.sph((.75, 1.0, .75), .18, M['dark'])
    k.loft((.75, 1.15, .8), (.8, .15, .98), [(0, .14, .14), (.35, .22, .22), (1, .18, .17)], w.P, M['main'])
    k.beam((.98, .85, .85), (.99, .3, .95), .025, .09, M['red'])
    k.box((.8, .12, .98), (.34, .34, .24), M['dark'], prof=cham(.25)); s.port(k, (.8, .12, 1.1))


w.W.over = lambda self, k, *a: over(k)
arm('bras_compact_petit_d', 'compact', 'small', [-45, 45], 0)
arm('bras_compact_petit_g', 'compact', 'small', [135, 225], 180)
arm('bras_compact_moyen_g', 'compact', 'medium', [135, 225, 315], 180)
arm('bras_compact_grand_g', 'compact', 'big', [45, 135, 225, 315], 180)
arm('bras_large_petit_d', 'large', 'small', [-60, 0], -30)
arm('bras_large_petit_g', 'large', 'small', [180, 240], 210)
arm('bras_large_petit_h', 'large', 'over', None, None)
arm('bras_large_moyen_d', 'large', 'medium', [-60, 0, 60], 0)
arm('bras_large_moyen_g', 'large', 'medium', [120, 180, 240], 180)
arm('bras_large_grand_g', 'large', 'big', [60, 120, 180, 240], 150)

# ---- weapon mounts on the body and the head
def chest(k, y):
    k.beam((0, -.4, .27), (0, y - .12, .29), .2, .07, s.M['plate'], .17, .05); s.port(k, (0, y, .32))


def pylon(k, h, x):
    M = s.M
    k.beam((x * .7, 1.0, h - .6), (x, 1.05, h + .55), .13, .13, M['dark'], .11, .11)
    k.beam((x, 1.15, h + .5), (x, .35, h + .62), .17, .08, M['blue']); s.port(k, (x, .5, h + .68))


for b, y in (('compact', -1.2), ('large', -1.35)):
    part('support_avant_' + b, lambda k: chest(k, y)); ports['support_avant_' + b] = V((0, y, .34))
    x = -.55 if b == 'compact' else -.75
    part('support_haut_' + b, lambda k: pylon(k, HB[b], x)); ports['support_haut_' + b] = V((x, .5, HB[b] + .7))
for h, z in (('casque', 1.0), ('antenne', .64)):
    part('support_tete_' + h, lambda k: (k.box((0, .05, z), (.3, .34, .1), s.M['dark'], prof=cham(.25)), s.port(k, (0, .05, z + .05))))
    ports['support_tete_' + h] = V((0, .05, z + .07))

# ---- weapons (origin at the port)
BLADE = (0, -.62, .32)
part('fusil', lambda k: w.fusil(s, k))
part('scie', lambda k: w.scie(s, k), lambda i, _: not 4 <= i <= 18)
part('lame', lambda k: w.scie(s, k), lambda i, _: 4 <= i <= 18, BLADE)
part('flammes', lambda k: w.flammes(s, k), lambda i, m: m != s.fire.name and m != s.M['yel'].name)
part('roquettes', lambda k: w.roquettes(s, k))
part('pistolet', lambda k: w.pistolet(s, k))
part('taser', lambda k: w.taser(s, k))
part('boulons', lambda k: w.boulons(s, k))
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
