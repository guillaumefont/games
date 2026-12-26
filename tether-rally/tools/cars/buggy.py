# Buggy (Sand, default): see docs/car-briefs.md
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
from kit import _obj, _apply
reset()
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/cars/buggy.glb")
RX, RR, RY, RW = -38.0, 18.0, 33.0, 17.0    # rear wheels, a little bigger than the front
FX, FR, FY, FW = 42.0, 16.0, 32.0, 14.0     # front wheels

def sec(x, z0, z1, w, zs, wt, keel=0.75):
    return (x, [(0, z0), (w * keel, z0), (w, z0 + 2.5), (w, zs), (wt, z1 - 1.5), (wt * 0.55, z1), (0, z1)])

# ---- one flowing body: a short, snub, wide nose, a low open tub, a short rounded tail
tub = loft("tub", [
    sec(66, 15, 23, 15, 19.5, 12, 0.7),
    sec(62, 13, 26, 20, 21.0, 16),
    sec(52, 12, 28, 22.5, 23.0, 18.5),
    sec(30, 11.5, 29.5, 23.5, 24.0, 19.5),
    sec(0, 11.5, 29.0, 23.5, 24.0, 19.5),
    sec(-36, 12, 30.0, 23.5, 24.5, 19.5),
    sec(-56, 13, 30.0, 22.5, 24.5, 18.5),
    sec(-64, 15.5, 27.5, 19, 23.0, 15.5, 0.7),
], 2, lambda k: 0.5 if k == 3 else 0.0)

# ---- fenders swelling out of the body over every wheel, rounded, following the tyre
def fender(wx, r, wy, ww, lip=1.6, thick=2.4):
    # a slim band that hugs the tyre just outside the round opening
    R = r + 1.6 + 0.5
    reach = R + thick * 0.6
    secs = []
    for i in range(9):
        th = math.radians(-62 + 124 * i / 8)
        t = th / math.radians(62)
        x = wx + R * math.sin(th)
        bot = r + R * math.cos(th)
        top = bot + thick
        out = wy + ww / 2 - 5.5 - 1.5 * t * t
        inn = wy - ww / 2 - 0.5
        secs.append((x, [(inn, bot), (out - 2.0, bot), (out, bot + 0.8), (out, top - 0.8), (out - 2.0, top), (inn + 1.0, top), (inn, top - 0.8)]))
    # a closed lofted band from the body out over the wheel (y from 14 to the outer edge)
    bm = bmesh.new()
    rings = [[bm.verts.new(Vector((x, y, z))) for (y, z) in pts] for (x, pts) in secs]
    n = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for k in range(n):
            j = (k + 1) % n
            bm.faces.new([a[k], a[j], b[j], b[k]])
    bm.faces.new(list(reversed(rings[0]))); bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    f = _obj("fender", bm)
    md = f.modifiers.new("ss", "SUBSURF"); md.levels = 1; _apply(f)
    return f
fenders = []
for (wx, r, wy, ww) in ((RX, RR, RY, RW), (FX, FR, FY, FW)):
    for s_ in (1, -1):
        f = fender(wx, r, wy, ww)
        if s_ < 0:
            f2 = dup(f, flip_y=True); bpy.data.objects.remove(f); f = f2
        fenders.append(f)
# wheel openings, round, close round each tyre
for (wx, r, wy, ww) in ((RX, RR, RY, RW), (FX, FR, FY, FW)):
    for s_ in (1, -1):
        boolean(tub, cyl("arch", wx, r, r + 1.6, (wy - ww / 2 - 1.5) * s_, 60 * s_, 40))
