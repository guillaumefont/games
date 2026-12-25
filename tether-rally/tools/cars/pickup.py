import sys; import os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
reset()
WX = (-40.0, 42.0); WR = 16.5; WY = 30.5; WW = 12.5
Y0, BELT, HOOD = 10.0, 38.0, 39.5
# ---- lower body: side x plan x front silhouettes
side = [(-71, Y0), (69, Y0), (73.5, 14), (74.5, 28), (73, 33.5), (66, 37.5), (26, HOOD), (-20, BELT + 0.5), (-71.5, BELT)]
plan = rrect(-72, 75, -35, 35, (11, 11, 4, 4), 6)
front = [(-34.5, Y0), (34.5, Y0), (35, 26), (33.5, HOOD + 2), (-33.5, HOOD + 2), (-35, 26)]
body = three_view("body", side, plan, front)
# boxy flares over each wheel, standing proud of the flank; the squared-off opening hugs the tyre
# and its sides run straight down to a square-cut end level with the sill
OPEN_W, OPEN_TOP, OPEN_R = WR + 1.2, 2 * WR + 1.2, 9.0
SHOULDER = [(33.0 + 4.5 * math.cos(math.radians(a)), 25.0 + (HOOD + 1 - 25.0) * math.sin(math.radians(a))) for a in range(0, 91, 10)]
for wx in WX:
    # the front flare runs on to the nose, so flare, corner and bonnet edge are one surface
    x1 = 80.0 if wx > 0 else wx + OPEN_W + 5.5
    fl = rrect(wx - OPEN_W - 5.5, x1, Y0, OPEN_TOP + 5.0, (0, 9 if wx < 0 else 0, 9, 0), 3)
    f = prism("flare", fl, "xz", -37.5, 37.5)
    # the flare's top is a convex shoulder (a quarter ellipse) rolling up into the flank, meeting it right under the bonnet's
    # edge, and it never rises above the body's own profile
    fc = three_view("fc", [(-71, 0), (69, 0)] + side[2:], rrect(-72, 75, -37.5, 37.5, (10, 10, 4, 4), 4),
                    [(-37.5, 0), (37.5, 0)] + SHOULDER + [(-y, z) for (y, z) in reversed(SHOULDER)])
    boolean(f, fc, "INTERSECT")
    union(body, f)
# the bed
boolean(body, box("bed", -66.5, -24, -30.5, 30.5, Y0 + 9, 60))
# a shallow recessed panel in the tailgate
boolean(body, three_view("tg", None, None, rrect(-25, 25, 17, 33, 2.5, 2)) if False else box("tg", -80, -71.0, -25, 25, 17.5, 33))
# arches
for wx in WX:
    for s in (1, -1):
        c = prism("arch", rrect(wx - OPEN_W, wx + OPEN_W, -5, OPEN_TOP, (0, OPEN_R, OPEN_R, 0), 4), "xz", 22 * s, 45 * s)
        boolean(body, c)
bevel(body, 1.4, 2, 30)
set_mat(body, "paint")
# rear wheel tubs inside the bed
tubs = []
for s_ in (1, -1):
    t = three_view("tub", [(-56, Y0 + 8), (-24, Y0 + 8), (-24, 31), (-29, 34.5), (-51, 34.5), (-56, 31)], None, None)
    boolean(t, box("tc", -80, 0, 21.5 * s_ if s_ > 0 else -31, 31 if s_ > 0 else -21.5, 0, 50), "INTERSECT")
    bevel(t, 1.0, 2, 30)
    tubs.append(set_mat(t, "paint"))
# trim caps along the bed rails and over the tailgate
caps = []
for s_ in (1, -1):
    c = box("cap", -71.5, -21, 30.2 * s_ if s_ > 0 else -35.2, 35.2 if s_ > 0 else -30.2, BELT - 0.2, BELT + 1.6)
    bevel(c, 0.6, 1, 30); caps.append(set_mat(c, "trim"))
