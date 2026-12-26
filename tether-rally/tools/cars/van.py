# Arctic van (Snow): see docs/car-briefs.md
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
from pods import pods
from mathutils import Matrix
reset()
OUT = os.environ.get("VAN_OUT", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/cars/van.glb"))
PX = (-40.0, 42.0); PY = 36.0; PW = 15.0
Y0, BELT, ROOF = 27.0, 45.0, 66.0

# ---- one tall box: a short blunt nose, a steep raked screen, flat sides, a flat roof, a square tail
side = [(-66, Y0), (66, Y0), (70.5, 31), (71, 41), (67.5, BELT + 0.5), (50, BELT + 2.5), (36, ROOF), (-64, ROOF), (-66.5, ROOF - 3)]
plan = rrect(-67, 71.5, -27.5, 27.5, (9, 9, 5, 5), 5)
front = [(-27.5, Y0), (27.5, Y0), (28, BELT), (26.5, ROOF), (-26.5, ROOF), (-28, BELT)]
body = three_view("body", side, plan, front)
bevel(body, 1.8, 2, 28); set_mat(body, "paint")
# glass all round: a long band of flat panes, the pillars left in body colour
def pane_cut(x0, x1, z0, z1):
    return box("pc", x0, x1, -40, 40, z0, z1)
glass_cuts = [(-58, -32), (-28, -2), (2, 30)]
for (x0, x1) in glass_cuts:
    for s in (1, -1):
        g = box("sidepane", x0, x1, 26.5 * s if s > 0 else -27.0, 27.0 if s > 0 else -26.5, BELT + 3, ROOF - 4)
        boolean(body, box("sc", x0, x1, 26.0 * s if s > 0 else -30, 30 if s > 0 else -26.0, BELT + 3, ROOF - 4))
        set_mat(g, "glass"); g["keep"] = 1
parts = [body] + [o for o in bpy.context.scene.objects if o.get("keep")]
# the windscreen and rear screen as flat insets
inset(body, lambda n, c, a: a > 100 and c.x > 38 and c.z > BELT + 3 and n.x > 0.4, 3.5, 0.6, "glass")
boolean(body, box("rc", -70, -66.0, -22, 4, BELT + 3, ROOF - 5))
rp = box("rearpane", -66.6, -65.6, -22, 4, BELT + 3, ROOF - 5); parts.append(set_mat(rp, "glass"))
# ---- roof rack with two pairs of skis
for s in (1, -1):
    r_ = box("rail", -58, 28, 21 * s - 1.4, 21 * s + 1.4, ROOF, ROOF + 2.6); bevel(r_, 0.6, 1, 30); parts.append(set_mat(r_, "trim"))
for x in (-50, -12, 22):
    parts.append(set_mat(box("bar", x - 1.4, x + 1.4, -22, 22, ROOF + 2.6, ROOF + 4.0), "trim"))
for y in (-13, -7.5, 7.5, 13):
    sk = three_view("ski", [(-60, ROOF + 4.0), (24, ROOF + 4.0), (29, ROOF + 6.5), (27, ROOF + 7.4), (22, ROOF + 5.3), (-60, ROOF + 5.3)], None, None)
    boolean(sk, box("skc", -100, 100, y - 2.0, y + 2.0, 0, 100), "INTERSECT"); bevel(sk, 0.4, 1, 30)
    parts.append(set_mat(sk, "ski"))
# ---- dark bumpers, square lamps, a ladder up the tail
fb = three_view("fbump", rrect(66, 75, -27, 27, (4, 4, 0, 0), 3), None, [(-27, Y0 - 1), (27, Y0 - 1), (27, 33), (-27, 33)])
bevel(fb, 1.0, 2, 30); parts.append(set_mat(fb, "trim"))
rb = three_view("rbump", rrect(-70, -64, -27, 27, (0, 0, 3, 3), 3), None, [(-27, Y0 - 1), (27, Y0 - 1), (27, 32), (-27, 32)])
bevel(rb, 1.0, 2, 30); parts.append(set_mat(rb, "trim"))
gr = three_view("grille", None, None, rrect(-12, 12, 34, 40.5, 1.5, 2)); boolean(gr, box("gc", 68.5, 71.6, -40, 40, 0, 80), "INTERSECT"); parts.append(set_mat(gr, "trim"))
boolean(body, box("gcut", 70.9, 80, -12, 12, 34, 40.5))
for s in (1, -1):
    l = three_view("lamp", None, None, rrect(15 * s if s > 0 else -24, 24 if s > 0 else -15, 34, 40.5, 1.5, 3))
    boolean(l, box("lc", 68.5, 71.8, -40, 40, 0, 80), "INTERSECT"); parts.append(set_mat(l, "lamp"))
    tl = box("tail", -67.6, -66, 20 * s if s > 0 else -26, 26 if s > 0 else -20, 34, 44); bevel(tl, 0.5, 1, 30); parts.append(set_mat(tl, "tail"))
    m = three_view("mirror", [(46, 49), (51, 49), (50.5, 55), (46.5, 55)], None, None)
    boolean(m, box("mc", -100, 100, 27 * s if s > 0 else -33, 33 if s > 0 else -27, 0, 100), "INTERSECT")
    bevel(m, 0.6, 2, 30); parts.append(set_mat(m, "trim"))
    ld = box("ladder", -68.4, -66.8, 15 + 6 * s - 1, 15 + 6 * s + 1, 34, ROOF + 2); parts.append(set_mat(ld, "trim"))
for z in range(38, int(ROOF), 6):
    parts.append(set_mat(box("rung", -68.6, -67.0, 9, 21, z, z + 1.2), "trim"))
# ---- arms down to each pod
for px in PX:
    for s in (1, -1):
        a = box("arm", px - 3, px + 3, 20 * s if s > 0 else -PY + PW / 2, PY - PW / 2 if s > 0 else -20, 19, 25)
        bevel(a, 0.8, 1, 30); parts.append(set_mat(a, "trim"))
car = finish(join("body", parts), 30)
wheels = finish(join("wheels", pods(PX, PY, PW)), 40)
print("TRIS body", tris(car), "wheels", tris(wheels))
export(OUT, [car, wheels])
