# Log hauler (Forest): see docs/car-briefs.md
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
reset()
OUT = os.environ.get("HAULER_OUT", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/cars/hauler.glb"))
WX = (-44.0, -22.0, 46.0); WR = 15.0; WY = 34.0; WW = 14.0    # the game's wheel layout: a tandem at the back
Y0, BELT, ROOF = 13.0, 37.0, 60.0

# ---- a squared cab-over cab: flat face, flat glass, wheel set under its front corners
cs = [(28, Y0), (69, Y0), (70, BELT), (68.5, ROOF - 3), (66, ROOF), (30, ROOF), (28, ROOF - 3)]
cp = rrect(28, 70, -26, 26, (6, 6, 3, 3), 4)
cf = [(-26, Y0), (26, Y0), (26, ROOF - 4), (23.5, ROOF), (-23.5, ROOF), (-26, ROOF - 4)]
cab = three_view("cab", cs, cp, cf)
for s in (1, -1):
    boolean(cab, prism("arch", rrect(WX[2] - WR - 1.5, WX[2] + WR + 1.5, -5, 2 * WR + 1.5, (0, 6, 6, 0), 3), "xz", 20 * s, 40 * s))
bevel(cab, 1.6, 3, 28); set_mat(cab, "paint")
inset(cab, lambda n, c, a: a > 100 and c.z > BELT + 3 and n.x > 0.5, 3.0, 0.5, "glass")
side_panes = []
for s in (1, -1):
    boolean(cab, box("swc", 40, 63, min(25.2 * s, 40 * s), max(25.2 * s, 40 * s), BELT + 3, ROOF - 5))
    sp = box("sidepane", 40, 63, min(25.6 * s, 25.9 * s), max(25.6 * s, 25.9 * s), BELT + 3, ROOF - 5); side_panes.append(set_mat(sp, "glass"))
parts = [cab] + side_panes
# a dark band below the screen with the lamps in it, a dark bumper, mirrors on arms
gb = box("grille", 69.5, 71.0, -20, 20, Y0 + 8, BELT - 4); bevel(gb, 0.6, 1, 30); parts.append(set_mat(gb, "trim"))
for z in (Y0 + 11, Y0 + 15, Y0 + 19):
    parts.append(set_mat(box("gbar", 70.8, 71.6, -14, 14, z, z + 1.6), "paint"))
for s in (1, -1):
    l = box("lamp", 70.6, 71.8, 16 * s - 3.5, 16 * s + 3.5, Y0 + 11, Y0 + 17); bevel(l, 0.4, 1, 30); parts.append(set_mat(l, "lamp"))
    ma = box("marm", 60, 62, min(25 * s, 30 * s), max(25 * s, 30 * s), BELT + 6, BELT + 7.5); parts.append(set_mat(ma, "trim"))
    m = box("mirror", 58.5, 61.5, 30 * s - 1.5, 30 * s + 1.5, BELT + 2, BELT + 12); bevel(m, 0.6, 1, 30); parts.append(set_mat(m, "trim"))
    st = box("step", 34, 50, 24 * s - 1.5 if s > 0 else -27.5, 27.5 if s > 0 else -22.5, Y0 + 1, Y0 + 3); parts.append(set_mat(st, "trim"))
fb = box("fbump", 69, 74, -27, 27, Y0 - 2, Y0 + 5); bevel(fb, 1.0, 2, 30); parts.append(set_mat(fb, "trim"))
# roof: a low air deflector
dfl = prism("deflector", [(34, ROOF), (56, ROOF), (40, ROOF + 6), (34, ROOF + 6)], "xz", -20, 20); bevel(dfl, 0.8, 2, 30); parts.append(set_mat(dfl, "paint"))
# ---- the chassis: dark frame rails, fuel tanks and an exhaust stack behind the cab
for s in (1, -1):
    r_ = box("rail", -68, 30, 13 * s - 2.5, 13 * s + 2.5, Y0 + 2, Y0 + 9); parts.append(set_mat(r_, "trim"))
    tk = cyl_x("tank", 21 * s, Y0 + 7, 5.5, 4, 24, 14); bevel(tk, 0.6, 1, 30); parts.append(set_mat(tk, "metal"))
exh = three_view("exhaust", None, [(25 + 2.0 * math.cos(2 * math.pi * k / 10), 21 + 2.0 * math.sin(2 * math.pi * k / 10)) for k in range(10)], None)
boolean(exh, box("ec", -100, 100, -100, 100, Y0 + 10, ROOF + 8), "INTERSECT"); parts.append(set_mat(exh, "metal"))
# ---- the log bed: cross bunks with stakes, a headboard behind the cab, five logs
for x in (-58, -34, -8, 14):
    b = box("bunk", x - 2.5, x + 2.5, -24, 24, Y0 + 9, Y0 + 13); parts.append(set_mat(b, "trim"))
    for s in (1, -1):
        stk = box("stake", x - 1.6, x + 1.6, 22 * s - 1.6, 22 * s + 1.6, Y0 + 13, 52); bevel(stk, 0.5, 1, 30); parts.append(set_mat(stk, "trim"))
hb = box("headboard", 21, 24.5, -24, 24, Y0 + 9, 54); boolean(hb, box("hbw", 20, 26, -19, 19, Y0 + 15, 49)); bevel(hb, 0.6, 1, 30); parts.append(set_mat(hb, "trim"))
for z in (Y0 + 22, Y0 + 30, 44):
    parts.append(set_mat(box("hbar", 21.8, 23.6, -19, 19, z, z + 2.2), "trim"))
LZ = Y0 + 13 + 6.5
for ly, lz in ((-13.2, LZ), (0.0, LZ), (13.2, LZ), (-6.6, LZ + 11.4), (6.6, LZ + 11.4)):
    lg = cyl_x("log", ly, lz, 6.5, -66, 18, 10); parts.append(set_mat(lg, "wood"))
    for e in (-66, 18):
        cap = cyl_x("cap", ly, lz, 5.4, e - 0.4, e + 0.4, 10); parts.append(set_mat(cap, "woodend"))
# ---- the tail: a dark bumper with lamps, mud flaps behind the tandem
rb = box("rbump", -70, -66, -24, 24, Y0 - 1, Y0 + 5); bevel(rb, 0.8, 2, 30); parts.append(set_mat(rb, "trim"))
for s in (1, -1):
    tl = box("tail", -70.8, -69.6, 19 * s - 3, 19 * s + 3, Y0 + 1, Y0 + 4); parts.append(set_mat(tl, "tail"))
    mf = box("flap", -63, -61.8, WY * s - 7.5, WY * s + 7.5, Y0 - 6, Y0 + 9); parts.append(set_mat(mf, "trim"))
    ar = box("flaparm", -63, -61.8, 13 * s, WY * s, Y0 + 7, Y0 + 9) if s > 0 else box("flaparm", -63, -61.8, -WY, -13, Y0 + 7, Y0 + 9); parts.append(set_mat(ar, "trim"))
    # flat fenders over the tandem
    fd = box("fender", WX[0] - WR - 1, WX[1] + WR + 1, WY * s - 7.5, WY * s + 7.5, 2 * WR + 2, 2 * WR + 3.2); bevel(fd, 0.6, 2, 30); parts.append(set_mat(fd, "trim"))
    for x in (WX[0] - WR - 1, WX[1] + WR + 1):
        fs = box("fstay", x - 0.8, x + 0.8, 13 * s if s > 0 else -WY + 6, WY - 6 if s > 0 else -13, Y0 + 8, 2 * WR + 2.4); parts.append(set_mat(fs, "trim"))
parts = parts[1:] + parts[:1]   # the cab (with its glass) last, so nothing is drawn over its windows
car = finish(join("body", parts), 30)

wl = []
for wx in WX:
    for s in (1, -1):
        wl += wheel(wx, WR, WY * s, s, WR, WW, 20, WR * 0.6, "steel")
wheels = finish(join("wheels", wl), 40)
print("TRIS body", tris(car), "wheels", tris(wheels))
export(OUT, [car, wheels])
