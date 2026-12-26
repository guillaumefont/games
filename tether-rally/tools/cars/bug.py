# Beach bug (Sand): see docs/car-briefs.md
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
reset()
OUT = os.environ.get("BUG_OUT", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/cars/bug.glb"))
WX = (-38.0, 40.0); WR = 17.0; WY = 36.0; WW = 20.0    # the game's wheel layout for the beach bug
Y0, BELT, ROOF = 14.0, 36.0, 57.0

# ---- one rounded pebble of a body: short, tall-shouldered, the wheels pushed to the corners
def sec(x, z0, z1, w, zs, wt):
    # bottom centre -> sill -> shoulder -> top centre (left half)
    return (x, [(0, z0), (w * 0.8, z0), (w, z0 + 4), (w, zs), (wt, z1 - 2), (wt * 0.5, z1), (0, z1)])
body = loft("body", [
    sec(-63, Y0 + 5, BELT - 4, 20, BELT - 9, 16),
    sec(-58, Y0 + 1, BELT, 27, BELT - 5, 22),
    sec(-40, Y0, BELT + 1, 30, BELT - 4, 25),
    sec(0, Y0, BELT + 1, 30, BELT - 4, 25),
    sec(40, Y0, BELT, 30, BELT - 4, 25),
    sec(58, Y0 + 1, BELT - 2, 27, BELT - 6, 22),
    sec(66, Y0 + 5, BELT - 7, 20, BELT - 11, 15),
], 2)
for wx in WX:
    for s in (1, -1):
        boolean(body, cyl("arch", wx, WR, WR + 2.0, min(24 * s, 45 * s), max(24 * s, 45 * s), 32))
set_mat(body, "paint")
# ---- a painted cabin with flat panes and a flat roof, its pillars leaning in
cs = [(-40, BELT - 3), (24, BELT - 3), (22, BELT + 1), (8, ROOF), (-26, ROOF), (-38, BELT + 1)]
cp = rrect(-41, 25, -25, 25, (9, 9, 9, 9), 4)
cf = [(-25, BELT - 3), (25, BELT - 3), (25, BELT + 1), (19, ROOF), (-19, ROOF), (-25, BELT + 1)]
cab = three_view("cab", cs, cp, cf)
bevel(cab, 2.0, 3, 28); set_mat(cab, "paint")
side_panes = []
for s in (1, -1):
    pass
inset(cab, lambda n, c, a: a > 60 and c.z > BELT + 3 and n.z < 0.85, 3.0, 0.5, "glass")
parts = [body, cab]
# ---- a roof rack carrying a surfboard
for x in (-20, 2):
    parts.append(set_mat(box("rack", x - 1.3, x + 1.3, -19, 19, ROOF, ROOF + 2.4), "trim"))
board = loft("board", [
    (-50, [(0, 0), (3, 0), (4, 0.6), (3, 1.4), (0, 1.4)]),
    (-44, [(0, 0), (7, 0), (8.5, 0.8), (7, 1.8), (0, 1.8)]),
    (-15, [(0, 0), (9.5, 0), (11, 0.9), (9.5, 2.0), (0, 2.0)]),
    (16, [(0, 0), (8.5, 0), (10, 0.8), (8.5, 1.8), (0, 1.8)]),
    (34, [(0, 0.6), (3.5, 0.6), (4.5, 1.1), (3.5, 1.8), (0, 1.8)]),
    (40, [(0, 2.0), (0.6, 2.0), (0.8, 2.3), (0.6, 2.6), (0, 2.6)]),
], 1)
board.data.transform(Matrix.Translation((0, 0, ROOF + 2.4)))
parts.append(set_mat(board, "board"))
# ---- face and tail: two small round lamps, a dark bash bar, a louvred engine lid, round tail lamps
for s in (1, -1):
    l = cyl_x("lamp", 15 * s, Y0 + 13, 3.6, 56, 64.6, 16); parts.append(set_mat(l, "lamp"))
    tl = cyl_x("tail", 17 * s, BELT - 9, 2.8, -64.5, -58, 14); parts.append(set_mat(tl, "tail"))
fb = box("bash", 64, 70, -20, 20, Y0 - 1, Y0 + 4); bevel(fb, 1.4, 2, 30); parts.append(set_mat(fb, "trim"))
for z in (Y0 + 4, Y0 + 1):
    pass
for k in range(4):
    z = BELT - 14 + k * 2.6
    parts.append(set_mat(box("louvre", -64.6, -62.5, -10, 10, z, z + 1.2), "trim"))
rb = box("rbump", -67, -61, -21, 21, Y0, Y0 + 4); bevel(rb, 1.2, 2, 30); parts.append(set_mat(rb, "trim"))
parts = parts[2:] + parts[:2]   # body and cab (with its glass) last
car = finish(join("body", parts), 30)

wl = []
for wx in WX:
    for s in (1, -1):
        wl += wheel(wx, WR, WY * s, s, WR, WW, 22, WR * 0.55, "dish")
wheels = finish(join("wheels", wl), 40)
print("TRIS body", tris(car), "wheels", tris(wheels))
export(OUT, [car, wheels])