# ---- cab: three views; flat panes inset into each face
cs = [(-25, BELT - 4), (30, BELT - 4), (29, BELT + 0.5), (10, 61), (-19, 61), (-24.5, BELT + 1)]
cp = rrect(-25, 31, -33, 33, (6, 6, 3, 3), 3)
cf = [(-33, BELT - 4), (33, BELT - 4), (33, BELT + 1), (28.5, 61), (-28.5, 61), (-33, BELT + 1)]
cab = three_view("cab", cs, cp, cf)
bevel(cab, 1.6, 2, 28)
set_mat(cab, "paint")
inset(cab, lambda n, c, a: a > 120 and c.z > BELT + 3 and n.z < 0.8, 3.0, 0.5, "glass")
# ---- trim: bumpers, grille, lamps, mirrors
fb = three_view("fbump", rrect(68, 78.5, -34, 34, (5, 5, 0, 0), 3), None, [(-34, Y0 - 0.5), (34, Y0 - 0.5), (34, 18), (-34, 18)])
bevel(fb, 1.2, 2, 30); set_mat(fb, "trim")
rb = three_view("rbump", rrect(-76, -69, -33.5, 33.5, (0, 0, 3, 3), 3), None, [(-33.5, Y0 - 0.5), (33.5, Y0 - 0.5), (33.5, 16), (-33.5, 16)])
bevel(rb, 1.0, 2, 30); set_mat(rb, "trim")
gr = three_view("grille", None, None, rrect(-31, 31, 18.5, 29.5, 2.0, 2)); boolean(gr, box("gc", 71.0, 73.6, -40, 40, 0, 40), "INTERSECT"); set_mat(gr, "trim")
boolean(body, box("gcut", 73.0, 80, -31, 31, 18.5, 29.5))
parts = [body, cab, fb, rb, gr] + tubs + caps
bar = box("gbar", 73.0, 74.6, -18.5, 18.5, 23.2, 24.8); bevel(bar, 0.5, 1, 30); parts.append(set_mat(bar, "paint"))
for s in (1, -1):
    l = three_view("lamp", None, None, rrect(20 * s if s > 0 else -29.5, 29.5 if s > 0 else -20, 19.8, 28.2, 1.8, 3))
    boolean(l, box("lc", 71.5, 74.8, -40, 40, 0, 40), "INTERSECT"); set_mat(l, "lamp"); parts.append(l)
    tl = box("tail", -72.4, -70.5, 27 * s if s > 0 else -33.2, 33.2 if s > 0 else -27, 26, 36); bevel(tl, 0.5, 1, 30); set_mat(tl, "tail"); parts.append(tl)
    m = three_view("mirror", [(18, 40.5), (25, 40.5), (24, 46), (19, 46)], None, None)
    boolean(m, box("mc", -100, 100, 33 * s if s > 0 else -40.5, 40.5 if s > 0 else -33, 0, 100), "INTERSECT")
    bevel(m, 0.8, 2, 30); set_mat(m, "trim"); parts.append(m)
hd = box("handle", -71.8, -70.2, -5, 5, 29.5, 31.5); parts.append(set_mat(hd, "trim"))
# logs in the bed
for ly, lz in ((-12.5, Y0 + 15.5), (0.0, Y0 + 15.5), (12.5, Y0 + 15.5), (-6.2, Y0 + 26.0), (6.2, Y0 + 26.0)):
    lg = cyl_x("log", ly, lz, 6.0, -63, -27, 10); set_mat(lg, "wood")
    for e in (-63, -27):
        cap = cyl_x("cap", ly, lz, 5.0, e - 0.4, e + 0.4, 10); set_mat(cap, "woodend"); parts.append(cap)
    parts.append(lg)
car = finish(join("body", parts))
wl = []
for wx in WX:
    for s in (1, -1):
        wl += wheel(wx, WR, WY * s, s, WR, WW, 28, WR * 0.6)
wheels = finish(join("wheels", wl), 40)
print("TRIS body", tris(car), "wheels", tris(wheels))
export(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/cars/pickup.glb"), [car, wheels])
