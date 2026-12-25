# Buggy (Sand, default): see docs/car-briefs.md
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
from kit import _obj, _apply
reset()
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/cars/buggy.glb")
RX, RR, RY, RW = -40.0, 20.0, 35.0, 22.0    # rear wheels: big, wide
FX, FR, FY, FW = 48.0, 15.0, 33.0, 13.0     # front wheels: small, narrow

def sec(x, z0, z1, w, zs, wt, keel=0.7):
    return (x, [(0, z0), (w * keel, z0), (w, z0 + 2.5), (w, zs), (wt, z1 - 1.2), (wt * 0.5, z1), (0, z1)])

# ---- the tub: a slim tapered nose widening to the cockpit and the engine bay, with a crisp chine
tub = loft("tub", [
    sec(72, 15.5, 19.5, 5, 17.5, 4, 0.6),
    sec(66, 13.5, 22, 9.5, 18.5, 7.5),
    sec(52, 12, 25.5, 14, 21, 11),
    sec(34, 11, 28, 18, 23.5, 14.5),
    sec(18, 10.5, 30, 21, 25, 17),
    sec(-10, 10.5, 29, 22.5, 25.5, 19),
    sec(-40, 11, 30, 23, 26, 20),
    sec(-58, 12.5, 30, 21.5, 26, 18.5),
    sec(-66, 15, 28.5, 18, 25, 15),
], 2, lambda k: 0.85 if k == 3 else (0.5 if k == 4 else 0.0))
# the open cockpit
boolean(tub, three_view("cockpit", None, rrect(-30, 13, -17.5, 17.5, (8, 8, 5, 5), 4), [(-17.5, 19), (17.5, 19), (17.5, 60), (-17.5, 60)]))
set_mat(tub, "paint")
parts = [tub]
# floor of the cockpit, dark
fl = box("floor", -30, 13, -17.5, 17.5, 18.0, 19.2); parts.append(set_mat(fl, "trim"))

# ---- rear mudguards: squared, hugging the big tyres, standing out from the flanks
OPEN_W, OPEN_TOP, OPEN_R = RR + 1.2, 2 * RR + 1.2, 9.0
for s_ in (1, -1):
    g = prism("guard", rrect(RX - OPEN_W - 3.0, RX + OPEN_W + 3.0, RR - 2, OPEN_TOP + 2.6, (0, 9, 9, 0), 4), "xz",
              20.0 * s_ if s_ > 0 else -RY - RW / 2 - 1.0, RY + RW / 2 + 1.0 if s_ > 0 else -20.0)
    boolean(g, prism("open", rrect(RX - OPEN_W, RX + OPEN_W, -5, OPEN_TOP, (0, OPEN_R, OPEN_R, 0), 4), "xz", -60, 60))
    bevel(g, 1.8, 3, 30)
    parts.append(set_mat(g, "paint"))

# ---- engine at the back: a dark block with a round air filter on top
eng = box("engine", -60, -38, -12, 12, 26, 37); bevel(eng, 1.5, 2, 30); parts.append(set_mat(eng, "trim"))
af = cyl("filter", 0, 0, 1, 0, 1)  # placeholder replaced below
bpy.data.objects.remove(af)
fil = prism("filter", [(7.5 * math.cos(2 * math.pi * k / 16), 7.5 * math.sin(2 * math.pi * k / 16)) for k in range(16)], "xy", 37, 42)
for v in fil.data.vertices: v.co.x += -48
bevel(fil, 1.0, 2, 30); parts.append(set_mat(fil, "metal"))
for s_ in (1, -1):   # twin exhaust stubs
    ex = cyl_x("exhaust", 7 * s_, 30, 1.8, -68, -58, 10); parts.append(set_mat(ex, "metal"))

# ---- two bucket seats and a steering wheel
for s_ in (1, -1):
    y = 8.5 * s_
    st = three_view("seat", [(-27, 19), (-8, 19), (-8, 24), (-21, 24), (-24, 38), (-29, 38)], None, None)
    boolean(st, box("sc", -50, 50, y - 6.5, y + 6.5, 0, 100), "INTERSECT")
    bevel(st, 1.6, 2, 30); parts.append(set_mat(st, "seat"))
sw = three_view("wheelrim", [(6, 26), (9, 26), (13, 35), (10, 35)], None, None)
boolean(sw, box("swc", -50, 50, 4.5, 13.5, 0, 100), "INTERSECT")
bevel(sw, 0.6, 1, 30); parts.append(set_mat(sw, "trim"))

# ---- one roll hoop behind the seats (no cage)
HX = -31.0
for s_ in (1, -1):
    leg = box("leg", HX - 1.6, HX + 1.6, 16 * s_ - 1.6, 16 * s_ + 1.6, 26, 47); parts.append(set_mat(leg, "trim"))
top = box("hooptop", HX - 1.6, HX + 1.6, -17.6, 17.6, 45.5, 48.6); parts.append(set_mat(top, "trim"))
for p in parts[-3:]:
    bevel(p, 0.8, 2, 30)

# ---- lamps on the nose, tail lamps on the back panel
for s_ in (1, -1):
    lp = three_view("lamp", None, None, [(6 * s_ + 3.2 * math.cos(2 * math.pi * k / 12), 21.5 + 3.2 * math.sin(2 * math.pi * k / 12)) for k in range(12)])
    boolean(lp, box("lc", 56, 60, -40, 40, 0, 100), "INTERSECT")
    bevel(lp, 0.6, 1, 30); parts.append(set_mat(lp, "lamp"))
    tl = box("tail", -67.0, -65.0, 10 * s_ - 3, 10 * s_ + 3, 22, 26); bevel(tl, 0.4, 1, 30); parts.append(set_mat(tl, "tail"))
car = finish(join("body", parts), 30)

# ---- chassis: wheels and the front arms
run = []
for s_ in (1, -1):
    run += wheel(RX, RR, RY * s_, s_, RR, RW, 26, RR * 0.58)
    run += wheel(FX, FR, FY * s_, s_, FR, FW, 22, FR * 0.6)
    for zz in (11.0, 18.0):
        a = box("arm", FX - 3.5, FX + 3.5, (10.0 if s_ > 0 else -FY + FW / 2), (FY - FW / 2 if s_ > 0 else -10.0), zz - 1.0, zz + 1.0)
        bevel(a, 0.5, 1, 30); run.append(set_mat(a, "trim"))
runner = finish(join("wheels", run), 40)
print("TRIS body", tris(car), "wheels", tris(runner))
export(OUT, [car, runner])
