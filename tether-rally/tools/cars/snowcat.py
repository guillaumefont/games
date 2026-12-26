# Snowcat (Snow): see docs/car-briefs.md
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
from kit import _obj, _apply
reset()
OUT = os.environ.get("SNOWCAT_OUT", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/cars/snowcat.glb"))
PX = (-40.0, 42.0); PY = 36.0; PW = 15.0          # the game's track pod layout
Y0, BELT, ROOF = 27.0, 44.0, 70.0

# ---- a squared work body: low sloping bonnet, a tall glass cab, a short load box behind
side = [(-64, Y0), (66, Y0), (71, 31), (71.5, 38), (68, 41.5), (34, 44.5), (-64.5, BELT)]
plan = rrect(-65, 72, -27, 27, (7, 7, 4, 4), 5)
front = [(-27, Y0), (27, Y0), (27.5, 40), (26, 45.5), (-26, 45.5), (-27.5, 40)]
body = three_view("body", side, plan, front)
boolean(body, box("box", -61, -34, -23.5, 23.5, Y0 + 6, 80))
bevel(body, 1.4, 2, 30); set_mat(body, "paint")
parts = [body]
# a dark load-box floor and a tool chest across it
parts.append(set_mat(box("floor", -61, -34, -23.5, 23.5, Y0 + 6, Y0 + 7.2), "trim"))
tc = box("chest", -60, -50, -20, 20, Y0 + 7, Y0 + 16); bevel(tc, 1.0, 2, 30); parts.append(set_mat(tc, "paint_dark"))
# ---- tall cab, upright, big flat panes on every side
cs = [(-33, BELT - 3), (32, BELT - 3), (31, BELT + 1), (25, ROOF), (-30, ROOF), (-33, BELT + 1)]
cp = rrect(-33, 33, -26, 26, (5, 5, 4, 4), 3)
cf = [(-26, BELT - 3), (26, BELT - 3), (26, BELT + 1), (24, ROOF), (-24, ROOF), (-26, BELT + 1)]
cab = three_view("cab", cs, cp, cf)
bevel(cab, 1.6, 2, 28); set_mat(cab, "paint")
inset(cab, lambda n, c, a: a > 100 and c.z > BELT + 3 and n.z < 0.8, 3.0, 0.5, "glass")
parts.append(cab)
# a roof rack, a light bar and an amber beacon
for s in (1, -1):
    r_ = box("rail", -26, 20, 20 * s - 1.4, 20 * s + 1.4, ROOF, ROOF + 2.8); bevel(r_, 0.6, 1, 30); parts.append(set_mat(r_, "trim"))
for x in (-22, -2, 16):
    parts.append(set_mat(box("slat", x - 1.2, x + 1.2, -20, 20, ROOF + 2.8, ROOF + 4.0), "trim"))
lb = box("lightbar", 19, 23, -14, 14, ROOF + 1, ROOF + 5.5); bevel(lb, 0.8, 2, 30); parts.append(set_mat(lb, "trim"))
for y in (-8.5, 0, 8.5):
    parts.append(set_mat(box("lens", 22.8, 23.5, y - 3.5, y + 3.5, ROOF + 2, ROOF + 4.6), "lamp"))
bc = cyl("beacon", -12, ROOF + 6.5, 3.4, -0, 0, 12)
bpy.data.objects.remove(bc)
bcn = three_view("beacon", None, [(-12 + 3.4 * math.cos(2 * math.pi * k / 12), 3.4 * math.sin(2 * math.pi * k / 12)) for k in range(12)], None)
boolean(bcn, box("bcc", -40, 40, -40, 40, ROOF + 4.0, ROOF + 9.0), "INTERSECT"); bevel(bcn, 0.8, 2, 30); parts.append(set_mat(bcn, "beacon"))
# ---- front: a dark push bar, square lamps, a grille; tail lamps
fb = three_view("fbar", rrect(68, 76, -26, 26, (3, 3, 0, 0), 2), None, [(-26, Y0 - 1), (26, Y0 - 1), (26, 33), (-26, 33)])
bevel(fb, 1.0, 2, 30); parts.append(set_mat(fb, "trim"))
gr = three_view("grille", None, None, rrect(-11, 11, 33.5, 40, 1.5, 2)); boolean(gr, box("gc", 69, 71.8, -40, 40, 0, 80), "INTERSECT"); parts.append(set_mat(gr, "trim"))
boolean(body, box("gcut", 71.2, 80, -11, 11, 33.5, 40))
for s in (1, -1):
    l = three_view("lamp", None, None, rrect(14 * s if s > 0 else -23, 23 if s > 0 else -14, 33.5, 40, 1.5, 3))
    boolean(l, box("lc", 69, 72.3, -40, 40, 0, 80), "INTERSECT"); parts.append(set_mat(l, "lamp"))
    tl = box("tail", -65.6, -64, 18 * s if s > 0 else -25, 25 if s > 0 else -18, 34, 41); bevel(tl, 0.5, 1, 30); parts.append(set_mat(tl, "tail"))
    m = three_view("mirror", [(26, 52), (31, 52), (30.5, 58), (26.5, 58)], None, None)
    boolean(m, box("mc", -100, 100, 26 * s if s > 0 else -32, 32 if s > 0 else -26, 0, 100), "INTERSECT")
    bevel(m, 0.6, 2, 30); parts.append(set_mat(m, "trim"))
# ---- dark arms from the body down to each pod's hub
for px in PX:
    for s in (1, -1):
        a = box("arm", px - 3, px + 3, 20 * s if s > 0 else -PY + PW / 2, PY - PW / 2 if s > 0 else -20, 19, 25)
        bevel(a, 0.8, 1, 30); parts.append(set_mat(a, "trim"))
car = finish(join("body", parts), 30)

from pods import pods
wl = pods(PX, PY, PW)
wheels = finish(join("wheels", wl), 40)
print("TRIS body", tris(car), "wheels", tris(wheels))
export(OUT, [car, wheels])
