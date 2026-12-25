# Snowmobile (Snow, default): see docs/car-briefs.md
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
from kit import _obj, _apply
reset()
OUT = os.environ.get("SLED_OUT") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../art/cars/sled.glb")

def sec(x, z0, z1, w, zs, wt, keel=0.55):
    # bottom centre, bottom edge, the side's crease (shoulder), the top's edge, top centre
    return (x, [(0, z0), (w * keel, z0), (w, z0 + 3), (w, zs), (wt, z1 - 1.5), (wt * 0.45, z1), (0, z1)])

# ---- the hood: a flat, wide nose like a duck's beak, swelling into a high cowl, the flanks pinched to a crisp
# shoulder line that runs back to the footwells
NOSE = os.environ.get("SLED_NOSE", "blunt")
if NOSE == "blunt":
    # short and blunt: the hood stays high and ends in a wide, rounded, nearly upright front
    front = [sec(67.5, 19.0, 25.5, 14, 22.0, 11, 0.8), sec(65, 17.0, 28.5, 18.5, 23.5, 14.5),
             sec(58, 15.5, 32.5, 21, 26.5, 15.5), sec(48, 15.0, 36.5, 22.5, 29.0, 16)]
else:
    # one smooth slope from the cowl down to a low, wide, rounded front, no dip
    front = [sec(71, 18.5, 21.5, 13, 20.0, 10.5, 0.8), sec(66, 17.0, 25.0, 18, 22.0, 14),
             sec(56, 15.5, 30.5, 21, 25.5, 15.5), sec(45, 14.8, 36.0, 22.5, 29.0, 16)]
