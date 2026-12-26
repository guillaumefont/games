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

# ---- four triangular track pods: a rubber band round a drive sprocket on top and two idlers below, lugged
wl = []
def band(px, s):
    # outline of the pod (a rounded triangle, flat on the ground) as a closed loop, extruded across
    top, r_top, r_low, half = 23.0, 5.5, 6.0, 22.0
    pts = []
    centres = [(px + half - r_low, r_low), (px, top - r_top), (px - half + r_low, r_low)]
    import math as m_
    # walk round the three rounded corners
    def arc(cx, cz, r, a0, a1, n):
        return [(cx + r * m_.cos(m_.radians(a0 + (a1 - a0) * i / n)), cz + r * m_.sin(m_.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
    ang = m_.degrees(m_.atan2(top - r_top - r_low, half - r_low))
    pts += arc(centres[0][0], centres[0][1], r_low, -90, 90 - (90 - ang), 5)
    pts += arc(centres[1][0], centres[1][1], r_top, ang, 180 - ang, 6)
    pts += arc(centres[2][0], centres[2][1], r_low, 180 - ang, 270, 5)
    y0, y1 = (PY - PW / 2) * s, (PY + PW / 2) * s
    outer = prism("band", pts, "xz", min(y0, y1), max(y0, y1))
    # hollow it: the band is 3 thick, the inside shows the sprocket and idlers
    inner_pts = []
    for (x, z) in pts:
        # shrink toward the triangle's centroid
        cx, cz = px, 9.5
        dx, dz = x - cx, z - cz
        l = math.hypot(dx, dz)
        inner_pts.append((x - dx / l * 3.2, z - dz / l * 3.2))
    yin, yout = sorted(((PY - PW / 2 + 1.5) * s, (PY + PW / 2 - 1.5) * s))
    hy = sorted(((PY - PW / 2 + 1.5) * s, (PY + PW / 2 + 6) * s))
    hole = prism("hole", inner_pts, "xz", hy[0], hy[1])
    boolean(outer, hole)
    bevel(outer, 0.8, 1, 30)
    set_mat(outer, "tyre")
    out = [outer]
    # rubber lugs across the band's outer face
    n = len(pts)
    for i in range(0, n - 1, 2):
        (xa, za), (xb, zb) = pts[i], pts[i + 1]
        mx, mz = (xa + xb) / 2, (za + zb) / 2
        tx, tz = xb - xa, zb - za
        l = math.hypot(tx, tz) or 1
        nx, nz = tz / l, -tx / l
        # outward normal points away from the centroid
        if (mx - px) * nx + (mz - 9.5) * nz < 0: nx, nz = -nx, -nz
        lug = box("lug", -1.1, 1.1, min(y0, y1), max(y0, y1), 0, 1.4)
        ang_ = math.atan2(nx, nz)
        lug.data.transform(Matrix.Translation((mx, 0, mz)) @ Matrix.Rotation(ang_, 4, "Y"))
        out.append(set_mat(lug, "tyre"))
    # wheels inside: a sprocket at the top, two idlers at the bottom corners (pale metal with dark hubs)
    for (cx, cz, r) in ((px, top - r_top, r_top - 0.8), (px + half - r_low, r_low, r_low - 0.8), (px - half + r_low, r_low, r_low - 0.8), (px, r_low - 0.5, 4.2)):
        w_ = cyl("idler", cx, cz, r, yin - 0.2 * s, yout + 0.2 * s, 16) if False else cyl("idler", cx, cz, r, min(yin, yout) + 0.5, max(yin, yout) - 0.5, 16)
        bevel(w_, 0.5, 1, 30); out.append(set_mat(w_, "rim"))
        hb = cyl("hub", cx, cz, r * 0.4, min(yin, yout) - 0.2, max(yin, yout) + 0.2, 10); out.append(set_mat(hb, "trim"))
    return out
for px in PX:
    for s in (1, -1):
        wl += band(px, s)
wheels = finish(join("wheels", wl), 40)
print("TRIS body", tris(car), "wheels", tris(wheels))
export(OUT, [car, wheels])
