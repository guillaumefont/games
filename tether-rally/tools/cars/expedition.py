# Expedition truck (Rock): see docs/car-briefs.md
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
reset()
OUT = os.environ.get("EXPEDITION_OUT", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/cars/expedition.glb"))
WX = (-46.0, -20.0, 46.0); WR = 18.0; WY = 36.0; WW = 16.0    # the game's wheel layout: a tandem at the back
Y0, BELT, HOOD, ROOF = 16.0, 42.0, 44.0, 64.0

# ---- a short bonneted cab up front
side = [(10, Y0), (70, Y0), (72, Y0 + 8), (72, 36), (69, HOOD - 1), (64, HOOD), (38, HOOD + 1), (10, HOOD + 1)]
front = [(-27, Y0), (27, Y0), (27.5, 36), (26, HOOD + 2), (-26, HOOD + 2), (-27.5, 36)]
nose = three_view("nose", side, rrect(10, 73, -27, 27, (6, 6, 0, 0), 4), front)
for s in (1, -1):
    boolean(nose, prism("arch", rrect(WX[2] - WR - 1.5, WX[2] + WR + 1.5, -5, 2 * WR + 1.5, (0, 7, 7, 0), 3), "xz", min(20 * s, 40 * s), max(20 * s, 40 * s)))
bevel(nose, 1.6, 4, 30); set_mat(nose, "paint")
cs = [(12, BELT - 3), (40, BELT - 3), (39, BELT + 1), (33, ROOF - 2), (14, ROOF - 2), (12, BELT + 1)]
cab = three_view("cab", cs, rrect(12, 40, -26, 26, (4, 4, 3, 3), 3),
                 [(-26, BELT - 3), (26, BELT - 3), (26, BELT + 1), (23.5, ROOF - 2), (-23.5, ROOF - 2), (-26, BELT + 1)])
bevel(cab, 1.6, 4, 28); set_mat(cab, "paint")
inset(cab, lambda n, c, a: a > 80 and c.z > BELT + 3 and n.x > 0.5, 2.6, 0.5, "glass")
panes = []
for s in (1, -1):
    boolean(cab, box("swc", 18, 33, min(25.2 * s, 40 * s), max(25.2 * s, 40 * s), BELT + 3, ROOF - 7))
    panes.append(set_mat(box("sidepane", 18, 33, min(25.6 * s, 25.9 * s), max(25.6 * s, 25.9 * s), BELT + 3, ROOF - 7), "glass"))
# ---- the camper box: one big rounded-edge box over the rear tandem, small flat windows, a door
camp = three_view("camper", [(-68, Y0 + 12), (8, Y0 + 12), (8, ROOF + 6), (-68, ROOF + 6)], rrect(-68, 8, -29, 29, 5, 3), None)
boolean(camp, prism("tandem", rrect(WX[0] - WR - 2, WX[1] + WR + 2, -5, 2 * WR + 2, (0, 7, 7, 0), 3), "xz", -40, 40))
bevel(camp, 3.0, 4, 30); set_mat(camp, "paint")
for s in (1, -1):
    for (x0, x1) in ((-60, -44), (-10, 2)):
        boolean(camp, box("wc", x0, x1, min(28.4 * s, 40 * s), max(28.4 * s, 40 * s), BELT + 6, ROOF - 2))
        panes.append(set_mat(box("win", x0, x1, min(28.8 * s, 29.1 * s), max(28.8 * s, 29.1 * s), BELT + 6, ROOF - 2), "glass"))
door = box("door", -38, -22, 28.6, 29.6, Y0 + 14, ROOF); bevel(door, 0.5, 1, 30)
boolean(door, box("dw", -35, -25, 28, 31, ROOF - 14, ROOF - 4))
panes.append(set_mat(box("doorwin", -35, -25, 29.1, 29.3, ROOF - 14, ROOF - 4), "glass"))
parts = [set_mat(door, "paint_dark")]
# a dark seal between cab and box
parts.append(set_mat(box("bellows", 6, 12, -22, 22, BELT - 2, ROOF - 4), "trim"))
# ---- roof: a rack with a folded tent and jerry cans; a ladder up the back; a spare wheel
for s in (1, -1):
    parts.append(set_mat(box("rail", -64, 4, 24 * s - 1.2, 24 * s + 1.2, ROOF + 6, ROOF + 8.4), "trim"))
for x in (-60, -36, -12, 2):
    parts.append(set_mat(box("bar", x - 1.2, x + 1.2, -25, 25, ROOF + 6, ROOF + 7.4), "trim"))
tent = box("tent", -58, -26, -20, 20, ROOF + 7.4, ROOF + 15); bevel(tent, 2.4, 3, 30); parts.append(set_mat(tent, "canvas"))
for y in (-14, -6, 2):
    jc = box("can", -16, -4, y - 3.2, y + 3.2, ROOF + 7.4, ROOF + 17); bevel(jc, 0.8, 2, 30); parts.append(set_mat(jc, "paint_dark"))
for y in (10, 18):
    parts.append(set_mat(box("ladderrail", -69.6, -68.4, y - 0.8, y + 0.8, Y0 + 14, ROOF + 8), "trim"))
for z in range(int(Y0 + 18), int(ROOF + 6), 6):
    parts.append(set_mat(box("rung", -69.8, -68.2, 10, 18, z, z + 1.2), "trim"))
sp = cyl_x("spare", -6, 46, 13.5, -74.5, -68, 20); bevel(sp, 1.5, 2, 30); parts.append(set_mat(sp, "tyre"))
parts.append(set_mat(cyl_x("sparerim", -6, 46, 8, -75, -71, 14), "rim"))
# ---- face: a dark grille with round lamps, a crisp bull bar, mirrors; tail lamps, mud flaps
gr = box("grille", 71.5, 73, -16, 16, Y0 + 8, 36); bevel(gr, 0.5, 1, 30); parts.append(set_mat(gr, "trim"))
for z in (Y0 + 11, Y0 + 15):
    parts.append(set_mat(box("gbar", 72.8, 73.6, -14, 14, z, z + 1.6), "paint"))
for s in (1, -1):
    parts.append(set_mat(cyl_x("lamp", 21 * s, 31, 3.6, 70, 73.6, 14), "lamp"))
    parts.append(set_mat(box("tail", -69.2, -67.8, 22 * s - 3, 22 * s + 3, Y0 + 14, Y0 + 19), "tail"))
    parts.append(set_mat(box("flap", -66, -64.8, WY * s - 7, WY * s + 7, Y0 - 9, Y0 + 12), "trim"))
    m = box("mirror", 36, 39, min(27 * s, 32 * s), max(27 * s, 32 * s), BELT + 2, BELT + 11); bevel(m, 0.6, 1, 30); parts.append(set_mat(m, "trim"))
bb = box("bullbar", 73, 79, -26, 26, Y0 - 2, Y0 + 4); bevel(bb, 1.0, 2, 30); parts.append(set_mat(bb, "trim"))
for y in (-12, 12):
    parts.append(set_mat(box("bbup", 76, 78.5, y - 1.2, y + 1.2, Y0 + 4, 38), "trim"))
parts.append(set_mat(box("bbtop", 76, 78.5, -13.2, 13.2, 36, 38.4), "trim"))
for s in (1, -1):
    parts.append(set_mat(box("rail", -66, 12, 13 * s - 2.5, 13 * s + 2.5, Y0 + 2, Y0 + 12), "trim"))
parts += panes + [camp, nose, cab]   # painted shells last
car = finish(join("body", parts), 30)

wl = []
for wx in WX:
    for s in (1, -1):
        wl += wheel(wx, WR, WY * s, s, WR, WW, 20, WR * 0.58, "steel")
wheels = finish(join("wheels", wl), 40)
print("TRIS body", tris(car), "wheels", tris(wheels))
export(OUT, [car, wheels])
