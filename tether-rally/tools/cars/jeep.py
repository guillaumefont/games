# Jeep (Forest): see docs/car-briefs.md
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
reset()
OUT = os.environ.get("JEEP_OUT", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/cars/jeep.glb"))
WX = (-38.0, 40.0); WR = 18.0; WY = 36.0; WW = 16.0    # the game's wheel layout for the jeep
Y0, BELT, HOOD = 15.0, 39.0, 41.0

# ---- a flat-sided open tub, a flat bonnet ahead of it, flat wings standing out over the wheels
tub = three_view("tub", [(-60, Y0), (30, Y0), (30, BELT), (-60, BELT)], rrect(-60, 30, -24, 24, (0, 0, 4, 4), 3), None)
bon = three_view("bonnet", [(26, Y0 + 3), (68, Y0 + 3), (68.5, HOOD - 1.5), (66.5, HOOD), (26, HOOD)], rrect(26, 69, -21, 21, (3, 3, 0, 0), 2), None)
union(tub, bon)
boolean(tub, three_view("cockpit", None, rrect(-56, 24, -21, 21, 3, 3), [(-21, Y0 + 5), (21, Y0 + 5), (21, 80), (-21, 80)]))
# rear wheel openings cut square into the tub sides
for s in (1, -1):
    boolean(tub, prism("arch", rrect(WX[0] - WR - 1.5, WX[0] + WR + 1.5, -5, 2 * WR + 1.5, (0, 7, 7, 0), 3), "xz", 18 * s, 40 * s))
bevel(tub, 1.2, 3, 30); set_mat(tub, "paint")
parts = [tub]
for s in (1, -1):
    # front wing: flat on top, its nose dropping steeply to the bumper
    fw = prism("fwing", [(16, BELT - 4), (20, HOOD - 1.5), (58, HOOD - 1.5), (67, 26), (67, 23.5), (64.5, 23.5), (56, HOOD - 3.5), (22, HOOD - 3.5), (19, BELT - 4)], "xz",
               min(19 * s, 35 * s), max(19 * s, 35 * s))
    bevel(fw, 0.6, 2, 30); parts.append(set_mat(fw, "paint"))
    # rear wing: a flat shelf over the rear tyre, running into the tub
    rw = prism("rwing", [(-60, BELT - 1.8), (-17, BELT - 1.8), (-17, BELT), (-60, BELT)], "xz", min(22 * s, 35 * s), max(22 * s, 35 * s))
    bevel(rw, 0.6, 2, 30); parts.append(set_mat(rw, "paint"))
# ---- a flat windscreen frame leaning back slightly, the pane set inside it
import math as _m
fr = prism("frame", [(25.5, BELT), (28.0, BELT), (19.5, BELT + 18), (17.0, BELT + 18)], "xz", -22.5, 22.5)
boolean(fr, prism("fh", [(18, BELT + 2.5), (32, BELT + 2.5), (25, BELT + 15.5), (12, BELT + 15.5)], "xz", -20, 20))
bevel(fr, 0.6, 2, 30); parts.append(set_mat(fr, "paint"))
pane = prism("pane", [(25.9, BELT + 2.5), (26.6, BELT + 2.5), (21.2, BELT + 15.5), (20.5, BELT + 15.5)], "xz", -20, 20)
parts.append(set_mat(pane, "glass"))
# ---- inside: two front seats, a rear bench, a steering wheel, a roll bar
parts.append(set_mat(box("floor", -56, 24, -21, 21, Y0 + 5, Y0 + 6.2), "trim"))
for y in (-10.5, 10.5):
    sb = box("seat", -16, -4, y - 6.5, y + 6.5, Y0 + 6, Y0 + 12); bevel(sb, 1.2, 2, 30); parts.append(set_mat(sb, "seat"))
    bk = box("back", -19, -15, y - 6.5, y + 6.5, Y0 + 10, BELT + 8); bevel(bk, 1.2, 2, 30); parts.append(set_mat(bk, "seat"))
bench = box("bench", -54, -40, -18, 18, Y0 + 6, Y0 + 12); bevel(bench, 1.2, 2, 30); parts.append(set_mat(bench, "seat"))
bb = box("benchback", -57, -53, -18, 18, Y0 + 10, BELT + 5); bevel(bb, 1.2, 2, 30); parts.append(set_mat(bb, "seat"))
sw = cyl_x("wheel", 10.5, BELT + 4, 5.0, 12, 13.5, 16); parts.append(set_mat(sw, "trim"))
col_ = box("column", 13, 22, 9.8, 11.2, BELT - 2, BELT + 3); parts.append(set_mat(col_, "trim"))
HX = -30.0
for s in (1, -1):
    leg = box("leg", HX - 1.7, HX + 1.7, 20 * s - 1.7, 20 * s + 1.7, BELT - 2, BELT + 20); bevel(leg, 0.7, 2, 30); parts.append(set_mat(leg, "trim"))
top = box("bartop", HX - 1.7, HX + 1.7, -21.7, 21.7, BELT + 17, BELT + 20.4); bevel(top, 0.7, 2, 30); parts.append(set_mat(top, "trim"))
# ---- face: a dark grille panel with horizontal bars, round lamps on the wings' noses, bumpers
gp = box("grille", 67.5, 69.2, -14, 14, Y0 + 6, HOOD - 3); bevel(gp, 0.5, 1, 30); parts.append(set_mat(gp, "trim"))
for z in (Y0 + 9, Y0 + 13, Y0 + 17):
    parts.append(set_mat(box("gbar", 69.0, 69.8, -12, 12, z, z + 1.6), "paint"))
for s in (1, -1):
    lp = cyl_x("lamp", 24 * s, 29.5, 3.6, 66.0, 68.8, 14); parts.append(set_mat(lp, "lamp"))
    rim = cyl_x("bezel", 24 * s, 29.5, 4.6, 65.5, 68.0, 14); parts.append(set_mat(rim, "trim"))
    tl = box("tail", -61.2, -59.6, 19 * s - 2.5, 19 * s + 2.5, BELT - 9, BELT - 4); bevel(tl, 0.4, 1, 30); parts.append(set_mat(tl, "tail"))
fb = box("fbump", 68, 73, -30, 30, Y0 - 1, Y0 + 4); bevel(fb, 1.0, 2, 30); parts.append(set_mat(fb, "trim"))
rb = box("rbump", -64, -59.5, -26, 26, Y0 - 1, Y0 + 4); bevel(rb, 1.0, 2, 30); parts.append(set_mat(rb, "trim"))
# ---- a spare wheel on the tail
sp = cyl_x("spare", 0, 27, 12.5, -67.5, -61, 20); bevel(sp, 1.5, 2, 30); parts.append(set_mat(sp, "tyre"))
sr = cyl_x("sparerim", 0, 27, 7.5, -68.0, -64, 16); parts.append(set_mat(sr, "rim"))
sh = cyl_x("sparehub", 0, 27, 3.0, -68.5, -66, 10); parts.append(set_mat(sh, "trim"))
car = finish(join("body", parts), 30)

wl = []
for wx in WX:
    for s in (1, -1):
        wl += wheel(wx, WR, WY * s, s, WR, WW, 24, WR * 0.58, "steel")
wheels = finish(join("wheels", wl), 40)
print("TRIS body", tris(car), "wheels", tris(wheels))
export(OUT, [car, wheels])
