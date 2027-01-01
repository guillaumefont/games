"""Builds the platform in the sky and exports it to models/arena.glb: python3 tools/models/arena.py (needs bpy).

The walls come from scripts/sim.gd (`HALF`): the drawing always stands where the fight says there is cover.
Everything is original. Blender's -Y becomes +Z in Godot, so a point (x, z) of the fight is drawn at (x, -z).
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from kit import *
ROOT = os.path.join(HERE, '..', '..')
src = open(ROOT + '/scripts/sim.gd').read()
WIDE, LONG = (float(re.search(r'const %s := ([\d.]+)' % n, src).group(1)) for n in ('WIDE', 'LONG'))
HALF = eval(re.search(r'const HALF := (\[\[.*?\]\])', src, re.S).group(1))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
CFG.update(smooth=True, bevel=.035, seg=16, bs=1)
M = {n: bpy.data.materials.new(n) for n in ('floor', 'paint', 'glow')}
COL = dict(grey='9AA3AD', light='C3CAD2', mid='737C87', dark='3A4049', black='22262C', red='C9302B', deep='8E1F20', yellow='F5A81C', green='4DFF6A', blue='4FA8FF', white='E9EDF0', steel='5B646F', hook='E8B422')
mats = {n: bpy.data.materials.new('c_' + n) for n in COL}
GLOW = {'green', 'blue'}
g = mats
C = {m.name: tuple(int(COL[n][i:i + 2], 16) / 255 for i in (0, 2, 4)) + (1,) for n, m in mats.items()}
groups = {}


def draw(group, fn, turn=0, at=(0, 0), **k):
    """Draws in a group (one mesh), turned half a turn for the other half of the platform."""
    e = bpy.data.objects.new('e', None); sc.collection.objects.link(e)
    fn(K(e), **k)
    obs = [o for o in sc.collection.objects if o.parent == e]
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs: o.parent = None; o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]; bpy.ops.object.convert(target='MESH')
    for o in obs:
        for v in o.data.vertices:
            x, y = v.co.x + at[0], v.co.y - at[1]
            v.co = (x, y, v.co.z) if not turn else (-x, -y, v.co.z)
    bpy.data.objects.remove(e); groups.setdefault(group, []).extend(obs)


def container(k, c, sx, sy, h, body='grey', strap=True):
    """A shipping box: posts and rails round panels set back, doors with latches, straps."""
    x, y, z = c; a, b = sx / 2, sy / 2
    k.box((x, y, z + h / 2), (sx - .22, sy - .22, h - .1), g['mid' if body == 'grey' else 'deep'], bevel=0)
    for i in (-1, 1):
        for j in (-1, 1): k.box((x + i * (a - .11), y + j * (b - .11), z + h / 2), (.22, .22, h - .04), g[body])
    for zz in (z + .12, z + h - .12):
        for j in (-1, 1):
            k.box((x, y + j * (b - .1), zz), (sx - .4, .2, .2), g[body]); k.box((x + j * (a - .1), y, zz), (.2, sy - .4, .2), g[body])
    k.box((x, y, z + h - .03), (sx - .3, sy - .3, .06), g['mid' if body == 'grey' else 'deep'], bevel=0)
    for side in range(4):
        L, D = (sx, b) if side < 2 else (sy, a); s_ = 1 if side % 2 else -1
        put = (lambda u, o, zz, w, d, hh, m, **q: k.box((x + u, y + s_ * (D + o), z + zz), (w, d, hh), g[m], **q)) if side < 2 else (lambda u, o, zz, w, d, hh, m, **q: k.box((x + s_ * (D + o), y + u, z + zz), (d, w, hh), g[m], **q))
        n = max(1, round(L / 1.55)); w = (L - .5) / n
        for i in range(n):
            u = -L / 2 + .25 + w * (i + .5)
            put(u, -.09, h / 2, w - .16, .1, h - .62, body, bevel=.05)
            put(u, -.03, h * .56, w * .5, .05, h * .34, 'mid' if body == 'grey' else 'deep', bevel=.02)
            if i % 2 == 0: put(u + w * .3, -.02, h * .3, .1, .07, .26, 'dark', bevel=0)
        if strap and n > 2:
            for i in (1, n - 1): put(-L / 2 + .25 + w * i, .0, h / 2, .15, .1, h, 'yellow', bevel=.015)


def stack(k, hx, hy, h):
    levels = max(1, round(h / 2.6)); z = 0
    for l in range(levels):
        long_x = hx >= hy; L = (hx if long_x else hy) * 2; S = (hy if long_x else hx) * 2
        n = max(1, round(L / 5.6)); off = [0, .1, -.06][l % 3]
        for i in range(n):
            u = -L / 2 + L / n * (i + .5); w = L / n - .1
            body = 'red' if (l + i + round(hx * 7)) % 4 == 1 and l == levels - 1 else 'grey'
            container(k, (u, off, z) if long_x else (off, u, z), *((w, S - .2) if long_x else (S - .2, w)), h / levels - .03, body)
        z += h / levels
    k.box((hx * .3, -hy * .25, h + .14), (1.1, .8, .28), g['dark']); k.box((-hx * .4, hy * .2, h + .1), (.7, 1.0, .2), g['steel'])


def barrier(k, hx, hy, h):
    turned = hy > hx
    if turned: hx, hy = hy, hx
    sw = (lambda p: (p[1], p[0], p[2])) if turned else (lambda p: p)
    box = lambda c, s_, m, **q: k.box(sw(c), sw(s_), g[m], **q)
    n = max(1, round(hx * 2 / 3)); w = hx * 2 / n
    for i in range(n):
        u = -hx + w * (i + .5)
        box((u, 0, .28), (w - .1, hy * 2, .56), 'dark'); box((u, 0, h * .55), (w - .2, hy * 1.45, h * .82), 'red', bevel=.12)
        for s_ in (-1, 1):
            box((u, s_ * hy * .74, h * .56), (w - .9, .1, h * .5), 'deep', bevel=.04); box((u, s_ * hy * .78, h * .7), (w * .34, .1, .2), 'yellow', bevel=.02)
            for q in (-1, 1): box((u + q * (w / 2 - .32), s_ * hy * .76, h * .5), (.24, .2, h * .78), 'light', bevel=.04)
            box((u, s_ * hy * .86, .62), (w - .7, .12, .1), 'blue', bevel=0)
        box((u, 0, h - .08), (w - .3, hy * 1.2, .26), 'steel')
    for q in (-1, 1): box((q * (hx - .2), 0, h * .5), (.36, hy * 1.8, h), 'steel')


def tank(k, hx, hy, h):
    k.cyl((0, 0, 0), (0, 0, .4), hx, g['dark'], n=8)
    for x, y in ((-.72, -.72), (.72, -.72), (-.72, .72), (.72, .72)):
        k.cyl((x, y, .35), (x, y, h - .5), .62, g['red'], n=12); k.sph((x, y, h - .5), (.62, .62, .4), g['red'], n=12, m=6)
        for z in (h * .3, h * .62): k.cyl((x, y, z), (x, y, z + .22), .66, g['light'], n=12)
        k.cyl((x, y, h - .2), (x, y, h + .05), .16, g['yellow'], n=8)
    for z in (.9, h * .5, h - .8):
        for s_ in (-1, 1): k.beam((-1.55, s_ * 1.5, z), (1.55, s_ * 1.5, z), .07, .1, g['steel']); k.beam((s_ * 1.5, -1.55, z), (s_ * 1.5, 1.55, z), .1, .07, g['steel'])
    for x in (-1.5, 1.5):
        for y in (-1.5, 1.5): k.box((x, y, h * .46), (.2, .2, h * .92), g['mid'])


def crate(k, hx, hy, h):
    container(k, (0, 0, 0), hx * 2, hy * 2, h * .97, 'grey', False)
    for x in (-1, 1):
        for y in (-1, 1): k.cyl((x * hx * .45, y * hy * .45, h * .95), (x * hx * .45, y * hy * .45, h * 1.02), .5, g['dark'], n=14); k.cyl((x * hx * .45, y * hy * .45, h * 1.0), (x * hx * .45, y * hy * .45, h * 1.04), .36, g['light'], n=14)


LOOK = dict(stack=stack, barrier=barrier, tank=tank, crate=crate)
for turn in (0, 1):
    for x, z, hx, hz, h, look in HALF:
        draw('abris_%d' % (2 * turn + (x > 0)), LOOK[look], turn, (x, z), hx=hx, hy=hz, h=h)


def rim(k):
    """One half of the edge: a red parapet with lights, and the thickness of the platform under it."""
    W, L = WIDE + .6, LONG + .6
    def run(a, b, out):
        a, b, out = V(a), V(b), V(out); n = max(1, round((b - a).length / 6)); d = (b - a) / n; u = d.normalized()
        for i in range(n):
            p, q = a + d * i + u * .06, a + d * (i + 1) - u * .06; up = V((0, 0, 1))
            k.loft(p + up * .5, q + up * .5, [(0, .62, .5), (1, .62, .5)], cham(.35), g['red'])
            k.beam(p + u * .5 + up * 1.02, q - u * .5 + up * 1.02, .3, .07, g['deep'])
            k.beam(p + u * .9 - out * .6 + up * .62, q - u * .9 - out * .6 + up * .62, .05, .06, g['blue'], bevel=0)
            k.box(p + out * .1 + up * .62, (.9, .9, 1.3), g['dark']); k.box(p + out * .1 + up * 1.3, (.55, .55, .16), g['light'])
            k.beam(p - up * .9, q - up * .9, .8, .9, g['steel']); k.beam(p + out * .5 - up * 1.0, q + out * .5 - up * 1.0, .5, .25, g['red'])
            k.beam(p + up * -1.8, p - out * 5 + up * -5.2, .5, .5, g['dark'])
    run((-W, 0, 0), (-W, -L + 5, 0), (-1, 0, 0)); run((-W, -L + 5, 0), (-W + 5, -L, 0), V((-1, -1, 0)).normalized())
    run((-W + 5, -L, 0), (W - 5, -L, 0), (0, -1, 0)); run((W - 5, -L, 0), (W, -L + 5, 0), V((1, -1, 0)).normalized()); run((W, -L + 5, 0), (W, 0, 0), (1, 0, 0))


def gate(k):
    """The great arch at the end of the platform, and the two towers beside it."""
    y = -LONG - 4.5
    for s_ in (-1, 1):
        k.loft((s_ * 21, y, -4), (s_ * 17.5, y, 9), [(0, 2.6, 2.2), (.55, 2.2, 1.9), (1, 1.7, 1.5)], cham(.3), g['red'], bevel=.1)
        k.beam((s_ * 19.0, y + 1.9, 1.5), (s_ * 17.7, y + 1.6, 7.5), .5, .22, g['dark']); k.beam((s_ * 18.9, y + 2.15, 2.4), (s_ * 18.0, y + 1.85, 6.4), .12, .08, g['blue'], bevel=0)
        k.loft((s_ * 17.9, y, 8.3), (s_ * 9.5, y, 11.2), [(0, 1.6, 1.3), (1, 1.5, 1.0)], cham(.3), g['red'], bevel=.1)
        k.box((s_ * 13.5, y, 11.1), (5, 2.2, .6), g['dark'])
    k.loft((-10, y, 11.2), (10, y, 11.2), [(0, 1.5, 1.0), (.5, 1.9, 1.1), (1, 1.5, 1.0)], cham(.3), g['mid'], bevel=.1)
    for x in (-6, 0, 6): k.box((x, y + 1.6, 11.2), (3.6, .3, 1.1), g['light']); k.box((x, y + 1.8, 11.2), (2.8, .1, .3), g['blue'], bevel=0)
    k.cyl((0, y, 12), (0, y, 13.6), 3.2, g['red'], r1=2.4, n=12); k.cyl((0, y, 13.5), (0, y, 14), 1.4, g['dark'], n=12)
    # a deck behind it, full of boxes
    k.box((0, y - 7, -1.2), (34, 12, 2.2), g['steel'])
    for x, n_ in ((-12, 2), (-5.5, 1), (4, 3), (12, 2)):
        for l in range(n_): container(k, (x + .2 * l, y - 7, l * 2.6 - .1), 5.6, 4.4, 2.56, 'red' if (l + int(x)) % 2 else 'grey')


def tower(k, x, y, h):
    k.cyl((x, y, -14), (x, y, h), 1.6, g['dark'], n=14)
    for z, r, t in ((-2, 3.6, 1.8), (h * .45, 2.5, 1.2), (h * .78, 3.3, 3.0)):
        k.cyl((x, y, z), (x, y, z + t), r, g['red'], n=16, bevel=.14); k.cyl((x, y, z - .5), (x, y, z), r * .8, g['mid'], n=16); k.cyl((x, y, z + t), (x, y, z + t + .4), r * .84, g['light'], n=16)
        k.cyl((x, y, z + t * .45), (x, y, z + t * .55), r + .03, g['blue'], n=16, bevel=0)
    k.cyl((x, y, h), (x, y, h + 1), 2.1, g['steel'], r1=1.2, n=14); k.cyl((x, y, h + 1), (x, y, h + 5), .12, g['light'], n=6)


def crane(k, x, y, s_):
    k.box((x, y, .4), (3.2, 3.2, 3.2), g['dark']); k.box((x, y, 5.2), (1.5, 1.5, 7), g['red'], .8, .8); k.box((x, y, 8.9), (2.6, 2.4, 1.6), g['red']); k.box((x - s_ * .2, y - 1.25, 9), (1.3, .15, .8), g['blue'], bevel=0)
    a, b = V((x, y, 9.6)), V((x - s_ * 9, y - 1.5, 15.5)); k.loft(a, b, [(0, .6, .8), (1, .4, .45)], SQ, g['red']); k.beam(a + V((0, 0, .9)), b + V((0, 0, .55)), .12, .1, g['light'])
    k.box(b, (1.2, 1.1, 1.0), g['dark']); k.cyl(b, b - V((0, 0, 1.6)), .06, g['black'], n=6); c = b - V((0, 0, 2.1))
    k.box(c, (1.7, 1.0, .9), g['hook']); k.box(c - V((0, 0, .7)), (.5, .4, .6), g['dark']); k.box((x + s_ * 1.9, y, 9.4), (1.6, 1.8, 1.3), g['steel'])


for turn in (0, 1):
    draw('bord_%d' % turn, rim, turn); draw('portique_%d' % turn, gate, turn)
    draw('tours_%d' % turn, lambda k: (tower(k, 32, -30, 21), tower(k, -35, -12, 15), crane(k, WIDE + 3.2, -9, 1), crane(k, -WIDE - 3.2, -27, -1)), turn)

# ---- the floor: a fine grid so that the shade of the walls falls on it, and the markings just over it
W, L = WIDE + .6, LONG + .6
nx, ny = 66, 114
vs, fs = [], []
for j in range(ny + 1):
    for i in range(nx + 1):
        x, y = -W + 2 * W * i / nx, -L + 2 * L * j / ny
        c = abs(x) + abs(y) - (W + L - 5)     # cut corners
        if c > 0: x -= math.copysign(c / 2, x); y -= math.copysign(c / 2, y)
        vs.append((x, y, 0))
for j in range(ny):
    for i in range(nx): a = j * (nx + 1) + i; fs.append((a, a + 1, a + nx + 2, a + nx + 1))
me = bpy.data.meshes.new('sol'); me.from_pydata(vs, [], fs); floor = bpy.data.objects.new('sol', me); sc.collection.objects.link(floor)
uv = me.uv_layers.new(name='UV')
for l in me.loops: p = me.vertices[l.vertex_index].co; uv.data[l.index].uv = (p.x / 2.4, p.y / 2.4)
ca = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER')
for p in me.polygons:
    c = p.center; i, j = math.floor((c.x + 100) / 8), math.floor((c.y + 100) / 8); f = .96 + .07 * ((i * 7 + j * 13) % 4) / 3
    lane = abs(c.x) < 6.2
    base = (.29, .305, .345) if not lane else (.34, .355, .39)
    for l in p.loop_indices: ca.data[l].color = tuple(v * f for v in base) + (1,)
me.materials.append(M['floor'])


def marks(k):
    Z = .02
    def quad(pts, m, z=Z): k.mesh([(x, y, z) for x, y in pts], [tuple(range(len(pts)))], g[m], 0, False)
    def strip(x0, y0, x1, y1, w, m, z=Z):
        d = V((x1 - x0, y1 - y0, 0)).normalized(); n = V((-d.y, d.x, 0)) * w / 2
        quad([(x0 + n.x, y0 + n.y), (x0 - n.x, y0 - n.y), (x1 - n.x, y1 - n.y), (x1 + n.x, y1 + n.y)], m, z)
    for y in (-21.5, -7.6):       # zebra bands across the lane
        for i in range(26):
            x = -WIDE + 1 + i * 1.82; quad([(x, y - .55), (x + .9, y - .55), (x + 1.5, y + .55), (x + .6, y + .55)], 'light')
        strip(-WIDE + 1, y - .75, WIDE - 1, y - .75, .1, 'light'); strip(-WIDE + 1, y + .75, WIDE - 1, y + .75, .1, 'light')
    for x in (-6.3, 6.3): strip(x, -L + 7, x, -5.5, .16, 'yellow')
    for x in (-WIDE + 1.3, WIDE - 1.3): strip(x, -L + 6, x, 0, .12, 'light')
    for x, y in ((-16, -36), (16, -36), (-16, -17), (20, -6), (5, -37), (-5, -37)):   # parking corners
        for a, b in ((-1, -1), (1, -1), (-1, 1), (1, 1)): strip(x + a * 2.2, y + b * 1.6, x + a * 1.2, y + b * 1.6, .13, 'light'); strip(x + a * 2.2, y + b * 1.6, x + a * 2.2, y + b * .8, .13, 'light')
    for x in (-5.3, 5.3):
        for y in range(-38, -6, 4): quad([(x - .09, y - .5), (x + .09, y - .5), (x + .09, y + .5), (x - .09, y + .5)], 'green', .03)
    for x in (-WIDE + 2.2, WIDE - 2.2):
        for y in range(-36, 0, 6): quad([(x - .12, y - .6), (x + .12, y - .6), (x + .12, y + .6), (x - .12, y + .6)], 'green', .03)
    def ring(c, r, w, m, n=48, z=Z):
        vs = []; fs = []
        for i in range(n):
            a = 2 * math.pi * i / n
            for q in (r - w / 2, r + w / 2): vs.append((c[0] + q * math.cos(a), c[1] + q * math.sin(a), z))
        for i in range(n): j = (i + 1) % n; fs.append((2 * i, 2 * i + 1, 2 * j + 1, 2 * j))
        k.mesh(vs, fs, g[m], 0, False)
    for c in ((0, -27), (0, 0)):   # where the zones will be
        ring(c, 2.5, 5.0, 'deep', z=.012); ring(c, 5.1, .22, 'light'); ring(c, 4.2, .12, 'yellow'); ring(c, 2.6, .5, 'red', z=.018); ring(c, 1.1, .1, 'yellow')
        for i in range(4): a = math.pi / 2 * i + math.pi / 4; strip(c[0] + 2.95 * math.cos(a), c[1] + 2.95 * math.sin(a), c[0] + 4.0 * math.cos(a), c[1] + 4.0 * math.sin(a), .5, 'light')


draw('marques', marks, 0); draw('marques', marks, 1)
lifted = {}
solid = [o for n, v in groups.items() for o in v if n != 'marques']
for name, obs in groups.items():
    for o in obs:
        me = o.data; old = me.materials[0].name
        for a in list(me.color_attributes): me.color_attributes.remove(a)
        ca = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER'); ca.data.foreach_set('color', list(C[old]) * len(me.loops))
        me.materials.clear(); me.materials.append(M['glow' if old[2:] in GLOW else 'paint'])
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs: o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]; bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active; o.name = o.data.name = name; lifted[name] = o
bpy.context.view_layer.update()
blocks = [o for n, o in lifted.items() if n != 'marques'] + [floor]
paint = {n: [c.color[:] for c in o.data.color_attributes['Col'].data] for n, o in lifted.items()}
ao([o for n, o in lifted.items() if n != 'marques'], 2.2, .75, 28, blocks)
ao([floor], 4.0, .9, 48, blocks)
for n, o in lifted.items():     # lights keep their colour
    for p in o.data.polygons:
        if o.data.materials[p.material_index].name.startswith('glow'):
            for l in p.loop_indices: o.data.color_attributes['Col'].data[l].color = paint[n][l]
for o in sc.collection.objects: o.select_set(True)
bpy.ops.export_scene.gltf(filepath=ROOT + '/models/arena.glb', export_format='GLB', export_yup=True, export_vertex_color='ACTIVE',
                          export_all_vertex_colors=False, export_animations=False, export_texcoords=True, export_materials='EXPORT')
t = 0
for o in sc.collection.objects:
    n = sum(len(p.vertices) - 2 for p in o.data.polygons); t += n; print(o.name, n, [m.name for m in o.data.materials])
print('total', t)
