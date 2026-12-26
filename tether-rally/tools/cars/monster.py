# Monster truck (Rock, default): see docs/car-briefs.md
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
from kit import _obj, _apply
reset()
OUT = os.environ.get("MONSTER_OUT", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/cars/monster.glb"))
WX = (-42.0, 46.0); WR = 26.0; WY = 40.0; WW = 22.0   # the game's wheel layout for the monster
Y0, BELT, HOOD, ROOF = 40.0, 61.0, 62.5, 82.0

# ---- a short, chunky pickup body perched high above the tyres
side = [(-62, Y0), (66, Y0), (70, 44), (71, 54), (69.5, 59), (64, HOOD), (24, HOOD + 1), (-16, BELT + 0.5), (-62.5, BELT)]
plan = rrect(-63, 72, -31, 31, (10, 10, 4, 4), 6)
front = [(-30.5, Y0), (30.5, Y0), (31, 52), (29.5, HOOD + 2), (-29.5, HOOD + 2), (-31, 52)]
body = three_view("body", side, plan, front)
# squared flares over each wheel, the opening hugging the top of the giant tyre; straight sides, square ends at the
# sill, a convex shoulder rolling into the flank under the bonnet edge (the pickup's arch rules)
OPEN_W, OPEN_TOP, OPEN_R = WR + 1.5, 2 * WR + 1.5, 10.0
SHOULDER = [(29.0 + 4.0 * math.cos(math.radians(a)), 50.0 + (HOOD + 1 - 50.0) * math.sin(math.radians(a))) for a in range(0, 91, 10)]
for wx in WX:
    fl = rrect(wx - OPEN_W - 5.0, wx + OPEN_W + 5.0, Y0, OPEN_TOP + 4.5, (0, 9, 9, 0), 3)
    f = prism("flare", fl, "xz", -33.0, 33.0)
    fc = three_view("fc", [(-63, 0), (66, 0)] + side[2:], rrect(-63, 72, -33, 33, (10, 10, 4, 4), 4),
                    [(-33, 0), (33, 0)] + SHOULDER + [(-y, z) for (y, z) in reversed(SHOULDER)])
    boolean(f, fc, "INTERSECT")
    union(body, f)
# a short open bed
boolean(body, box("bed", -58, -20, -26.5, 26.5, Y0 + 7, 90))
for wx in WX:
    for s in (1, -1):
        boolean(body, prism("arch", rrect(wx - OPEN_W, wx + OPEN_W, -5, OPEN_TOP, (0, OPEN_R, OPEN_R, 0), 4), "xz", 18 * s, 45 * s))
bevel(body, 1.4, 2, 30)
set_mat(body, "paint")
parts = [body]
# ---- cab, flat panes inset
cs = [(-21, BELT - 4), (30, BELT - 4), (29, BELT + 0.5), (12, ROOF), (-15, ROOF), (-20.5, BELT + 1)]
cp = rrect(-21, 31, -29, 29, (6, 6, 3, 3), 3)
cf = [(-29, BELT - 4), (29, BELT - 4), (29, BELT + 1), (25, ROOF), (-25, ROOF), (-29, BELT + 1)]
cab = three_view("cab", cs, cp, cf)
bevel(cab, 1.6, 2, 28); set_mat(cab, "paint")
inset(cab, lambda n, c, a: a > 120 and c.z > BELT + 3 and n.z < 0.8, 3.0, 0.5, "glass")
parts.append(cab)
# roll bar in the bed with two square lamp pods on top
HX = -27.0
for s in (1, -1):
    leg = box("leg", HX - 1.8, HX + 1.8, 22 * s - 1.8, 22 * s + 1.8, BELT - 2, ROOF + 1.0); bevel(leg, 0.8, 2, 30); parts.append(set_mat(leg, "trim"))
    pod = box("pod", HX - 1.0, HX + 4.5, 12 * s - 4, 12 * s + 4, ROOF + 4.0, ROOF + 9.5); bevel(pod, 1.0, 2, 30); parts.append(set_mat(pod, "trim"))
    ln = box("podlens", HX + 4.3, HX + 5.0, 12 * s - 3, 12 * s + 3, ROOF + 5.0, ROOF + 8.5); parts.append(set_mat(ln, "lamp"))
top = box("bartop", HX - 1.8, HX + 1.8, -23.8, 23.8, ROOF + 1.0, ROOF + 4.6); bevel(top, 0.8, 2, 30); parts.append(set_mat(top, "trim"))
bf = box("bedfloor", -58, -20, -26.5, 26.5, Y0 + 7, Y0 + 8.2); parts.append(set_mat(bf, "trim"))
# ---- chunky bumpers, grille, lamps
fb = three_view("fbump", rrect(66, 77, -30, 30, (4, 4, 0, 0), 3), None, [(-30, Y0 - 2), (30, Y0 - 2), (30, 47), (-30, 47)])
bevel(fb, 1.2, 2, 30); parts.append(set_mat(fb, "trim"))
rb = three_view("rbump", rrect(-68, -61, -29.5, 29.5, (0, 0, 3, 3), 3), None, [(-29.5, Y0 - 2), (29.5, Y0 - 2), (29.5, 45), (-29.5, 45)])
bevel(rb, 1.0, 2, 30); parts.append(set_mat(rb, "trim"))
gr = three_view("grille", None, None, rrect(-26, 26, 47.5, 57.5, 2.0, 2)); boolean(gr, box("gc", 67.5, 70.2, -40, 40, 0, 80), "INTERSECT"); parts.append(set_mat(gr, "trim"))
boolean(body, box("gcut", 69.5, 80, -26, 26, 47.5, 57.5))
for s in (1, -1):
    l = three_view("lamp", None, None, rrect(17 * s if s > 0 else -25, 25 if s > 0 else -17, 49, 56, 1.8, 3))
    boolean(l, box("lc", 68.0, 71.3, -40, 40, 0, 80), "INTERSECT"); parts.append(set_mat(l, "lamp"))
    tl = box("tail", -63.4, -61.5, 23 * s if s > 0 else -29.2, 29.2 if s > 0 else -23, 50, 59); bevel(tl, 0.5, 1, 30); parts.append(set_mat(tl, "tail"))
    m = three_view("mirror", [(18, 63), (25, 63), (24, 68.5), (19, 68.5)], None, None)
    boolean(m, box("mc", -100, 100, 29 * s if s > 0 else -36.5, 36.5 if s > 0 else -29, 0, 100), "INTERSECT")
    bevel(m, 0.8, 2, 30); parts.append(set_mat(m, "trim"))
# ---- what lifts it: a dark ladder frame under the body and two long shocks per wheel
for s in (1, -1):
    r_ = box("rail", -60, 64, 13 * s - 2.5, 13 * s + 2.5, 32, 40); bevel(r_, 0.8, 1, 30); parts.append(set_mat(r_, "trim"))
for x in (-50, -5, 30, 60):
    c = box("xm", x - 2, x + 2, -13, 13, 33, 38); parts.append(set_mat(c, "trim"))

def strut(p0, p1, w, name="strut"):
    bm = bmesh.new()
    d = (Vector(p1) - Vector(p0)).normalized()
    u = d.cross(Vector((1, 0, 0)))
    if u.length < 1e-3: u = d.cross(Vector((0, 1, 0)))
    u = u.normalized(); v = d.cross(u).normalized()
    vs = []
    for p in (p0, p1):
        for k in range(8):
            a = 2 * math.pi * k / 8
            vs.append(bm.verts.new(Vector(p) + w * (math.cos(a) * u + math.sin(a) * v)))
    bmesh.ops.convex_hull(bm, input=vs)
    return _obj(name, bm)
for wx in WX:
    for s in (1, -1):
        for dx in (-7.0, 7.0):
            lo = Vector((wx + dx, 22.0 * s, WR + 1.0)); hi = Vector((wx + dx * 1.6, 17.0 * s, 39.0))
            mid = lo.lerp(hi, 0.5)
            parts.append(set_mat(strut(tuple(lo), tuple(mid), 2.2, "shockbody"), "trim"))
            parts.append(set_mat(strut(tuple(mid), tuple(hi), 1.3, "shockrod"), "metal"))
car = finish(join("body", parts), 30)

# ---- wheels: giant tyres with blocky tread, deep steel rims, axle tubes and diffs
wl = []
SEG = 24
for wx in WX:
    for s in (1, -1):
        wl += wheel(wx, WR, WY * s, s, WR - 1.6, WW, SEG, WR * 0.5, "steel")
        # tread lugs: two staggered rows of blocks around the tyre
        for k in range(18):
            for row in (0, 1):
                a = 2 * math.pi * (k + 0.5 * row) / 18
                yc = WY * s + (-5.0 if row == 0 else 5.0)
                lug = box("lug", -3.4, 3.4, yc - 4.6, yc + 4.6, WR - 2.6, WR + 0.2)
                lug.data.transform(Matrix.Translation((wx, 0, WR)) @ Matrix.Rotation(-a, 4, "Y"))
                wl.append(set_mat(lug, "tyre"))
    ax = cyl("axle", wx, WR, 2.6, -30, 30, 12); wl.append(set_mat(ax, "trim"))
    df = cyl("diff", wx, WR, 7.5, -5, 5, 16); wl.append(set_mat(df, "trim"))
wheels = finish(join("wheels", wl), 40)
print("TRIS body", tris(car), "wheels", tris(wheels))
export(OUT, [car, wheels])