hood = loft("hood", front + [
    sec(30, 14, 43, 24, 32, 17),
    sec(18, 14, 44, 24.5, 32, 17),
    sec(8, 14, 41, 24, 31, 16),
    sec(2, 14, 33, 23, 29, 16),
], 2, lambda k: 0.9 if k in (3,) else (0.6 if k == 4 else 0.0))
set_mat(hood, "paint")
# ---- the tunnel over the track, body colour, square-shouldered
tun = loft("tunnel", [
    sec(4, 14, 30, 19, 27, 17, 0.9),
    sec(-20, 14, 29, 18.5, 26.5, 16.5, 0.9),
    sec(-52, 15, 28, 17.5, 25.5, 15.5, 0.9),
    sec(-62, 17, 27, 16.5, 24.5, 14, 0.9),
    sec(-65, 19, 26, 14, 23.5, 11, 0.9),
], 2, lambda k: 0.8 if k == 3 else 0.0)
set_mat(tun, "paint")
# ---- the seat: a long saddle, a dark, firm shape with crisp edges and a little rise at the back
seat = loft("seat", [
    (4, [(0, 30), (10, 30), (12, 33), (11, 36.5), (6, 38), (0, 38)]),
    (-10, [(0, 28), (12, 28), (13.5, 32), (12.5, 37), (7, 38.5), (0, 38.5)]),
    (-40, [(0, 27), (12, 27), (13.5, 31), (12.5, 36.5), (7, 38), (0, 38)]),
    (-52, [(0, 27), (11.5, 27), (13, 31), (12, 38), (7, 40), (0, 40)]),
    (-58, [(0, 27), (9, 27), (10, 31), (9, 37.5), (5, 39), (0, 39)]),
], 2, lambda k: 0.7 if k in (2, 3) else 0.0)
set_mat(seat, "seat")
# ---- windscreen: one flat tinted pane leaning back from the cowl's top, thin, never bulging
def pane(name, base, top, wb, wt, th):
    # a flat quad from the base line (x, z) to the top line, wb / wt half widths, th thick
    (bx, bz), (tx, tz) = base, top
    d = Vector((tx - bx, 0, tz - bz)).normalized()
    nrm = Vector((d.z, 0, -d.x)) * th   # forward-facing normal
    pts = [Vector((bx, -wb, bz)), Vector((bx, wb, bz)), Vector((tx, wt, tz)), Vector((tx, -wt, tz))]
    bm = bmesh.new()
    lo = [bm.verts.new(p) for p in pts]
    hi = [bm.verts.new(p + nrm) for p in pts]
    bm.faces.new(lo); bm.faces.new(list(reversed(hi)))
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new([lo[i], lo[j], hi[j], hi[i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _obj(name, bm)
ws = pane("screen", (24.0, 41.6), (13.0, 50.5), 14.0, 10.5, 0.8)
set_mat(ws, "glass")
# ---- handlebar with hand guards, just behind the screen
bar = cyl_x("bar", 0, 47.5, 1.3, -0.5, 0.5, 8)
bar = prism("bar", [(y, z) for (y, z) in [(-17, 46.5), (17, 46.5), (17, 48.8), (-17, 48.8)]], "yz", 4.5, 7.0)
bevel(bar, 0.5, 1, 30); set_mat(bar, "trim")
parts = [hood, tun, seat, ws, bar]
for s_ in (1, -1):
    g = three_view("guard", [(2.5, 45.5), (8.5, 45.5), (10, 49.5), (4, 49.5)], None, None)
    boolean(g, box("gc", -50, 50, 15.5 * s_ if s_ > 0 else -21, 21 if s_ > 0 else -15.5, 0, 100), "INTERSECT")
    bevel(g, 0.8, 2, 30); parts.append(set_mat(g, "trim"))
    # running boards: flat dark footrests either side of the tunnel
    rb = three_view("board", None, rrect(-34, 6, 16.5 * s_ if s_ > 0 else -27.5, 27.5 if s_ > 0 else -16.5, (0, 3, 3, 0) if s_ > 0 else (3, 0, 0, 3), 2), None)
    boolean(rb, box("rc", -100, 100, -40, 40, 13.0, 15.0), "INTERSECT")
    bevel(rb, 0.6, 1, 30); parts.append(set_mat(rb, "trim"))
    tl = box("tail", -66.2, -63.5, 4 * s_ if s_ > 0 else -11, 11 if s_ > 0 else -4, 21.5, 24.5); bevel(tl, 0.5, 1, 30)
    parts.append(set_mat(tl, "tail"))
# slim lamps: patches cut from the nose's own surface, raised a hair, so they sit flush
def skin(src, cutter, lift, name):
    p = dup(src, name=name)
    boolean(p, cutter, "INTERSECT")
    bm = bmesh.new(); bm.from_mesh(p.data)
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * lift
    bm.to_mesh(p.data); bm.free()
    return p
for s_ in (1, -1):
    lp = skin(hood, three_view("lc", [(58.5, 20.0), (63.5, 19.0), (63.5, 40.0), (58.5, 40.0)], None, None), 0.0, "lamp")
    boolean(lp, box("ls", -100, 100, 5.5 * s_ if s_ > 0 else -14.5, 14.5 if s_ > 0 else -5.5, 0, 100), "INTERSECT")
    bm = bmesh.new(); bm.from_mesh(lp.data); bm.normal_update()
    for v in bm.verts: v.co += v.normal * 0.35
    bm.to_mesh(lp.data); bm.free()
    parts.append(set_mat(lp, "lamp"))
car = finish(join("body", parts), 30)

# ---- on the chassis: the track and the skis
run = []
track = three_view("track", rrect(-63, 3, 0, 17, 8.5, 5), None, None)
boolean(track, box("tk", -100, 100, -15, 15, -10, 40), "INTERSECT")
bevel(track, 1.5, 2, 30); run.append(set_mat(track, "tyre"))
for bx in (-50, -32, -14):   # bogie wheels showing on the track's flank
    for s_ in (1, -1):
        w = cyl("bogie", bx, 6.0, 4.6, 15.0 * s_, 15.8 * s_ if s_ > 0 else -15.8, 16)
        run.append(set_mat(w, "trim"))
for s_ in (1, -1):
    y = 29.0 * s_
    sk = three_view("ski", [(20, 0), (56, 0), (62, 1.6), (66, 5.5), (67, 8.5), (64.5, 8.5), (60, 4.0), (54, 3.0), (20, 3.0)], None, None)
    boolean(sk, box("sc", -100, 100, y - 5.5, y + 5.5, -10, 40), "INTERSECT")
    bevel(sk, 0.8, 2, 30); run.append(set_mat(sk, "ski"))
    # the spindle standing on the ski, and two arms reaching in to the hull
    sp = box("spindle", 40, 44, y - 1.6, y + 1.6, 3, 20); bevel(sp, 0.6, 1, 30); run.append(set_mat(sp, "trim"))
    for zz in (11.0, 18.0):
        a = box("arm", 38.5, 45.5, (16.0 if s_ > 0 else -y), (y if s_ > 0 else -16.0), zz - 1.1, zz + 1.1)
        bevel(a, 0.5, 1, 30); run.append(set_mat(a, "trim"))
runner = finish(join("wheels", run), 30)
print("TRIS body", tris(car), "wheels", tris(runner))
export(OUT, [car, runner])
