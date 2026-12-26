# Rock crawler (Rock): see docs/car-briefs.md
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
from kit import _obj
reset()
OUT = os.environ.get("CRAWLER_OUT", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/cars/crawler.glb"))
WX = (-44.0, 46.0); WR = 24.0; WY = 38.0; WW = 20.0    # the game's wheel layout for the crawler
ZB, ZT = 24.0, 44.0   # belly and top of the body pod

def tube(p0, p1, w=1.5, n=6):
    bm = bmesh.new()
    d = (Vector(p1) - Vector(p0)).normalized()
    u = d.cross(Vector((0, 0, 1)))
    if u.length < 1e-3: u = d.cross(Vector((0, 1, 0)))
    u = u.normalized(); v = d.cross(u).normalized()
    vs = [bm.verts.new(Vector(p) + w * (math.cos(2 * math.pi * k / n) * u + math.sin(2 * math.pi * k / n) * v)) for p in (p0, p1) for k in range(n)]
    bmesh.ops.convex_hull(bm, input=vs)
    return _obj("tube", bm)

# ---- a narrow body pod slung between giant wheels: steep cut-off nose and tail, high belly
side = [(-50, ZB + 8), (-40, ZB), (38, ZB), (54, ZB + 9), (52, ZT - 3), (20, ZT), (-44, ZT), (-50, ZT - 4)]
body = three_view("pod", side, rrect(-51, 55, -21, 21, (6, 6, 5, 5), 4), [(-21, ZB), (21, ZB), (21, ZT - 2), (19, ZT), (-19, ZT), (-21, ZT - 2)])
boolean(body, three_view("cockpit", None, rrect(-30, 18, -17.5, 17.5, 4, 3), [(-17.5, ZB + 6), (17.5, ZB + 6), (17.5, 90), (-17.5, 90)]))
bevel(body, 1.6, 5, 30); set_mat(body, "paint")
parts = []
# a slatted engine cover behind the seats
for k in range(4):
    x = -46 + k * 3.6
    parts.append(set_mat(box("slat", x, x + 2.0, -13, 13, ZT, ZT + 1.2), "trim"))
parts.append(set_mat(box("floor", -30, 18, -17.5, 17.5, ZB + 6, ZB + 7.2), "trim"))
for y in (-9, 9):
    sb = box("seat", -16, -4, y - 6.5, y + 6.5, ZB + 7, ZB + 13); bevel(sb, 1.2, 2, 30); parts.append(set_mat(sb, "seat"))
    bk = box("back", -20, -15.5, y - 6.5, y + 6.5, ZB + 11, ZT + 9); bevel(bk, 1.2, 2, 30); parts.append(set_mat(bk, "seat"))
sw = cyl_x("wheel", 9, ZT + 3, 4.5, 8, 9.5, 14); parts.append(set_mat(sw, "trim"))
# ---- the exo cage: one tube frame over and round the pod
TOP = ZT + 24
cage = []
for s in (1, -1):
    y = 19 * s
    cage += [((-26, y, ZT - 2), (-26, y, TOP)),             # main hoop legs
             ((-26, y, TOP), (12, y, TOP)),                  # roof rail
             ((12, y, TOP), (36, y * 0.95, ZT - 1)),         # A pillar down to the nose
             ((-26, y, TOP - 2), (-50, y * 0.9, ZT - 4)),     # rear stay
             ((36, y * 0.95, ZT - 1), (56, y * 0.8, ZB + 9)), # nose bar down to the bumper
             ((-26, y, ZT + 4), (36, y * 0.95, ZT + 1))]      # door bar
cage += [((-26, -19, TOP), (-26, 19, TOP)), ((12, -19, TOP), (12, 19, TOP)), ((-7, -19, TOP), (-7, 19, TOP)),
         ((-26, -19, ZT - 2), (-26, 19, ZT - 2))]
for a, b in cage:
    parts.append(set_mat(tube(a, b), "trim"))
# two round lamps on the cage's front bar
for y in (-9, 9):
    lp = cyl_x("lamp", y, TOP + 3.0, 2.8, 11, 15.5, 12); parts.append(set_mat(lp, "lamp"))
    lb = cyl_x("lampback", y, TOP + 3.0, 3.4, 9.5, 12, 12); parts.append(set_mat(lb, "trim"))
# ---- a dark bumper with a winch, a rear bumper, tail lamps
fb = box("fbump", 54, 60, -22, 22, ZB + 4, ZB + 10); bevel(fb, 1.0, 2, 30); parts.append(set_mat(fb, "trim"))
wd = cyl("winch", 57, ZB + 14, 3.4, -10, 10, 14); parts.append(set_mat(wd, "metal"))
for y in (-11.5, 11.5):
    parts.append(set_mat(box("winchend", 54.5, 60, y - 1.5, y + 1.5, ZB + 9, ZB + 18.5), "trim"))
rb = box("rbump", -56, -49, -22, 22, ZB + 6, ZB + 12); bevel(rb, 1.0, 2, 30); parts.append(set_mat(rb, "trim"))
for s in (1, -1):
    tl = box("tail", -50.8, -49.4, 15 * s - 3, 15 * s + 3, ZT - 10, ZT - 6); parts.append(set_mat(tl, "tail"))
    hl = box("headlamp", 52.6, 54.2, 14 * s - 3.5, 14 * s + 3.5, ZB + 12, ZB + 16); parts.append(set_mat(hl, "lamp"))
# ---- what carries it: long links to the axles, a shock at each corner
for wx in WX:
    for s in (1, -1):
        parts.append(set_mat(tube((wx * 0.35, 16 * s, ZB + 2), (wx, 24 * s, WR - 2), 1.3), "trim"))
        lo = (wx + (6 if wx > 0 else -6), 26 * s, WR + 2); hi = (wx * 0.62, 19 * s, ZT - 4)
        parts.append(set_mat(tube(lo, hi, 2.0, 8), "trim"))
        parts.append(set_mat(tube(hi, ((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2), 1.1, 6), "metal"))
parts.append(body)   # the pod last
car = finish(join("body", parts), 30)

wl = []
for wx in WX:
    for s in (1, -1):
        wl += wheel(wx, WR, WY * s, s, WR, WW, 22, WR * 0.52, "steel")
    ax = cyl("axle", wx, WR, 3.0, -30, 30, 10); wl.append(set_mat(ax, "trim"))
    df = cyl("diff", wx, WR, 7.0, -6, 6, 14); wl.append(set_mat(df, "trim"))
wheels = finish(join("wheels", wl), 40)
print("TRIS body", tris(car), "wheels", tris(wheels))
export(OUT, [car, wheels])