# the open cockpit
boolean(tub, three_view("cockpit", None, rrect(-24, 16, -16.5, 16.5, (8, 8, 6, 6), 4), [(-16.5, 18.5), (16.5, 18.5), (16.5, 60), (-16.5, 60)]))
set_mat(tub, "paint")
parts = [tub]
# fenders are separate pieces, clear of the body, each held by two slim dark stays
def stay(p0, p1, w=0.9):
    bm = bmesh.new()
    d = (Vector(p1) - Vector(p0)).normalized()
    u = d.cross(Vector((1, 0, 0))).normalized() * w; v = d.cross(u).normalized() * w
    vs = [bm.verts.new(Vector(p) + a * u + b * v) for p in (p0, p1) for (a, b) in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
    bmesh.ops.convex_hull(bm, input=vs)
    return _obj("stay", bm)
for f in fenders:
    parts.append(set_mat(f, "paint"))
for (wx, r, wy, ww) in ((RX, RR, RY, RW), (FX, FR, FY, FW)):
    R = r + 2.1
    for s_ in (1, -1):
        for th in (-35, 35):
            a = math.radians(th)
            x = wx + R * math.sin(a); z = r + R * math.cos(a)
            st = stay((x, 17.0 * s_, 27.0), (x, (wy - ww / 2 + 1.0) * s_, z + 0.6))
            parts.append(set_mat(st, "trim"))
fl = box("floor", -24, 16, -16.5, 16.5, 17.5, 18.7); parts.append(set_mat(fl, "trim"))
# a small rear deck grille over the engine, and one round air filter peeking up
gr = three_view("deck", None, rrect(-58, -34, -12, 12, 3, 2), None)
boolean(gr, box("dc", -100, 100, -40, 40, 29.0, 30.6), "INTERSECT"); parts.append(set_mat(gr, "trim"))
fil = prism("filter", [(-46 + 5.5 * math.cos(2 * math.pi * k / 16), 5.5 * math.sin(2 * math.pi * k / 16)) for k in range(16)], "xy", 29.5, 34)
bevel(fil, 0.9, 2, 30); parts.append(set_mat(fil, "metal"))
for s_ in (1, -1):   # twin exhaust stubs under the tail
    ex = cyl_x("exhaust", 7 * s_, 17, 1.7, -68, -60, 10); parts.append(set_mat(ex, "metal"))

# ---- two bucket seats and a steering wheel
for s_ in (1, -1):
    y = 8.5 * s_
    st = three_view("seat", [(-22, 18.5), (-4, 18.5), (-4, 23.5), (-16, 23.5), (-19, 37), (-24, 37)], None, None)
    boolean(st, box("sc", -50, 50, y - 6.5, y + 6.5, 0, 100), "INTERSECT")
    bevel(st, 1.6, 2, 30); parts.append(set_mat(st, "seat"))
sw = three_view("wheelrim", [(10, 26), (13, 26), (17, 34), (14, 34)], None, None)
boolean(sw, box("swc", -50, 50, 4.5, 13.5, 0, 100), "INTERSECT")
bevel(sw, 0.6, 1, 30); parts.append(set_mat(sw, "trim"))

# ---- one roll hoop behind the seats (no cage)
HX = -27.0
for s_ in (1, -1):
    leg = box("leg", HX - 1.6, HX + 1.6, 15.5 * s_ - 1.6, 15.5 * s_ + 1.6, 27, 46); parts.append(set_mat(leg, "trim"))
top = box("hooptop", HX - 1.6, HX + 1.6, -17.1, 17.1, 44.5, 47.6); parts.append(set_mat(top, "trim"))
for p in parts[-3:]:
    bevel(p, 0.8, 2, 30)

# ---- lamps on the nose, tail lamps on the back panel
for s_ in (1, -1):
    lp = three_view("lamp", None, None, [(9 * s_ + 2.6 * math.cos(2 * math.pi * k / 12), 19.0 + 2.6 * math.sin(2 * math.pi * k / 12)) for k in range(12)])
    boolean(lp, box("lc", 58, 66.6, -40, 40, 0, 100), "INTERSECT")
    bevel(lp, 0.6, 1, 30); parts.append(set_mat(lp, "lamp"))
    tl = box("tail", -65.2, -63.0, 11 * s_ - 3, 11 * s_ + 3, 21, 25); bevel(tl, 0.4, 1, 30); parts.append(set_mat(tl, "tail"))
car = finish(join("body", parts), 30)

# ---- chassis: wheels and the front arms
run = []
for s_ in (1, -1):
    run += wheel(RX, RR, RY * s_, s_, RR, RW, 26, RR * 0.58)
    run += wheel(FX, FR, FY * s_, s_, FR, FW, 22, FR * 0.6)
runner = finish(join("wheels", run), 40)
print("TRIS body", tris(car), "wheels", tris(runner))
export(OUT, [car, runner])
