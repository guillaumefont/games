# Rally raid (Sand): see docs/car-briefs.md
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
reset()
OUT = os.environ.get("RALLY_OUT", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/cars/rally.glb"))
WX = (-40.0, 42.0); WR = 20.0; WY = 36.0; WW = 18.0    # the game's wheel layout for the rally car
Y0, BELT, HOOD, ROOF = 15.0, 45.0, 47.0, 67.0

# ---- a low, wide body: a short sloping bonnet, the cab in the middle, a long flat rear deck
side = [(-68, Y0 + 2), (-62, Y0), (64, Y0), (70, Y0 + 6), (71, 34), (68, 41), (60, HOOD), (24, HOOD + 1), (-66, BELT), (-68.5, BELT - 4)]
plan = rrect(-69, 72, -31, 31, (12, 12, 7, 7), 6)
front = [(-30, Y0), (30, Y0), (31, 34), (29.5, HOOD + 2), (-29.5, HOOD + 2), (-31, 34)]
body = three_view("body", side, plan, front)
# squared flares standing proud over all four wheels, hugging the tyre, straight sides ending square at the sill,
# a convex shoulder rolling into the flank (the Pickup's arch rules)
OPEN_W, OPEN_TOP, OPEN_R = WR + 1.3, 2 * WR + 1.3, 9.0
SHOULDER = [(31.0 + 6.0 * math.cos(math.radians(a)), 32.0 + (HOOD + 1 - 32.0) * math.sin(math.radians(a))) for a in range(0, 91, 10)]
for wx in WX:
    fl = rrect(wx - OPEN_W - 5.5, wx + OPEN_W + 5.5, Y0, OPEN_TOP + 4.0, (0, 9, 9, 0), 3)
    f = prism("flare", fl, "xz", -37.0, 37.0)
    fc = three_view("fc", [(-68, 0), (64, 0)] + side[3:], rrect(-69, 72, -37, 37, (12, 12, 7, 7), 4),
                    [(-37, 0), (37, 0)] + SHOULDER + [(-y, z) for (y, z) in reversed(SHOULDER)])
    boolean(f, fc, "INTERSECT")
    union(body, f)
for wx in WX:
    for s in (1, -1):
        boolean(body, prism("arch", rrect(wx - OPEN_W, wx + OPEN_W, -5, OPEN_TOP, (0, OPEN_R, OPEN_R, 0), 4), "xz", 24 * s, 45 * s))
# a shallow well in the rear deck for the spare wheels
boolean(body, box("well", -62, -24, -24, 24, BELT - 3, 80))
bevel(body, 1.6, 3, 30); set_mat(body, "paint")
parts = [body]
# ---- a compact cab, its screen raked back hard, flat panes, a roof scoop
cs = [(-26, BELT - 3), (30, BELT - 3), (28, HOOD + 1), (8, ROOF), (-18, ROOF), (-25.5, BELT + 1)]
cp = rrect(-26, 31, -27, 27, (7, 7, 4, 4), 3)
cf = [(-27, BELT - 3), (27, BELT - 3), (27, BELT + 1), (22, ROOF), (-22, ROOF), (-27, BELT + 1)]
cab = three_view("cab", cs, cp, cf)
bevel(cab, 1.6, 3, 28); set_mat(cab, "paint")
inset(cab, lambda n, c, a: a > 100 and c.z > BELT + 3 and n.z < 0.85, 3.0, 0.5, "glass")
parts.append(cab)
sc = three_view("scoop", [(-6, ROOF - 1), (8, ROOF - 1), (8, ROOF + 4.5), (-4, ROOF + 4.5)], rrect(-8, 10, -7, 7, 2, 2), None)
bevel(sc, 0.8, 2, 30); parts.append(set_mat(sc, "paint"))
parts.append(set_mat(box("scoopmouth", 7.6, 8.4, -5.5, 5.5, ROOF + 0.5, ROOF + 3.8), "trim"))
# ---- two spare wheels lying in the deck, strapped down
for x in (-52, -34):
    tyre = three_view("spare", None, [(x + 10.5 * math.cos(2 * math.pi * k / 20), 10.5 * math.sin(2 * math.pi * k / 20)) for k in range(20)], None)
    boolean(tyre, box("sc", -100, 100, -100, 100, BELT - 3, BELT + 4), "INTERSECT"); bevel(tyre, 1.2, 2, 30); parts.append(set_mat(tyre, "tyre"))
    rim = three_view("sparerim", None, [(x + 6 * math.cos(2 * math.pi * k / 14), 6 * math.sin(2 * math.pi * k / 14)) for k in range(14)], None)
    boolean(rim, box("rc", -100, 100, -100, 100, BELT + 3, BELT + 4.4), "INTERSECT"); parts.append(set_mat(rim, "rim"))
    parts.append(set_mat(box("strap", x - 1.2, x + 1.2, -24, 24, BELT + 4, BELT + 4.8), "trim"))
# ---- face: a light pod of four round lamps across the bonnet's nose, a dark skid plate, tow hooks
pod = box("lightpod", 58, 64, -20, 20, HOOD - 0.5, HOOD + 5); bevel(pod, 1.2, 2, 30); parts.append(set_mat(pod, "trim"))
for y in (-14.5, -5, 5, 14.5):
    l = cyl_x("lamp", y, HOOD + 2.3, 3.4, 63.5, 64.6, 14); parts.append(set_mat(l, "lamp"))
gr = box("grille", 70, 71.8, -18, 18, Y0 + 7, Y0 + 13); bevel(gr, 0.5, 1, 30); parts.append(set_mat(gr, "trim"))
skid = prism("skid", [(56, Y0 - 1.5), (70, Y0 - 1.5), (74, Y0 + 5), (71.5, Y0 + 6), (68, Y0 + 1)], "xz", -22, 22); bevel(skid, 0.8, 2, 30); parts.append(set_mat(skid, "trim"))
for s in (1, -1):
    hl = box("lamp2", 70.0, 71.6, min(20 * s, 26 * s), max(20 * s, 26 * s), Y0 + 13, Y0 + 17); parts.append(set_mat(hl, "lamp"))
    tl = box("tail", -69.6, -68.2, 21 * s - 4, 21 * s + 4, BELT - 10, BELT - 5); parts.append(set_mat(tl, "tail"))
    mf = box("flap", -64, -62.8, WY * s - 8, WY * s + 8, Y0 - 9, Y0 + 6); parts.append(set_mat(mf, "trim"))
    m = three_view("mirror", [(22, 50), (28, 50), (27.5, 55), (22.5, 55)], None, None)
    boolean(m, box("mc", -100, 100, min(27 * s, 33 * s), max(27 * s, 33 * s), 0, 100), "INTERSECT")
    bevel(m, 0.6, 2, 30); parts.append(set_mat(m, "trim"))
rb = box("rbump", -71, -66, -27, 27, Y0, Y0 + 6); bevel(rb, 1.0, 2, 30); parts.append(set_mat(rb, "trim"))
parts = parts[2:] + parts[:2]   # body and cab (with its glass) last
car = finish(join("body", parts), 30)

wl = []
for wx in WX:
    for s in (1, -1):
        wl += wheel(wx, WR, WY * s, s, WR, WW, 22, WR * 0.58, "steel")
wheels = finish(join("wheels", wl), 40)
print("TRIS body", tris(car), "wheels", tris(wheels))
export(OUT, [car, wheels])
