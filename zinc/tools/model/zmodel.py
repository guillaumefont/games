"""Zinc board model: a board DESCRIPTION (boards/src/<id>.yaml) compiled into the game's board
spec (boards/<id>.json, read by scripts/board.gd), with the invariants checked on the way.

Guillaume, 2026-12-10, after L'Escalier ("the ramps are cramped, angular"): "build some way to
describe a board model that forces the game to build proper playable boards". A board is
described by its parts (flippers, lanes, orbits, ramps, kickers, targets, holes, gates) and
how they join; the geometry is derived here, never drawn by hand, and a description that
breaks a rule is refused with the reason. Static rules live here; the dynamic ones (shots
makeable from their flippers, no resting places, ball time) are measured in the game by
tests/board_test.gd and tools/shot_map.gd.

    python3 tools/model/zmodel.py boards/src/<id>.yaml          # check + write boards/<id>.json
    python3 tools/model/plan.py boards/src/<id>.yaml out.png    # plan preview with the checks

Units: cm, x right (playfield 0..48, shooter lane 48..52), y up the table. Ball 2.7 cm.
"""
import json, math, os, sys
import yaml

# ------------------------------------------------------------------ physical constants (table.gd)
BALL = 2.7
W = 48.0
L = 128.0
ARC_C = (26.0, 102.0)
ARC_R = 26.0
FLIP_L = (15.2, 15.0)
FLIP_LEN = 7.6
FLIP_R1, FLIP_R2 = 1.25, 0.62
WALL_R = 0.25                 # walls 0.5 cm thick (Guillaume, 2026-12-12: "tighten the rules"; was 0.35)
BUMPER_R = 2.6

# ------------------------------------------------------------------ the rules (invariants)
PLAY = 0.5                    # every lane is at least a ball + this wide (was 1.0 until 2026-12-12)
LANE_MIN = BALL + PLAY        # 3.2
GAP_MIN, GAP_MAX = BALL + 0.3, BALL + 1.3     # flipper tips apart at rest
RAMP_HALF = 1.75              # a ramp's inside half-width (spec ramp_half -> board.gd): 3.5 cm clear (was 2.0)
RAMP_R_MIN = {"plastic": 5.5, "wire": 5.5}    # centre-line turn radius (the ball rides plastic and wire alike; 2026-12-12 Guillaume wanted clear plastic over the 7.5 cm loops)
RAMP_R_WANT = 14.0            # what the builder tries first on every corner
RAMP_CLIMB_MAX = 0.16         # grade on the way up (rise over run)
RAMP_DESCENT_MAX = 0.20       # grade on the way down
RAMP_DROP_MAX = 0.45          # grade over the last DROP_LEN of a return (a wire dropping into its inlane)
DROP_LEN = 14.0
RAMP_STRAIGHT = 4.0           # a straight run behind the mouth (its walls) before the first turn
RAMP_CLEAR = 3.3              # height between a ball's floor and anything over it (ball + 0.6 of structure; was 4.0)
CABINET_UNDER_CLEAR = 1.5      # a ramp leaving the board over the side rail (the rail is cut under it)
LANE_UNDER_CLEAR = 3.0        # Guillaume, 2026-12-12: a lane needs only 3 cm under a ramp (ball 2.7);
                              # the lane's walls are cut down to the ramp's underside where it passes over
FLOOR_PART_H = 3.2            # walls, posts and targets stand this tall; bumpers 2.6
CROSS_ANGLE_MIN = 25.0        # crossing ramps cross, they don't run on top of each other
STACK_MAX = 12.0              # longest run a track may ride over another without saying `over`
MOUTH_CENTRE_CLEAR = 7.0      # no ramp mouth right in front of the flippers (|x - 24| >= 7)
PIN_R = 0.9                    # a bowling pin (Table.PIN_R)
POP_GAP_MIN = LANE_MIN        # between two pop bumpers' skirts
PART_GAP = BALL + 0.15        # between any two floor solids: 0 (joined) or more than a ball


class Refused(Exception):
    pass


# ------------------------------------------------------------------ geometry
def add(a, b): return (a[0] + b[0], a[1] + b[1])
def sub(a, b): return (a[0] - b[0], a[1] - b[1])
def mul(a, k): return (a[0] * k, a[1] * k)
def dot(a, b): return a[0] * b[0] + a[1] * b[1]
def cross(a, b): return a[0] * b[1] - a[1] * b[0]
def length(a): return math.hypot(a[0], a[1])
def dist(a, b): return math.hypot(a[0] - b[0], a[1] - b[1])
def perp(a): return (-a[1], a[0])
def mirror(p): return (W - p[0], p[1])


def norm(a):
    l = length(a)
    return (a[0] / l, a[1] / l) if l > 1e-9 else (0.0, 0.0)


def seg_dist(p, a, b):
    ab = sub(b, a)
    t = max(0.0, min(1.0, dot(sub(p, a), ab) / (dot(ab, ab) + 1e-12)))
    return dist(p, add(a, mul(ab, t)))


def segseg(a, b, c, d):
    """Distance between segments a-b and c-d."""
    r, s = sub(b, a), sub(d, c)
    den = cross(r, s)
    if abs(den) > 1e-12:
        t = cross(sub(c, a), s) / den
        u = cross(sub(c, a), r) / den
        if 0 <= t <= 1 and 0 <= u <= 1:
            return 0.0
    return min(seg_dist(a, c, d), seg_dist(b, c, d), seg_dist(c, a, b), seg_dist(d, a, b))


def offset_line(a, b, d):
    n = perp(norm(sub(b, a)))
    return add(a, mul(n, d)), add(b, mul(n, d))


def intersect(a, b, c, d):
    r, s = sub(b, a), sub(d, c)
    t = cross(sub(c, a), s) / cross(r, s)
    return add(a, mul(r, t))


def cell(v):
    """[x, y] in cm, or a grid cell like "c12" (columns a-h of 6 cm, rows 1-16 of 8 cm): its centre."""
    if isinstance(v, str):
        col = "abcdefgh".index(v[0].lower())
        row = int(v[1:])
        return (col * 6.0 + 3.0, (row - 1) * 8.0 + 4.0)
    return (float(v[0]), float(v[1]))


SQUARE = False                # `table: {corner: square}`: the top right corner squared off (Table.rim)
SHOOTER_TOP = 81.0            # `table: {shooter_top: y}`: where the shooter lane wall stops
CORNER_R = 5.0                # `table: {corner_r: r}`: the square corner's rounding radius


UP = None                     # the second table above the arch (`surface:`): {c: [x, y], r, gap: [x0, x1], exit: y}


def rim_gap(p):
    """How far a point is inside the cabinet: under the big arch, or under the second table's own."""
    if UP and p[1] > L:
        (cx, cy), r = UP["c"], UP["r"]
        return r - dist(p, (cx, cy)) if p[1] > cy else r - abs(p[0] - cx)
    return min(math.hypot(x - p[0], arch_y(x) - p[1]) for x in frange(max(0.0, p[0] - 12), min(52.0, p[0] + 12), 0.25))


def arch_y(x):
    """The cabinet's inside top at x."""
    dx = x - ARC_C[0]
    if SQUARE and dx > 0:
        # Guillaume, 2026-12-12: room for a bumper zone top right ("it cannot be as rounded")
        cx = 52.0 - CORNER_R
        if x <= cx:
            return ARC_C[1] + ARC_R
        cy = ARC_C[1] + ARC_R - CORNER_R
        return cy + math.sqrt(max(0.0, CORNER_R ** 2 - (x - cx) ** 2))
    return ARC_C[1] + math.sqrt(max(0.0, ARC_R ** 2 - dx * dx))


def rounded(pts, r_want, r_min, what, first_straight=0.0, step=1.0):
    """The polyline through pts with every corner replaced by a circular arc: the largest radius
    up to r_want that fits between its neighbours. Refuses a corner that can only take less than
    r_min. Returns (samples, min radius used)."""
    pts = [tuple(p) for p in pts]
    n = len(pts)
    if n < 2:
        raise Refused(f"{what}: needs at least two points")
    turn = [0.0] * n
    for i in range(1, n - 1):
        u, v = norm(sub(pts[i], pts[i - 1])), norm(sub(pts[i + 1], pts[i]))
        turn[i] = math.acos(max(-1.0, min(1.0, dot(u, v))))
        if turn[i] > math.radians(170):
            raise Refused(f"{what}: turns back on itself at {fmt(pts[i])}: give the turn two corners")
    # each segment is shared by its two corners, in proportion to how much each turns
    seglen = [dist(pts[i], pts[i + 1]) for i in range(n - 1)]
    avail = [0.0] * n
    for i in range(1, n - 1):
        def share(j, k_this, k_other, end_need):
            if k_other <= 0:
                return max(0.0, seglen[j] - end_need)
            tt, to = math.tan(turn[k_this] / 2), math.tan(turn[k_other] / 2)
            return seglen[j] * tt / (tt + to + 1e-12)
        before = share(i - 1, i, i - 1 if i - 1 > 0 else -1, first_straight if i - 1 == 0 else 0.0)
        after = share(i, i, i + 1 if i + 1 < n - 1 else -1, 0.0)
        avail[i] = min(before, after)
    out = [pts[0]]
    rmin = math.inf
    for i in range(1, n - 1):
        if turn[i] < 1e-3:
            out.append(pts[i])
            continue
        t_need = r_want * math.tan(turn[i] / 2)
        tl = min(t_need, avail[i])
        r = tl / math.tan(turn[i] / 2)
        if r < r_min - 1e-6:
            raise Refused(f"{what}: the corner at {fmt(pts[i])} turns {math.degrees(turn[i]):.0f} deg but only "
                          f"fits a {r:.1f} cm radius (needs >= {r_min:.0f}): move its neighbours away or soften the turn")
        rmin = min(rmin, r)
        u, v = norm(sub(pts[i], pts[i - 1])), norm(sub(pts[i + 1], pts[i]))
        a = sub(pts[i], mul(u, tl))
        b = add(pts[i], mul(v, tl))
        side = 1.0 if cross(u, v) > 0 else -1.0
        c = add(a, mul(perp(u), r * side))
        a0 = math.atan2(a[1] - c[1], a[0] - c[0])
        sweep = turn[i] * side
        k = max(2, int(abs(sweep) * r / step))
        out.append(a)
        for j in range(1, k):
            ang = a0 + sweep * j / k
            out.append((c[0] + r * math.cos(ang), c[1] + r * math.sin(ang)))
        out.append(b)
    out.append(pts[-1])
    return resample(out, step), rmin


def bezier(pts, arms, what, lead_dir=None, step=1.0):
    """The smooth curve through pts, a cubic Bezier between each pair of points. A point's tangent
    arm (out-arm; the in-arm mirrors it) comes from `arms` (index -> [dx, dy]) or, by default, a
    centripetal Catmull-Rom spline (no loops or cusps, stays close to the points), so an unedited
    curve passes smoothly through every point. lead_dir keeps the first segment straight (a
    ramp's lead behind its mouth). Returns (samples, tightest radius, where, [(point, out-arm)])."""
    pts = [tuple(p) for p in pts]
    n = len(pts)
    if n < 2:
        raise Refused(f"{what}: needs at least two points")
    dt = [max(1e-6, dist(pts[k], pts[k + 1]) ** 0.5) for k in range(n - 1)]
    t_out, t_in = [None] * n, [None] * n
    for i in range(n):
        if i in arms:
            t_out[i] = t_in[i] = tuple(arms[i])
        elif i == 0:
            d = dist(pts[0], pts[1])
            t_out[i] = mul(lead_dir, d / 3) if lead_dir else mul(sub(pts[1], pts[0]), 1 / 3)
        elif i == 1 and lead_dir is not None and n > 2:
            t_out[i] = mul(lead_dir, dist(pts[1], pts[2]) / 3)
            t_in[i] = mul(lead_dir, dist(pts[0], pts[1]) / 3)
        elif i == n - 1:
            t_in[i] = mul(sub(pts[i], pts[i - 1]), 1 / 3)
        else:
            a, b_ = dt[i - 1], dt[i]
            m = add(sub(mul(sub(pts[i], pts[i - 1]), 1 / a), mul(sub(pts[i + 1], pts[i - 1]), 1 / (a + b_))),
                    mul(sub(pts[i + 1], pts[i]), 1 / b_))
            t_out[i] = mul(m, b_ / 3)      # Hermite tangent * the segment's knot interval, / 3
            t_in[i] = mul(m, a / 3)
    if n > 2 and (n - 1) not in arms:
        # a free end: the last piece bends evenly (a natural end, no kink just before it)
        t_in[n - 1] = mul(sub(pts[-1], add(pts[-2], t_out[n - 2])), 0.5)
    if n > 2 and 0 not in arms and lead_dir is None:
        t_out[0] = mul(sub(sub(pts[1], t_in[1]), pts[0]), 0.5)
    for i in range(n):
        t_out[i] = t_out[i] or t_in[i]
        t_in[i] = t_in[i] or t_out[i]
    tan = t_out
    out = [pts[0]]
    rmin, where = math.inf, pts[0]
    for i in range(n - 1):
        p0, p3 = pts[i], pts[i + 1]
        p1, p2 = add(p0, t_out[i]), sub(p3, t_in[i + 1])
        k = max(8, int(dist(p0, p3) * 4))
        for j in range(1, k + 1):
            t = j / k
            u = 1 - t
            q = tuple(u * u * u * p0[c] + 3 * u * u * t * p1[c] + 3 * u * t * t * p2[c] + t * t * t * p3[c] for c in (0, 1))
            out.append(q)
            if i == 0 and lead_dir is not None:
                continue          # the lead is straight
            d1 = tuple(3 * u * u * (p1[c] - p0[c]) + 6 * u * t * (p2[c] - p1[c]) + 3 * t * t * (p3[c] - p2[c]) for c in (0, 1))
            d2 = tuple(6 * u * (p2[c] - 2 * p1[c] + p0[c]) + 6 * t * (p3[c] - 2 * p2[c] + p1[c]) for c in (0, 1))
            cr = abs(d1[0] * d2[1] - d1[1] * d2[0])
            sp = math.hypot(*d1)
            if cr > 1e-9 and sp > 1e-6:
                r = sp ** 3 / cr
                if r < rmin:
                    rmin, where = r, q
    # even spacing along the curve, like the arc paths (the rules count samples as cm)
    even, acc = [out[0]], 0.0
    for i in range(1, len(out)):
        seg = dist(out[i - 1], out[i])
        while acc + seg >= step and seg > 0:
            t = (step - acc) / seg
            q = add(out[i - 1], mul(sub(out[i], out[i - 1]), t))
            even.append(q)
            out[i - 1] = q
            seg = dist(q, out[i])
            acc = 0.0
        acc += seg
    if dist(even[-1], out[-1]) > 1e-6:
        even.append(out[-1])
    return even, rmin, where, [(pts[i], tan[i]) for i in range(n)]


def resample(pts, step):
    out = [pts[0]]
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        d = dist(a, b)
        k = max(1, int(round(d / step)))
        for j in range(1, k + 1):
            out.append(add(a, mul(sub(b, a), j / k)))
    # drop duplicates
    clean = [out[0]]
    for p in out[1:]:
        if dist(p, clean[-1]) > 1e-3:
            clean.append(p)
    return clean


def cumlen(pts):
    c = [0.0]
    for i in range(1, len(pts)):
        c.append(c[-1] + dist(pts[i], pts[i - 1]))
    return c


def min_radius(pts):
    best = math.inf
    for i in range(2, len(pts) - 2):
        a, b, c = pts[i - 2], pts[i], pts[i + 2]
        cr = abs(cross(sub(b, a), sub(c, a)))
        if cr > 1e-9:
            best = min(best, dist(a, b) * dist(b, c) * dist(c, a) / (2 * cr))
    return best


def fmt(p):
    return f"({p[0]:.0f}, {p[1]:.0f}) [{cell_name(p)}]"


def cell_name(p):
    col = "abcdefgh"[max(0, min(7, int(p[0] // 6)))]
    return f"{col}{max(1, min(16, int(p[1] // 8) + 1))}"


# ------------------------------------------------------------------ the board
class Board:
    def __init__(self, desc):
        self.d = desc
        self.spec = {}
        self.checks = []       # (ok, rule, detail)
        self.dives = []        # (point, name) where a diving ball comes down (spec.dive)
        self.floor = []        # floor solids for the pinch check: (kind, name, segments [(a, b)], radius)
        self.tracks = []       # (name, kind, pts [(x, y)], z [..], half width, over [names])
        self.draw = {"lanes": [], "labels": []}
        self.lenient = False   # the editor: record every broken rule instead of stopping at the first
        self.part = None       # the description part being built, e.g. "ramps.A" (for the editor)
        self.where = []        # the part of each check, aligned with checks
        self.shots = []        # (name, flipper tip, mouth): shot lines that must be clear of floor parts
        self.ends = []         # (name, end point, `to`): where a track hands the ball on
        self.ramp_geo = {}     # ramp id -> (centre line, heights), for ramps that join it
        self.track_geo = {}    # track name -> centre line, for ramps that continue it
        self.track_walls = {}  # track name -> [(index in spec rails, index in floor)] of its walls
        self.bez = {}          # part key -> [(point, arm)] for the points a Bezier part's user edits
        self.chains = []       # (name, name, point): two tracks chained there (not a collision)

    def ok(self, cond, rule, detail):
        self.checks.append((bool(cond), rule, detail))
        self.where.append(self.part)
        return cond

    def must(self, cond, rule, detail):
        self.ok(cond, rule, detail)
        if not cond and not self.lenient:
            raise Refused(f"{rule}: {detail}")

    def solid(self, kind, name, pts, r, closed=False):
        segs = [(tuple(pts[i]), tuple(pts[i + 1])) for i in range(len(pts) - 1)]
        if closed:
            segs.append((tuple(pts[-1]), tuple(pts[0])))
        if len(pts) == 1:
            segs = [(tuple(pts[0]), tuple(pts[0]))]
        self.floor.append((kind, name, segs, r))


def compile_board(desc, lenient=False):
    """Build the board. lenient (the editor, tools/editor/): don't stop at the first broken rule,
    record each one against its part and build the rest, so every problem shows at once."""
    global L, ARC_C, SQUARE, SHOOTER_TOP, CORNER_R, UP
    UP = desc.get("surface")
    L = float(desc.get("table", {}).get("length", 128.0))
    ARC_C = (26.0, L - ARC_R)
    # Guillaume, 2026-12-12: "shorten the start ramp" -- the shooter lane wall can stop lower,
    # opening the right column (x 48-52) to the playfield above it (`table: {shooter_top: y}`)
    SHOOTER_TOP = float(desc.get("table", {}).get("shooter_top", ARC_C[1]))
    SQUARE = desc.get("table", {}).get("corner") == "square"
    # Guillaume, 2026-12-12: "round the top right corner instead of cutting it"
    CORNER_R = float(desc.get("table", {}).get("corner_r", 5.0))
    b = Board(desc)
    b.lenient = lenient
    meta = desc["board"]
    b.spec.update({"id": meta["id"], "name": meta["name"], "about": meta.get("about", ""),
                   "pattern": "model", "deflectors": False})
    if L != 128.0:
        b.spec["length"] = L
    tb = desc.get("table", {})
    # Guillaume, 2026-12-12 on ENSEMBLE: "remove the labels from the playing board" and "two
    # plungers, one for each outlane", recessed behind a flap
    if tb.get("labels", True) is False:
        b.spec["labels"] = False
    if tb.get("pins_as_walls"):
        b.spec["pins_as_walls"] = True   # posts on wall ends as thick as the wall (board.gd)
    if tb.get("frame", True) is False:
        b.spec["frame"] = False   # Guillaume: "remove the board frame" (drawing only, the walls stay)
    if tb.get("mouth_plastics", True) is False:
        b.spec["mouth_plastics"] = False   # Guillaume: "remove the green doors at the entrance of each ramp"
    if desc.get("decor"):
        # the board's own decoration (Guillaume, 2026-12-15: the awning belongs to the board, not
        # the game): looks only, drawn by Stage._decor
        b.spec["decor"] = desc["decor"]
    if tb.get("ramps_outside"):
        b.spec["ramps_outside"] = True   # tests/board_test.gd lets a ball riding a ramp pass outside
    b.spec["wall_r"] = WALL_R          # the game draws and collides walls at this radius
    b.spec["ramp_half"] = RAMP_HALF
    if int(tb.get("kickbacks", 1)) != 1:
        b.spec["kickbacks"] = int(tb["kickbacks"])
    if SQUARE:
        b.spec["corner"] = "square"
        if CORNER_R != 5.0:
            b.spec["corner_r"] = CORNER_R

    def part(name, fn, *args):
        b.part = name
        try:
            fn(b, *args)
        except Refused as e:
            if not lenient:
                raise
            b.checks.append((False, "Refused", str(e)))
            b.where.append(name)
        except Exception as e:      # a half-drawn part in the editor
            if not lenient:
                raise
            b.checks.append((False, "Can't build", f"{type(e).__name__}: {e}"))
            b.where.append(name)
        b.part = None

    part("bottom", _bottom, desc.get("bottom", {}))
    for side, o in desc.get("orbits", {}).items():
        part(f"orbits.{side}", _orbit, side, o)
    if "upper" in desc:
        ups = desc["upper"] if isinstance(desc["upper"], list) else [desc["upper"]]
        for k, u in enumerate(ups):
            part(f"upper.{k}", _upper, u, k)
    for name, t in desc.get("tracks", {}).items():
        part(f"tracks.{name}", _track, name, t)
    ramps = desc.get("ramps", {})
    def needs(k):      # the ramps this one is built from: the one it joins, the one it continues
        r = ramps[k]
        out = [str(r["exit"]["join"])] if isinstance(r.get("exit"), dict) else []
        if str(r.get("from", "")).startswith("ramp "):
            out.append(str(r["from"]).split()[1])
        return [n for n in out if n in ramps]
    order = [k for k in ramps if not needs(k)]
    for _ in range(len(ramps)):      # a ramp comes after those it is built from
        for k in ramps:
            if k not in order and all(n in order for n in needs(k)):
                order.append(k)
    order += [k for k in ramps if k not in order]
    b.ramp_ids = order
    for i, rid in enumerate(order):
        part(f"ramps.{rid}", _ramp, rid, ramps[rid], i)
    for sr in b.spec.get("ramps", []):
        if "branch_ids" in sr:
            ids = sr.pop("branch_ids")
            bad = [x for x in ids if x not in order]
            b.must(not bad, f"Ramp {sr['name']} branches", f"onto ramps {', '.join(ids)}" if not bad else f"names {', '.join(bad)}, not on the board")
            sr["branch"] = [order.index(x) for x in ids if x in order]
    for name, f in desc.get("flaps", {}).items():
        part(f"flaps.{name}", _flap, name, f)
    part("pops", _pops, desc.get("pops", []))
    if "surface" in desc:
        part("surface", _surface, desc["surface"])
    if "palm" in desc:
        part("palm", _palm, desc["palm"])
    if "pins" in desc:
        part("pins", _pins, desc["pins"])
    if "holes" in desc:
        part("holes", _holes, desc["holes"])
    if "duck" in desc:
        part("duck", _duck, desc["duck"])
    if "moles" in desc:
        part("moles", _moles, desc["moles"])
    if "sheep" in desc:
        part("sheep", _sheep, desc["sheep"])
    if "cat" in desc:
        part("cat", _cat, desc["cat"])
    if "puff" in desc:
        part("puff", _puff, desc["puff"])
    if "ants" in desc:
        part("ants", _ants, desc["ants"])
    if "clock" in desc:
        part("clock", _clock, desc["clock"])
    if "dive" in desc:
        part("dive", _dive, desc["dive"])
    if "roo" in desc:
        part("roo", _roo, desc["roo"])
    if "whale" in desc:
        part("whale", _whale, desc["whale"])
    if "dam" in desc:
        part("dam", _dam, desc["dam"])
    if "vine" in desc:
        part("vine", _vine, desc["vine"])
    if "web" in desc:
        part("web", _web, desc["web"])
    if "belt" in desc:
        part("belt", _belt, desc["belt"])
    if "zip" in desc:
        b.must(bool(desc.get("banks")), "Zip", "a row of falling targets to close it")
        part("zip", _zip, desc["zip"])
    if "mill" in desc:
        part("mill", _mill, desc["mill"])
    if "captive" in desc:
        part("captive", _captive, desc["captive"])
    if "lanes" in desc:
        part("lanes", _top_lanes, desc["lanes"])
    for name, rl in desc.get("rails", {}).items():
        part(f"rails.{name}", _rail, name, rl)
    if "bank" in desc:
        part("bank", _bank, desc["bank"])
    # Guillaume, 2026-12-13: drop target rows in several places (`banks:` list)
    for i, bk in enumerate(desc.get("banks", [])):
        part(f"banks.{i}", _bank, bk)
    for name, t in desc.get("standups", {}).items():
        part(f"standups.{name}", _standup, name, t)
    for name, bl in desc.get("blocks", {}).items():
        part(f"blocks.{name}", _block, name, bl)
    for name, cu in desc.get("cutouts", {}).items():
        part(f"cutouts.{name}", _cutout, name, cu)
    for name, g in desc.get("gates", {}).items():
        part(f"gates.{name}", _gate, name, g)
    for name, t in desc.get("standup_banks", {}).items():
        part(f"standup_banks.{name}", _standup_bank, name, t)
    if "scoop" in desc:
        part("scoop", _scoop, desc["scoop"])
    if "lock" in desc:
        part("lock", _lock, desc["lock"])
    for k in ("arrows", "paint"):
        if k in desc:
            b.spec[k] = list(desc[k])
    # described sensors join the ones the parts made (a track's lane switch), e.g. a skill shot
    b.spec.setdefault("sensors", []).extend(desc.get("sensors", []))
    if not b.spec["sensors"]:
        del b.spec["sensors"]
    if "small_loop" in desc:
        part("small_loop", _small_loop, desc["small_loop"])
    if "disc" in desc:
        part("disc", _disc, desc["disc"])
    for i, sp in enumerate(desc.get("spinners", [])):
        part(f"spinners.{i}", _spinner, sp)
    for dg in desc.get("digital", []):
        part("digital", _digital, dg)
    # (ramp mouths already get an arrow insert in the game)
    for name, t in desc.get("tracks", {}).items():
        if t.get("share"):
            part(f"tracks.{name}.share", _share, name, t)
    part("crossings", _crossings)
    part("pinches", _pinches)
    part("shots", _shot_lines)
    part("ends", _ends)
    # a point given twice makes a wall of no length, which would break the ball's maths (sim.gd)
    b.spec["rails"] = [r[:1] + [q for p, q in zip(r, r[1:]) if dist(p, q) > 1e-6]
                       for r in b.spec.get("rails", [])]
    b.spec.setdefault("ramps", [])   # a board may have none (LE XYLOPHONE); the game and the tests read the list
    return b


# ------------------------------------------------------------------ bottom: flippers, lanes, slings
def _bottom(b, d):
    """The lower third. By default it is derived from the lane widths and Le Zinc's flipper; every
    piece can be given instead (the editor's handles): `flipper` {pivot, length, rest, up} (the
    left one; the right mirrors), `guide` [lane separator top, guide corner, guide end],
    `sling` [3 corners], `corner` [the outer corner guide down to the drain], `inlane_wall`
    [top, bottom]. The rules are measured on the geometry either way."""
    wo = float(d.get("outlane", 4.0))
    wi = float(d.get("inlane", 4.0))
    top = float(d.get("top", 34.0))
    fl = d.get("flipper", {})
    piv = cell(fl["pivot"]) if "pivot" in fl else FLIP_L
    fln = float(fl.get("length", FLIP_LEN))
    frest, fup = float(fl.get("rest", -30.0)), float(fl.get("up", 30.0))
    b.must(5.5 <= fln <= 9.0, "Flipper length", f"{fln:.1f} cm (5.5-9)")
    b.must(-40.0 <= frest <= -10.0 and 20.0 <= fup <= 42.0, "Flipper stroke",
           f"rests at {frest:.0f} deg, flips to {fup:.0f} deg (rest -40 to -10, up 20 to 42)")
    tip = add(piv, mul((math.cos(math.radians(frest)), math.sin(math.radians(frest))), fln))
    gap = (W - tip[0]) - tip[0] - 2 * FLIP_R2
    b.must(GAP_MIN <= gap <= GAP_MAX, "Flipper gap", f"tips {gap:.1f} cm apart at rest ({GAP_MIN:.1f}-{GAP_MAX:.1f})")
    b.flipper = (piv, fln, frest, fup)
    up_tip = add(piv, mul((math.cos(math.radians(fup)), math.sin(math.radians(fup))), fln))
    b.tips = {"L": up_tip, "R": mirror(up_tip)}     # where the main flippers shoot from (raised tip)
    xs = wo + WALL_R
    xi = xs + WALL_R + wi + WALL_R
    if "guide" in d:
        sep, guide_a, guide_b = [cell(p) for p in d["guide"]]
    elif d.get("align"):
        # the inlane guide continues the flipper's top edge at rest (Guillaume, 2026-12-12: "I want
        # the flippers aligned with the inlane"): tangent to the flipper's base, at its rest angle
        # the flipper tapers, so its top edge runs below its centre line: align the guide with that edge
        ge = math.radians(frest) - math.asin((FLIP_R1 - FLIP_R2) / fln)
        dv = (math.cos(ge), math.sin(ge))
        nv = (-dv[1], dv[0])
        # the ball rolls on the guide's TOP face, so that face (centre line + WALL_R) is flush with
        # the flipper's top edge; the guide stops where its rounded end meets the flipper's base
        foot = add(piv, mul(nv, FLIP_R1 - WALL_R))
        back = math.sqrt((FLIP_R1 + WALL_R) ** 2 - (FLIP_R1 - WALL_R) ** 2) + 0.05
        guide_b = add(foot, mul(dv, -back))
        guide_a = add(guide_b, mul(dv, (xs - guide_b[0]) / dv[0]))
        sep = (xs, top)
    else:
        sep, guide_a, guide_b = (xs, top), (xs, 20.0), (piv[0] - 0.2, piv[1] + FLIP_R1 + 0.05)
    if "inlane_wall" in d:
        iw = [cell(p) for p in d["inlane_wall"]]
    elif d.get("inlane_stub") is False:
        # no wall above the sling (Guillaume, 2026-12-12: balls back from the bumper lane hit it)
        iw = [(xi, top - 3.0), (xi, top - 3.1)]
    else:
        iw = [(xi, top), (xi, top - 3.0)]
    ga, gb = offset_line(guide_a, guide_b, wi + 2 * WALL_R)
    corner_in = intersect((xi, top), (xi, 0), ga, gb)
    end_in = add(gb, mul(norm(sub(ga, gb)), 2.4))
    if "sling" in d:
        sl = [cell(p) for p in d["sling"]]
    else:
        isl = [(xi, top - 3.0), corner_in, end_in]
        c = mul(add(add(isl[0], isl[1]), isl[2]), 1 / 3)
        sl = [add(p, mul(norm(sub(c, p)), 0.6)) for p in isl]
    kick_gate = [cell(p) for p in d["kick_gate"]] if isinstance(d.get("kick_gate"), list) else None
    if "corner" in d:
        corner = [cell(p) for p in d["corner"]]
    elif d.get("outlane_bottom") == "parallel":
        # Guillaume, 2026-12-12: the outlane one ball wide all the way down: its bottom guide runs
        # parallel to the inlane guide, then rounds under the flipper pivot (one ball clear) to the drain
        u = norm(sub(guide_b, guide_a))
        dn = (u[1], -u[0])
        off = LANE_MIN + 2 * WALL_R + 0.05
        p0 = add(guide_a, mul(dn, off))
        at = lambda x: add(p0, mul(u, (x - p0[0]) / u[0]))
        # Guillaume, 2026-12-12: "straighten the outlane bottom": one straight guide from the
        # outlane's foot, tangent to one ball's clearance under the flipper pivot, to the drain
        rr = FLIP_R1 + WALL_R + LANE_MIN + 0.15
        q0 = at(0.0)
        v = sub(piv, q0)
        dd = length(v)
        ang = math.atan2(v[1], v[0]) - math.asin(rr / dd)        # the tangent passing under the pivot
        su = (math.cos(ang), math.sin(ang))
        line = lambda x: add(q0, mul(su, (x - q0[0]) / su[0]))
        drain = line(piv[0] + 2.0)
        mid = []
        if d.get("kick_gate") == "auto":
            # the kickback's gate: the stretch of the bottom guide across the outlane's foot
            kick_gate = [line(1.4), line(xs - WALL_R - 0.2)]
            mid = kick_gate
        corner = [(0.0, max(22.0, q0[1] + 0.1)), q0] + mid + [drain, (drain[0], 5.5)]
        corner = [(round(p[0], 2), round(p[1], 2)) for p in corner]
        if kick_gate:
            kick_gate = [(round(p[0], 2), round(p[1], 2)) for p in kick_gate]
    else:
        oa, ob = offset_line(guide_a, guide_b, -(wo + 2 * WALL_R))
        corner_out = intersect((0, 30), (0, 0), oa, ob)
        under = (piv[0] - 3.0, piv[1] - (FLIP_R1 + BALL + PLAY + WALL_R + 0.6))
        drain = (piv[0] + 2.0, under[1] - 1.6)
        corner = [(0.0, 22.0), corner_out, under, drain, (drain[0], 5.5)]
    # lane widths, measured: the outlane between the cabinet and the separator, the inlane
    # between the separator and the island (its wall and the sling's outer edge)
    out_clear = min(sep[0], guide_a[0]) - WALL_R
    b.must(out_clear >= LANE_MIN, "Outlane width", f"{out_clear:.1f} cm clear (needs >= {LANE_MIN:.1f})")
    in_clear = min(segseg(sep, guide_a, iw[0], iw[1]) - 2 * WALL_R, segseg(sep, guide_a, sl[0], sl[1]) - WALL_R - 0.55)
    b.must(in_clear >= LANE_MIN, "Inlane width", f"{in_clear:.1f} cm clear (needs >= {LANE_MIN:.1f})")
    face = dist(sl[0], sl[2])
    ang = math.degrees(math.atan2(abs(sl[2][1] - sl[0][1]), abs(sl[2][0] - sl[0][0])))
    b.must(dist(sl[1], sl[2]) >= 4.0, "Sling body", f"{dist(sl[1], sl[2]):.1f} cm at the base (>= 4)")
    b.must(face >= 7.0, "Sling face", f"{face:.1f} cm (>= 7)")
    b.must(55 <= ang <= 72, "Sling angle", f"{ang:.0f} deg from horizontal (55-72)")
    feed = dist(guide_b, piv) - FLIP_R1
    b.must(feed < 1.0, "Inlane feeds its flipper", f"guide ends {max(0.0, feed):.1f} cm from the flipper base (< 1)")
    clear = min(seg_dist(piv, corner[i], corner[i + 1]) for i in range(1, len(corner) - 1)) - WALL_R - FLIP_R1
    b.must(clear >= LANE_MIN, "Outlane reaches the drain", f"{clear:.1f} cm under the flipper pivot")
    b.spec["lower"] = {"sep_top": list(sep), "guide_a": list(guide_a), "guide_b": list(guide_b),
                       "sling": [list(p) for p in sl], "corner": [list(p) for p in corner],
                       "walls": [[list(p) for p in iw]]}
    if kick_gate:
        # the kickback sits in an inset under the outlane's bottom guide, behind a gate on it
        b.spec["lower"]["kick_gate"] = [list(p) for p in kick_gate]
    if fl:
        b.spec["lower"]["flipper"] = {"pivot": list(piv), "len": fln, "rest": frest, "up": fup}
    b.lower = b.spec["lower"]
    b.inlane_x = (sep[0] + iw[0][0]) / 2          # centre of the left inlane
    b.inlane_top = min(sep[1], iw[0][1])
    for m in (lambda p: p, mirror):
        b.solid("wall", "inlane guide", [m(sep), m(guide_a), m(guide_b)], WALL_R)
        b.solid("wall", "corner", [m(p) for p in corner], WALL_R)
        b.solid("sling", "sling", [m(p) for p in sl], 0.55, closed=True)
        b.solid("wall", "inlane wall", [m(p) for p in iw], WALL_R)
    b.solid("wall", "cabinet", [(0, 22), (0, ARC_C[1])], 0.0)
    b.solid("wall", "cabinet", [(W, 22), (W, SHOOTER_TOP)], 0.0)
    if SHOOTER_TOP < ARC_C[1]:
        b.spec["shooter_top"] = SHOOTER_TOP


# ------------------------------------------------------------------ orbits
def _orbit(b, side, o):
    left = side == "left"
    gx = float(o["guide"])
    clear = (gx - WALL_R) if left else (W - gx - WALL_R)
    b.must(clear >= LANE_MIN, f"Orbit {side} width", f"{clear:.1f} cm clear (needs >= {LANE_MIN:.1f})")
    y0, y1 = float(o["from"]), float(o["to"])
    b.spec.setdefault("orbits", []).append({"side": side, "guide_x": gx, "y0": y0, "y1": y1,
                                             "gate": o.get("gate", True), "name": o.get("name", "")})
    b.solid("wall", f"orbit {side} guide", [(gx, y0), (gx, y1)], WALL_R)
    b.solid("post", f"orbit {side} post", [(gx, y0)], 0.6)
    outer = 0.0 if left else W
    b.tracks.append((f"orbit {side}", "floor", [((outer + gx) / 2, y) for y in frange(y0, y1, 1.0)],
                     None, clear / 2, []))
    b.draw["lanes"].append(([(outer, y0), (gx, y0), (gx, y1), (outer, y1)], "orbit", o.get("name", f"orbit")))


def frange(a, b, s):
    n = max(1, int(abs(b - a) / s))
    return [a + (b - a) * i / n for i in range(n + 1)]


# ------------------------------------------------------------------ upper flipper
def _upper(b, u, k=0):
    """An upper flipper. The first is the board's `upper` (flippers[2]); more go in `flippers`."""
    piv = cell(u["pivot"])
    right = u.get("side", "left") == "right"
    ln = float(u.get("length", 6.0))
    rest, up = float(u.get("rest", -30)), float(u.get("up", 28))
    fl = {"pivot": list(piv), "right": right, "len": ln, "rest": rest, "up": up}
    if "speed" in u:
        # Guillaume, 2026-12-13: the U flipper "is very close, the shot should be powerful": a short
        # flipper swings faster (rad/s; the main flippers swing at 48)
        fl["speed"] = float(u["speed"])
    if k == 0:
        b.spec["upper"] = fl
    else:
        b.spec.setdefault("flippers", []).append(fl)
    name = u.get("name", "upper flipper" if k == 0 else f"upper flipper {k + 1}")
    # the flipper sweeps a fan: nothing solid may sit in it
    sweep = []
    for a in frange(rest, up, 4.0):
        ar = math.radians(a)
        d = (math.cos(ar) * (-1 if right else 1), math.sin(ar))
        sweep.append(add(piv, mul(d, ln)))
    if k == 0:
        b.upper_sweep = (piv, sweep, ln)
    b.sweeps = getattr(b, "sweeps", []) + [(piv, sweep, ln)]
    b.solid("flipper", name, [piv] + sweep, FLIP_R2)
    b.solid("flipper", name + " pivot", [piv], FLIP_R1)
    if "feed" in u:
        # a lane down onto the flipper's base, like an inlane: the guide ends on the pivot
        f = u["feed"]
        pts = [cell(p) for p in f["guide"]]
        b.spec.setdefault("rails", []).append([list(p) for p in pts])
        b.solid("wall", "upper feed guide", pts, WALL_R)
        if "inner" in f:
            pin = [cell(p) for p in f["inner"]]
            b.spec["rails"].append([list(p) for p in pin])
            b.solid("wall", "upper feed inner", pin, WALL_R)
            w = min(seg_dist(p, pts[i], pts[i + 1]) for p in pin[:-1] for i in range(len(pts) - 1)) - 2 * WALL_R
            b.must(w >= LANE_MIN, "Upper flipper feed width", f"{w:.1f} cm clear (needs >= {LANE_MIN:.1f})")
        end = pts[-1]
        gapf = dist(end, piv) - FLIP_R1
        b.must(gapf < 0.8, "Feed ends on the upper flipper", f"{gapf:.1f} cm from its base")


# ------------------------------------------------------------------ ramps

S_TURN_MIN = 4.0   # degrees: a bend smaller than this on a climb is a wiggle, not an S


def s_turns(path):
    """Runs of same-direction turning along a path: [(signed degrees, where the run is), ...]."""
    runs = []
    for k in range(1, len(path) - 1):
        a_ = sub(path[k], path[k - 1]); c = sub(path[k + 1], path[k])
        if math.hypot(*a_) < 1e-6 or math.hypot(*c) < 1e-6:
            continue
        t = math.degrees(math.atan2(a_[0] * c[1] - a_[1] * c[0], a_[0] * c[0] + a_[1] * c[1]))
        if abs(t) < 0.05:
            continue
        if runs and (runs[-1][0] > 0) == (t > 0):
            runs[-1] = (runs[-1][0] + t, runs[-1][1])
        else:
            runs.append((t, path[k]))
    return runs

def _ramp(b, rid, r, i):
    kind = r.get("kind", "plastic")          # plastic | wire | plastic>wire (plastic, then a wireform)
    rmin = RAMP_R_MIN["plastic" if kind == "plastic" else "wire"]
    mouth = cell(r["mouth"])
    feeder = r["from"]                        # L, R, U (U2...): the flipper that makes it; or "track X"
    chained = str(feeder).startswith(("track ", "ramp "))
    # Guillaume, 2026-12-16 (board 3): rails leave a block. A ramp `from: block` starts up in the air
    # inside it (no mouth on the floor): another ramp's `branch` hands it the ball
    fed = feeder == "block"
    if fed:
        if "dir" not in r:
            raise Refused(f"Ramp {rid}: a rail out of a block needs `dir`, the way it leaves")
        tip = sub(mouth, mul(norm(cell(r["dir"])), 20.0))
    elif chained:
        # chained: the ramp continues a floor lane (or where another ramp sets its ball down),
        # its mouth on that end, facing along it
        src = feeder.split()[1]
        lane = b.track_geo.get(src) if feeder.startswith("track ") else (b.ramp_geo.get(src) or [None])[0]
        if lane is None:
            raise Refused(f"Ramp {rid}: continues {feeder}, which isn't on the board")
        d = norm(sub(lane[-1], lane[max(0, len(lane) - 6)]))
        gapm = dist(mouth, lane[-1])
        b.must(gapm <= 6.0, f"Ramp {rid} continues {feeder}", f"mouth {gapm:.1f} cm from the lane's end (<= 6)")
        tip = sub(mouth, mul(d, 20.0))
        b.chains.append((f"ramp {rid}", feeder, mouth))
    elif feeder == "plunger":
        # Guillaume, 2026-12-12: the launch rides a straight ramp up from the shooter lane
        tip = (mouth[0], mouth[1] - 20.0)
        b.plunger_ramps = getattr(b, "plunger_ramps", set()) | {f"ramp {rid}"}
    else:
        tip = _tip(b, feeder)
    face = norm(sub(mouth, tip))                # the mouth faces the flipper that shoots it...
    dirv = norm(cell(r["dir"])) if "dir" in r else face
    off = math.degrees(math.acos(max(-1.0, min(1.0, dot(dirv, face)))))
    b.must(off <= 25.0, f"Ramp {rid} faces its flipper", f"mouth turned {off:.0f} deg from {feeder}'s line (max 25)")
    # Guillaume, 2026-12-12: a mouth can be a shot for a second flipper too (`also_from: [R]`):
    # it must face that flipper's line as well (both within 25 deg of the mouth's direction)
    extra_tips = []
    for f2 in r.get("also_from", []) or []:
        t2 = _tip(b, str(f2))
        off2 = math.degrees(math.acos(max(-1.0, min(1.0, dot(dirv, norm(sub(mouth, t2)))))))
        b.must(off2 <= 25.0, f"Ramp {rid} faces flipper {f2} too", f"mouth turned {off2:.0f} deg from {f2}'s line (max 25)")
        extra_tips.append((str(f2), t2))
    if feeder in ("L", "R") or any(f2 in ("L", "R") for f2, _ in extra_tips):
        b.must(abs(mouth[0] - W / 2) >= MOUTH_CENTRE_CLEAR, f"Ramp {rid} mouth",
               f"x {mouth[0]:.0f}: not right in front of the flippers (|x - 24| >= {MOUTH_CENTRE_CLEAR:.0f})")
    lead = float(r.get("lead", RAMP_STRAIGHT if chained or fed else RAMP_STRAIGHT + 8.0))
    pts = [mouth, add(mouth, mul(dirv, lead))] + [cell(p) for p in r["via"]]
    ex = r["exit"]
    exit_kind = "inlane" if isinstance(ex, str) and ex.startswith("inlane") else "point"
    join = None
    if isinstance(ex, dict) and "join" in ex:
        # chained: the ramp merges into another ramp mid-air and rides it from there
        exit_kind = "join"
        tgt = str(ex["join"])
        if tgt not in b.ramp_geo:
            raise Refused(f"Ramp {rid}: joins ramp {tgt}, which isn't on the board")
        tpath, tz = b.ramp_geo[tgt]
        tcum = cumlen(tpath)
        at = cell(ex["at"]) if "at" in ex else pts[-1]
        j = min(range(len(tpath)), key=lambda k: dist(tpath[k], at))
        b.must(15.0 <= tcum[j] <= tcum[-1] - 10.0, f"Ramp {rid} joins ramp {tgt}",
               f"merges {tcum[j]:.0f} cm along it: past its mouth and 10+ cm before its end")
        j = max(2, min(len(tpath) - 3, j))
        tng = norm(sub(tpath[j + 2], tpath[j - 2]))
        # a Y merge: come in from the side it arrives from, about 20 degrees off the other's line
        side = 1.0 if cross(tng, sub(pts[-1], tpath[j])) > 0 else -1.0
        pts += [add(sub(tpath[j], mul(tng, 10.0)), mul(perp(tng), side * 3.6)), tpath[j]]
        join = (tgt, j, tpath, tz)
        b.chains.append((f"ramp {rid}", f"ramp {tgt}", tpath[j]))
    elif exit_kind == "inlane":
        x = b.inlane_x if ex.endswith("L") else W - b.inlane_x
        end_y = b.inlane_top - 4.0
        pts += [(x, b.inlane_top + 16.0), (x, end_y)]
    elif exit_kind == "point":
        pts += [cell(p) for p in ex]
    if r.get("curve") == "bezier":
        # Bezier: the user's points are on the curve; arms (one per via / exit point) bend it
        arms = {2 + k: cell(a_) for k, a_ in enumerate(r.get("arms", [])) if a_ is not None and 2 + k < len(pts)}
        bpts = list(pts)
        if exit_kind == "inlane":
            # the drop into the inlane keeps its straight line
            d = norm(sub(pts[-1], pts[-2]))
            for k in (len(pts) - 2, len(pts) - 1):
                arms[k] = mul(d, dist(pts[-1], pts[-2]) / 3)
        elif exit_kind == "join":
            # a Bezier merges in one sweep: arrive along the other ramp's line (no approach point)
            bpts = pts[:-2] + [pts[-1]]
            d = norm(sub(join[2][join[1] + 2], join[2][join[1] - 2]))
            arms[len(bpts) - 1] = mul(d, dist(bpts[-1], bpts[-2]) / 1.5)
        # no corner to round: the mouth's arm (along its line, the lead long) gives the straight entry
        bpts = bpts[:1] + bpts[2:]
        arms = {k - 1: v for k, v in arms.items()}
        arms[0] = mul(dirv, min(lead, dist(bpts[0], bpts[1]) * 0.6))
        path, rmin_used, tight, ctl = bezier(bpts, arms, f"Ramp {rid}")
        ctl = [None] + ctl
        b.bez[f"ramps.{rid}"] = ctl[2:]
        b.must(rmin_used >= rmin - 0.05, f"Ramp {rid} curves",
               f"tightest turn only fits a {rmin_used:.1f} cm radius at {fmt(tight)} (needs >= {rmin:.0f}): shorten its arms or move the points apart")
        b.ok(True, f"Ramp {rid} curves", f"tightest turn {min(rmin_used, 99):.1f} cm radius (needs >= {rmin:.0f})")
    else:
        path, rmin_used = rounded(pts, float(r.get("r", RAMP_R_WANT)), rmin, f"Ramp {rid}", min(RAMP_STRAIGHT, lead - 2.0))
        b.ok(True, f"Ramp {rid} curves", f"every turn >= {rmin_used:.1f} cm radius (needs >= {rmin:.0f}): no corners")
    if kind == "plastic>wire":
        # the plastic part (wide, solid) needs the plastic radius; the wireform after it the wire one
        cum0 = cumlen(path)
        cut = float(r.get("plastic_to", 0.45)) * cum0[-1]
        part = [p for p, s_ in zip(path, cum0) if s_ <= cut]
        rp = min_radius(part)
        b.must(rp >= RAMP_R_MIN["plastic"] - 0.3, f"Ramp {rid} plastic part",
               f"plastic for {cut:.0f} cm, turning at >= {min(rp, 99):.1f} cm (needs >= {RAMP_R_MIN['plastic']:.0f}), then a wireform")
    # height: climb at a set grade to the peak, hold, come down; a return drops steeply at the end
    cum = cumlen(path)
    total = cum[-1]
    peak = float(r.get("peak", 6.5))
    climb = float(r.get("climb", 0.13))
    desc = float(r.get("descent", 0.12))
    drop = float(r.get("drop", 0.40))
    # Guillaume, 2026-12-12: "the rails should be above, and the ball should drop from the rail right in
    # the inlane": `end_height` keeps the end of the wire up there; the ball falls off it onto the floor
    end_h = float(r.get("end_height", 0.0))
    # Guillaume, 2026-12-12: "ramp 3's left entrance should be a right flipper target": a two-way ramp
    # (`back_from: R`) whose far end is an entrance too, so it sits on the floor and climbs at the same grade
    back = r.get("back_from")
    if back:
        end_h = 0.0
        desc = drop = climb
    z = []
    for s in cum:
        up = climb * s
        tail = total - s
        down = end_h + drop * tail
        if tail > DROP_LEN:
            down = end_h + drop * DROP_LEN + desc * (tail - DROP_LEN)
        z.append(max(0.0, min(peak, up, down)))
    if "zprof" in r:
        # an explicit height profile, [[s, z]...] along the ramp (s < 0 or "end": from its far end);
        # a rail out of a block starts high and is shaped where it passes over another (board 3's X)
        zp = [(total if a_ == "end" else (total + float(a_) if float(a_) < 0 else float(a_)), float(z_)) for a_, z_ in r["zprof"]]
        z = []
        for s_ in cum:
            for (s0, z0), (s1, z1) in zip(zp, zp[1:]):
                if s0 <= s_ <= s1:
                    z.append(z0 + (z1 - z0) * (s_ - s0) / max(1e-9, s1 - s0))
                    break
            else:
                z.append(zp[0][1] if s_ < zp[0][0] else zp[-1][1])
        peak = max(z)
    own = len(path)
    if join:
        # up to the other ramp's height where they meet, then its path and heights
        tgt, j, tpath, tz = join
        zj = tz[j]
        pk = max(peak, zj)
        if fed and "zprof" in r:
            # Guillaume, 2026-12-20 (ENSEMBLE): a chute out of the top of La Cafetiere's tube runs
            # down onto ramp 2's rail: from its start height straight down to the rail's
            z0 = z[0]
            b.must(z0 >= zj + 1.0, f"Ramp {rid} joins ramp {tgt}",
                   f"starts {z0:.1f} cm up, {'above' if z0 >= zj + 1.0 else 'not above'} ramp {tgt}'s {zj:.1f} cm: it must roll down onto it")
            z = [z0 + (zj - z0) * s_ / max(1e-9, total) for s_ in cum]
        else:
            z = [max(0.0, min(pk, climb * s_, zj + desc * (total - s_))) for s_ in cum]
            b.must(climb * total >= zj - 0.05, f"Ramp {rid} joins ramp {tgt}",
                   (f"climbs {climb * total:.1f} cm by the merge, enough for ramp {tgt}'s {zj:.1f} cm" if climb * total >= zj - 0.05 else
                    f"climbs {climb * total:.1f} of the {zj:.1f} cm it meets ramp {tgt} at: start further back or climb steeper"))
        b.ok(True, f"Ramp {rid} joins ramp {tgt}", f"meets it {zj:.1f} cm up, along its line, and rides it from there")
        path = path + list(tpath[j + 1:])
        z = z + list(tz[j + 1:])
        cum = cumlen(path)
        total_own, total = total, cum[-1]
    else:
        b.must(max(z) >= peak - 0.05, f"Ramp {rid} height",
               f"reaches {max(z):.1f} of {peak:.1f} cm: too short for its climb and descent")
    gr = max((z[k + 1] - z[k]) / max(1e-6, cum[k + 1] - cum[k]) for k in range(len(z) - 1))
    gd = max((z[k] - z[k + 1]) / max(1e-6, cum[k + 1] - cum[k]) for k in range(len(z) - 1))
    b.must(gr <= RAMP_CLIMB_MAX + 1e-6, f"Ramp {rid} climb", f"{gr * 100:.0f}% (max {RAMP_CLIMB_MAX * 100:.0f}%)")
    b.must(gd <= RAMP_DROP_MAX + 1e-6, f"Ramp {rid} descent", f"{gd * 100:.0f}% (max {RAMP_DROP_MAX * 100:.0f}% at the drop)")
    b.ok(True, f"Ramp {rid} profile", f"{total:.0f} cm long, climbs {climb * 100:.0f}% to {peak:.1f} cm, "
         f"drops {drop * 100:.0f}% into {ex if isinstance(ex, str) else ('ramp ' + join[0]) if join else 'its exit'}")
    if r.get("loop"):
        # a ramp that crosses over itself: where its two passes overlap they must clear each other
        worst = None
        for i in range(len(path)):
            for j in range(i + 1, len(path)):
                if cum[j] - cum[i] > 8.0 and dist(path[i], path[j]) < 2 * float(r.get("inner_half", RAMP_HALF)):
                    dz = abs(z[i] - z[j])
                    if worst is None or dz < worst[0]:
                        worst = (dz, path[i])
        b.must(worst is not None and worst[0] >= RAMP_CLEAR - 0.05, f"Ramp {rid} crosses itself",
               f"{worst[0]:.1f} cm between its two passes at {fmt(worst[1])} (needs >= {RAMP_CLEAR:.1f})"
               if worst else "a `loop` ramp that never crosses itself: drop `loop`")
    # Guillaume, 2026-12-12: "avoid S-shape curves when ramps go up, because you lose the momentum":
    # while the ramp climbs (mouth to peak) it may turn one way only
    if not r.get("from") in ("plunger", "block"):
        # "the way up": from the mouth to the highest point of the ramp on the board (the top of its loop),
        # not just to the height peak -- Guillaume saw an S after the ramp had reached its height
        top = max(range(len(path)), key=lambda k: path[k][1])
        runs = s_turns(path[:top + 1])
        bends = [(a_, p) for a_, p in runs if abs(a_) >= S_TURN_MIN]
        flips = [bends[k + 1] for k in range(len(bends) - 1) if (bends[k][0] > 0) != (bends[k + 1][0] > 0)]
        if flips and r.get("loop"):
            # Guillaume, 2026-12-13 (ENSEMBLE ramp 3): "from the left entrance go up, loop left, then back
            # right into the other entrance". A loop that crosses over itself turns both ways from one of
            # the ends; he accepted it from the side that is at full height by the loop
            b.ok(True, f"Ramp {rid} climbs in one sweep",
                 f"turns back at {fmt(flips[0][1])} into its loop (`loop`, accepted by Guillaume)")
        elif flips:
            b.must(False, f"Ramp {rid} climbs in one sweep",
                   f"S-bend on the climb at {fmt(flips[0][1])}: it turns {'left' if flips[0][0] < 0 else 'right'}, "
                   f"then {'left' if flips[0][0] > 0 else 'right'} on its way up (loses the ball's momentum)")
        else:
            b.ok(True, f"Ramp {rid} climbs in one sweep",
                 f"turns one way only on its way up ({cum[top]:.0f} cm)" if bends else f"straight on its way up ({cum[top]:.0f} cm)")
    back_tip = None
    if back and not join:
        back_tip = _tip(b, str(back))
        end = path[-1]
        k0 = next(k for k in range(len(path) - 2, -1, -1) if dist(path[k], end) >= 3.0)
        into = norm(sub(path[k0], end))                     # the way in from that end
        off3 = math.degrees(math.acos(max(-1.0, min(1.0, dot(into, norm(sub(end, back_tip)))))))
        b.must(off3 <= 25.0, f"Ramp {rid} far end faces flipper {back}",
               f"far end turned {off3:.0f} deg from {back}'s line (max 25)")
        if back in ("L", "R") and r.get("centre_ok"):
            # Guillaume, 2026-12-12 (ENSEMBLE): "take the ramp 3 and put the entrance almost in the
            # middle", far up the board, so the entrances on the left can spread
            b.ok(True, f"Ramp {rid} far end", f"x {end[0]:.0f}: near the middle on purpose (`centre_ok`)")
        elif back in ("L", "R"):
            b.must(abs(end[0] - W / 2) >= MOUTH_CENTRE_CLEAR, f"Ramp {rid} far end",
                   f"x {end[0]:.0f}: not right in front of the flippers (|x - 24| >= {MOUTH_CENTRE_CLEAR:.0f})")
        rp = path[::-1]
        top = max(range(len(rp)), key=lambda k: rp[k][1])
        bends = [(a_, p) for a_, p in s_turns(rp[:top + 1]) if abs(a_) >= S_TURN_MIN]
        flips = [bends[k + 1] for k in range(len(bends) - 1) if (bends[k][0] > 0) != (bends[k + 1][0] > 0)]
        b.must(not flips, f"Ramp {rid} climbs in one sweep from its far end",
               f"S-bend on the climb at {fmt(flips[0][1])}" if flips else "turns one way only on its way up")
    # cabinet: the ramp's walls stay inside the table
    half = float(r.get("inner_half", RAMP_HALF)) + 0.6
    # Guillaume, 2026-12-12: "allow ramps to go outside the board" (`table: {ramps_outside: true}`):
    # a ramp may ride over the side walls and past them, like a wireform hung on the side rail
    outside = [p for p in path if not (half <= p[0] <= W - half and p[1] <= arch_y(p[0]) - half)]
    if b.d.get("table", {}).get("ramps_outside"):
        far = [p for p in outside if p[0] < -6.0 or p[0] > W + 6.0]
        if far:
            b.must(False, f"Ramp {rid} beside the cabinet", f"more than 6 cm out at {fmt(far[0])}")
        b.ok(True, f"Ramp {rid} beside the cabinet",
             f"rides outside the playfield for {len(outside)} cm" if outside else "walls clear of the cabinet")
    else:
        for p in outside[:1]:
            b.must(False, f"Ramp {rid} inside the cabinet", f"its wall leaves the table at {fmt(p)}")
        b.ok(True, f"Ramp {rid} inside the cabinet", "walls clear of the cabinet")
    mouth_half = float(r.get("mouth_half", 2.9))
    spec = {"name": r.get("name", rid), "mouth": list(mouth), "dir": [round(dirv[0], 4), round(dirv[1], 4)],
            "half": mouth_half, "wire": kind == "wire",
            "path": _sparse(path, z, 3.0)}
    if kind == "plastic>wire":
        spec["plastic_to"] = float(r.get("plastic_to", 0.55))
    if r.get("ring"):
        # Guillaume, 2026-12-12: "at the end of the rails, put a round stop so that the ball can
        # fall through the round and lose its momentum"
        spec["ring"] = True
    if min(z[min(len(z) - 1, 4):]) < BALL + 0.5 if len(z) > 4 else False:
        spec["floor_sides"] = True  # low somewhere past its mouth: its sides are walls on the floor too
        # Guillaume, 2026-12-12: a lane needs only 3 cm under a ramp. Where this ramp crosses a lane it
        # is `over` at that height or more, its low sides stay off the floor, or they'd wall the lane off
        # (opt in with `lane_open: true`: ENSEMBLE's ramp 3 loop over the back lane)
        runs, a_ = [], None
        for k, q in (enumerate(path) if r.get("lane_open") else []):
            # (`lane_open: all`: everywhere it is that high, so a ball rolls on under it on open floor too)
            inside = z[k] >= LANE_UNDER_CLEAR and (r["lane_open"] == "all" or any(
                o.startswith("track ") and o[6:] in b.track_geo and min(
                    seg_dist(q, u, v) for u, v in zip(b.track_geo[o[6:]], b.track_geo[o[6:]][1:]))
                < float((b.d.get("tracks") or {}).get(o[6:], {}).get("width", 5.0)) / 2 + half + 0.4
                for o in r.get("over", [])))
            if inside and a_ is None:
                a_ = cum[k]
            elif not inside and a_ is not None:
                runs.append([round(a_, 2), round(cum[k - 1], 2)]); a_ = None
        if a_ is not None:
            runs.append([round(a_, 2), round(cum[-1], 2)])
        if runs:
            spec["lane_over"] = runs
    if r.get("from") == "plunger":
        spec["exit_keep"] = 1.0     # a launch ramp only guides the launch: it keeps its speed
    if "exit_keep" in r:
        # Guillaume, 2026-12-13: balls out of ramp 3's left end must still drop onto the U flipper
        # to be fed back in: a lower share keeps them from rushing past it
        spec["exit_keep"] = float(r["exit_keep"])
    if "carry" in r:
        spec["carry"] = [float(v) for v in r["carry"]]   # [d, v]: from d on never slower than v
    if "mouth_back" in r:
        spec["mouth_back"] = float(r["mouth_back"])   # how far its entrance walls reach down before the sensor line
    if "inner_half" in r:
        spec["inner_half"] = float(r["inner_half"])   # this ramp's own inside half-width
    if "top_half" in r:
        spec["top_half"] = float(r["top_half"])       # narrowing to this by its highest point
    if "narrow" in r:
        spec["narrow"] = [float(v) for v in r["narrow"]]   # ... or between these distances along it (cm)
    if back_tip:
        spec["two_way"] = True      # its far end is an entrance too (Sim: "ramp_back" sensor)
        if r.get("far_mouth"):
            # both ends look and work the same (L'AIMANT): walls and posts at the far mouth too
            spec["far_mouth"] = True
            od = norm(sub(path[-1], path[-3]))
            for sd in (1, -1):
                off_ = mul(perp(od), sd * spec["half"])
                b.solid("wall", f"ramp {rid} mouth", [add(add(path[-1], mul(od, 3.0)), off_), add(sub(path[-1], mul(od, 5.0)), off_)], 0.4)
    if join:
        spec["draw_to"] = round(total_own / total, 4)     # the shared part is drawn by the other ramp
    spec["mouth_layers"] = "own"     # mouth walls on the floor and its own layer: other ramps pass over
    b.spec.setdefault("ramps", []).append(spec)
    b.ramp_geo[rid] = (path, z)
    if join:
        # crossings: only its own part, short of the merge (the rest is the other ramp)
        keep = max(2, own - 14)
        b.tracks.append((f"ramp {rid}", "ramp", path[:keep], z[:keep], half, [o for o in r.get("over", [])]))
    else:
        b.tracks.append((f"ramp {rid}", "ramp", path, z, half, [o for o in r.get("over", [])]))
    if r.get("branch"):
        # the ball comes out of its far end onto one of these rails, picked in turn (a switch in the block)
        spec["branch_ids"] = [str(x) for x in r["branch"]]
    if fed:
        spec["fed"] = True
        return     # no mouth on the floor: nothing to shoot, no walls
    if not chained and feeder != "plunger":
        b.shots.append((f"ramp {rid}", tip, mouth))
    for f2, t2 in extra_tips:
        b.shots.append((f"ramp {rid} from {f2}", t2, mouth))
    if back_tip:
        b.shots.append((f"ramp {rid} from {back}", back_tip, path[-1]))
    if exit_kind == "point":
        b.ends.append((f"ramp {rid}", path[-1], r.get("to")))
        if r.get("to"):
            b.chains.append((f"ramp {rid}", str(r["to"]), path[-1]))
    if feeder == "plunger":
        return     # the shooter lane's own walls are its mouth
    # the mouth walls are floor solids
    pv = perp(dirv)
    a0, a1 = sub(mouth, mul(dirv, 3.0)), add(mouth, mul(dirv, 5.0))
    # mouth_open: {left, right}: that side's wall splays out at the front, a funnel into the mouth
    # (Guillaume, 2026-12-12: "you can open ramp 1 entrance on the left as well")
    ms = r.get("mouth_shown") or []
    if ms:
        # Guillaume, 2026-12-13: a drop row leans on this mouth wall, so it must be seen
        spec["mouth_shown"] = ["left" in ms, "right" in ms]
    mo = r.get("mouth_open") or {}
    opn = {1: float(mo.get("left", 0.0)), -1: float(mo.get("right", 0.0))}
    if mo:
        spec["mouth_open"] = [opn[1], opn[-1]]      # board.gd's [side -1, side +1] = [left, right]
    for sd in (-1, 1):
        # 0.4, and the pin on its front end is 0.4 too (Guillaume: wall as thick as the pin)
        b.solid("wall", f"ramp {rid} mouth", [add(a0, mul(pv, sd * (mouth_half + opn[sd]))), add(a1, mul(pv, sd * mouth_half))], 0.4)
    if r.get("roof", True) is False:
        spec["roof"] = False    # nothing behind the mouth on the floor (a hidden block seals it)
        return
    apex = add(a1, mul(dirv, 2.6))
    b.solid("wall", f"ramp {rid} roof", [add(a1, mul(pv, mouth_half)), apex, add(a1, mul(pv, -mouth_half))], 0.4)


def _digital(b, dg):
    """Things only a digital table can do (Guillaume, 2026-12-09). crates: a diamond stack of
    wine crates walls in the scoop; `goal` shots of the `trigger` kinds blow it up."""
    if dg["kind"] == "crates":
        c = cell(dg.get("at", b.spec["scoop"]["p"]))
        h = float(dg.get("half", 3.4))
        b.spec.setdefault("digital", []).append({"kind": "crates", "c": list(c), "half": h,
                                                 "trigger": dg["trigger"], "goal": int(dg["goal"])})
        b.solid("wall", "crates", [(c[0], c[1] + h), (c[0] + h, c[1]), (c[0], c[1] - h), (c[0] - h, c[1])], 0.3, closed=True)
        b.ok(True, "Crates", f"blown up by {dg['goal']} shots of {dg['trigger']}")
    else:
        b.spec.setdefault("digital", []).append(dg)


def _auto_arrows(b):
    """A painted arrow in front of every ramp mouth, along the shot."""
    if "arrows" in b.spec:
        return
    arrows = []
    for r in b.spec.get("ramps", []):
        m, d = r["mouth"], r["dir"]
        arrows.append({"p": [round(m[0] - d[0] * 9.5, 2), round(m[1] - d[1] * 9.5, 2)],
                       "deg": round(math.degrees(math.atan2(d[1], d[0])), 1), "text": ""})
    b.spec["arrows"] = arrows


def _flap(b, name, f):
    """A diverter flap on the floor: swings between `open` and `closed` (degrees) each time
    `swap` happens ("ramp B", "orbit", ...). Both positions must keep the no-pinch rule."""
    piv = cell(f["pivot"])
    ln = float(f["length"])
    sw = f["swap"]
    if sw.startswith("ramp "):
        sw = "ramp:%d" % b.ramp_ids.index(sw.split()[1])
    b.spec.setdefault("toggles", []).append({"pivot": list(piv), "len": ln, "a": float(f["open"]),
                                             "b": float(f["closed"]), "on": sw, "start": "a"})
    for k in ("open", "closed"):
        a = math.radians(float(f[k]))
        b.solid("wall", f"flap {name} ({k})", [piv, add(piv, (math.cos(a) * ln, math.sin(a) * ln))], 0.3)
    b.ok(True, f"Flap {name}", f"swaps on {f['swap']}; checked for pinches in both positions")


def _sparse(path, z, step):
    """Every `step` cm of the centre line (the game smooths it again with Catmull-Rom): dense
    points make the wireform's rails wobble."""
    cum = cumlen(path)
    out, nxt = [], 0.0
    for p, zz, s in zip(path, z, cum):
        if s >= nxt:
            out.append([round(p[0], 2), round(p[1], 2), round(zz, 2)])
            nxt = s + step
    last = [round(path[-1][0], 2), round(path[-1][1], 2), round(z[-1], 2)]
    if out[-1] != last:
        if cum[-1] - (nxt - step) < step * 0.5:
            out[-1] = last
        else:
            out.append(last)
    return out


# ------------------------------------------------------------------ pops, top lanes, rails, targets, scoop
def _surface(b, s):
    """A second, smaller table above the arch, with its own flippers (LE LAGON). Its parts are described with the others, higher
    than the big table's length; here are its cabinet and its drain, the gap in the arch."""
    c, r, (g0, g1), ex = cell(s["c"]), float(s["r"]), s["gap"], float(s["exit"])
    b.must(r <= 26.0 and r <= c[0] <= 52.0 - r, "Second table width", f"{2 * r:.0f} cm, within the big one")
    b.must(g1 - g0 >= 2 * LANE_MIN, "Second table drain", f"{g1 - g0:.1f} cm wide (>= {2 * LANE_MIN:.1f})")
    b.must(ex >= L + 3.0 + BALL, "Second table drain", f"{ex - L:.1f} cm deep: room for two waiting balls above the gap")
    b.must(len(b.spec.get("flippers", [])) >= 1 and "upper" in b.spec, "Second table flippers", "two of its own")
    b.solid("wall", "second cabinet", [(c[0] - r, arch_y(c[0] - r)), (c[0] - r, c[1])], 0.0)
    b.solid("wall", "second cabinet", [(c[0] + r, arch_y(c[0] + r)), (c[0] + r, c[1])], 0.0)
    b.spec["surface"] = {"c": list(c), "r": r, "gap": [float(g0), float(g1)], "exit": ex}


def _palm(b, p):
    c, r = cell(p["c"]), float(p["r"])
    b.spec["palm"] = {"c": list(c), "r": r, "nuts": int(p.get("nuts", 3))}
    b.solid("post", "palm islet", [c], r)
    b.must(rim_gap(c) - r >= PART_GAP, "Palm clear of the cabinet", f"{rim_gap(c) - r:.1f} cm")


def _pins(b, pins):
    """LE BOWLING (2027-01-01): bowling pins standing on the floor, `pins: [[x, y], ...]`. A ball has to get
    between any two of them (the gap rules check it); a hit lights a pin, all of them lit are a strike."""
    b.spec["pins"] = [list(cell(p)) for p in pins]
    for i, p in enumerate(pins):
        b.solid("pin", f"pin {i + 1}", [cell(p)], PIN_R)


def _holes(b, holes):
    """LE GRUYERE (2027-01-01): shallow holes in the open floor, `holes: [{at: [x, y], kick: [vx, vy]}, ...]`. A slow
    ball drops in, scores and is kicked out again; a fast one skips over. They are no obstacle, so nothing solid."""
    b.spec["holes"] = [{"p": list(cell(h["at"])), "kick": [float(v) for v in h["kick"]]} for h in holes]
    ps = [cell(h["at"]) for h in holes]
    for i, p in enumerate(ps):
        near = min([dist(p, q) for j, q in enumerate(ps) if j != i] or [99.0])
        b.must(near >= 2 * BALL, "Holes apart", f"hole {i + 1}: {near:.1f} cm from the next one (>= {2 * BALL:.1f})")


DUCK_R = 1.7                   # the gliding target (Sim.DUCK_R)
MONKEY_R, VINE_MAX = 1.9, 62.0      # Sim.MONKEY_R, Sim.VINE_MAX
LOG_R, LODGE_R = 0.7, 2.1      # Sim.LOG_R, Sim.LODGE_R
DIVE_SWAY = 0.07   # Sim.DIVE_SWAY
ROO_R = 2.2        # Sim.ROO_R
SHEEP_R = 2.0      # Sim.SHEEP_R
MOLE_R = 1.9      # Sim.MOLE_R


def _duck(b, k):
    """LE CANARD (2027-01-01): a target that glides to and fro between `from` and `to`, once in `period` seconds.
    It never stops, so nothing can rest on it; all along its way a ball fits between it and the rest."""
    p, q = cell(k["from"]), cell(k["to"])
    b.spec["duck"] = {"a": list(p), "b": list(q), "period": float(k.get("period", 5.0))}
    b.solid("target", "gliding target", [p, q], DUCK_R)


def _moles(b, k):
    """LA TAUPE (2027-01-01): targets that take turns to come up out of the floor at `at`, one at a time; hit, they
    sink at once. Down, they are level with the floor. Each counts as solid, so a ball fits past all of them."""
    at = [cell(p) for p in k["at"]]
    b.must(len(at) >= 2, "Moles", f"{len(at)} holes (at least 2, so the next one is a surprise)")
    b.spec["moles"] = [list(p) for p in at]
    for i, p in enumerate(at):
        b.solid("target", f"mole {i + 1}", [p], MOLE_R)


def _sheep(b, k):
    """LE MOUTON (2027-01-01): `count` bumpers that walk from one of `spots` to the next, round and round. A ball fits
    between any two neighbours and between their way and everything else, wherever they are."""
    at, n = [cell(p) for p in k["spots"]], int(k.get("count", 4))
    b.must(3 <= n < len(at), "Sheep", f"{n} sheep on {len(at)} spots (one free spot at least)")
    for i, p in enumerate(at):
        q = at[(i + 1) % len(at)]
        b.must(dist(p, q) >= 2 * SHEEP_R + POP_GAP_MIN, "Sheep spots", f"{i + 1} and {(i + 1) % len(at) + 1}: {dist(p, q) - 2 * SHEEP_R:.1f} cm between two sheep (>= {POP_GAP_MIN:.1f})")
    b.spec["sheep"] = {"spots": [list(p) for p in at], "count": n}
    b.solid("target", "sheep", at + [at[0]], SHEEP_R)


def _cat(b, k):
    """LE CHAT (2027-01-01): a cat on a block bats away what comes within `r` of `at`, in front of the scoop."""
    at, r = cell(k["at"]), float(k["r"])
    b.must("scoop" in b.d, "Cat's bowl", "the cat guards the scoop")
    b.must(1.5 <= r <= 5.0, "Cat's reach", f"{r} cm")
    b.spec["cat"] = {"at": [round(at[0], 2), round(at[1], 2)], "r": r}


def _puff(b, k):
    """LA GRENOUILLE (2027-01-01): a round bumper at the foot of a block that swells with every hit, from r[0] to r[1].
    A ball has to pass everywhere round it at its biggest."""
    at, (lo, hi) = cell(k["at"]), [float(x) for x in k["r"]]
    b.must(1.5 <= lo < hi <= 5.0, "Swelling bumper", f"{lo} to {hi} cm")
    b.spec["puff"] = {"at": [round(at[0], 2), round(at[1], 2)], "r": [lo, hi]}


def _ants(b, k):
    """LE PIQUE-NIQUE (2027-01-01): an ant walks along `path` from the picnic, on a block's roof (first point), down to
    the floor (second point) and over it to the ants' hole (last point), with something to eat on its back."""
    path = [cell(p) for p in k["path"]]
    length = sum(dist(p, q) for p, q in zip(path, path[1:]))
    b.must(len(path) >= 3 and 18.0 <= length <= 60.0, "Ants' path", f"{length:.0f} cm in {len(path) - 1} pieces")
    b.spec["ants"] = {"path": [list(p) for p in path]}
    for p in path[1:-1]:
        b.dives.append((p, "where the ants walk"))


def _clock(b, k):
    """LE COUCOU (2027-01-01): a clock on the floor (`face`: x, y, radius) that every hit moves on. On the hour a cuckoo
    comes out of `door`, inside a block, and stands at `bird` for a while, a round target."""
    x, y, r = (float(v) for v in k["face"])
    bird, door = cell(k["bird"]), cell(k["door"])
    b.must(5.0 <= r <= 12.0 and r < x < 48.0 - r, "Clock face", f"radius {r:.1f} cm, on the board")
    b.must(2.0 <= dist(bird, door) <= 7.0, "Cuckoo", f"comes out {dist(bird, door):.1f} cm")
    b.spec["clock"] = {"face": [x, y, r], "bird": list(bird), "door": list(door)}


def _dive(b, k):
    """LE PLONGEOIR (2027-01-01): a ball that runs into the notch `at` climbs the diving board, leaves it over `tip`
    and comes down in the pool in front of it, the faster the farther. `rings`: how far from the tip the three rings
    lie. The tower is an ordinary block; the pool is floor, and nothing may stand where a ball comes down."""
    at, tip, rings = cell(k["at"]), cell(k["tip"]), [float(v) for v in k["rings"]]
    u = norm(sub(tip, at))
    b.must(len(rings) == 3 and 4.0 <= rings[0] < rings[1] < rings[2], "Dive rings", f"{rings} cm from the tip")
    b.must(u[1] > 0.8, "Dive", "up the table")
    b.spec["dive"] = {"at": list(at), "tip": list(tip), "rings": rings}
    for side in (-1, 0, 1):
        a = DIVE_SWAY * side
        w = (u[0] * math.cos(a) - u[1] * math.sin(a), u[0] * math.sin(a) + u[1] * math.cos(a))
        for s in (rings[0] - 2.0, rings[0], rings[1], rings[2], rings[2] + 2.0):
            p = (tip[0] + w[0] * s, tip[1] + w[1] * s)
            b.dives.append((p, f"{s:.0f} cm out"))


def _roo(b, k):
    """LE KANGOUROU (2027-01-01): a kangaroo that stands `at`, takes a ball shot into its pouch from below and leaps
    along `hops` (x, y, height of the ground there) up the table, where it tosses the ball to one of the top lanes."""
    at, hops = cell(k["at"]), [(float(x), float(y), float(z)) for x, y, z in k["hops"]]
    way = [at] + [h[:2] for h in hops]
    b.must(1 <= len(hops) <= 4, "Kangaroo", f"{len(hops)} leaps")
    b.must(all(q[1] > p[1] and dist(p, q) <= 18.0 for p, q in zip(way, way[1:])), "Kangaroo leaps", "up the table, 18 cm at most: " + ", ".join(f"{dist(p, q):.0f}" for p, q in zip(way, way[1:])))
    b.spec["roo"] = {"at": list(at), "hops": [list(h) for h in hops]}
    b.solid("target", "roo", [at], ROO_R)


def _whale(b, k):
    """LA BALEINE (2027-01-01): a ball that rolls into `mouth` is swallowed and comes out of the blowhole at `hole`,
    higher up the table, thrown with `kick`. The whale's body is an ordinary block with a notch for the mouth."""
    m, h = cell(k["mouth"]), cell(k["hole"])
    b.must(h[1] - m[1] >= 6.0, "Whale", f"the ball comes out {h[1] - m[1]:.1f} cm further up (at least 6)")
    b.must(k["kick"][1] >= 120.0, "Whale", "blown up the table")
    b.spec["whale"] = {"mouth": list(m), "hole": list(h), "kick": [float(v) for v in k["kick"]]}


def _dam(b, k):
    """LE CASTOR (2027-01-01): a dam of logs from `at[0]` to `at[1]`, where the beaver's round lodge ends it. Three
    hits break it, then water runs down `stream` (points, `w` cm wide to each side) for a while and carries slow
    balls along; the dam slopes so that nothing rests on it, and a ball fits through once it is open."""
    p, q = (cell(c) for c in k["at"])
    u = norm(sub(q, p))
    lodge = (q[0] + u[0] * LODGE_R, q[1] + u[1] * LODGE_R)
    b.must(dist(p, q) >= 2 * LOG_R + BALL + 0.3, "Dam", f"{dist(p, q):.1f} cm of logs: a ball fits through when they are gone")
    b.must(abs(u[1]) >= 0.25, "Dam", f"slope {abs(u[1]):.2f} (at least .25, or a ball rests on it)")
    path, w = [cell(c) for c in k["stream"]], float(k.get("w", 3.0))
    b.must(all(s[1] > t[1] for s, t in zip(path, path[1:])), "Stream", "runs down the table all the way")
    b.spec["dam"] = {"a": list(p), "b": list(q), "lodge": list(lodge), "stream": [list(c) for c in path], "w": w}
    b.solid("target", "dam", [p, lodge], LOG_R)
    b.solid("target", "lodge", [lodge], LODGE_R)


def _vine(b, k):
    """LE SINGE (2027-01-01): a monkey on a vine, tied above the balls at `at`, `length` cm long. A ball that hits it
    makes it swing, up to VINE_MAX to each side; all along that arc a ball fits between it and the rest."""
    c, l = cell(k["at"]), float(k.get("length", 10.0))
    b.must(7.0 <= l <= 13.0, "Vine", f"{l:.1f} cm long (7 to 13)")
    b.spec["vine"] = {"at": list(c), "length": l}
    arc = [math.radians(-90 + VINE_MAX * i / 8) for i in range(-8, 9)]
    b.solid("target", "monkey", [(c[0] + l * math.cos(a), c[1] + l * math.sin(a)) for a in arc], MONKEY_R)


def _web(b, k):
    """L'ARAIGNEE (2027-01-01): a web on the floor round `at`, `r` cm wide to each side. It slows every ball that
    crosses it and holds one that gets slow enough, until the spider has come and thrown it back. Balls roll
    through it, so it is not solid."""
    c, r = cell(k["at"]), float(k.get("r", 6.0))
    b.must(4.0 <= r <= 8.0 and r + 1 <= c[0] <= 47 - r, "Web", f"radius {r:.1f} cm (4 to 8), on the floor")
    b.spec["web"] = {"c": list(c), "r": r}


def _belt(b, k):
    """LE SUSHI (2027-01-01): an oval counter on the floor, `at` its two centres, `r` its radius, with `plates` going
    round on its rim once in `lap` seconds. A ball that hits the counter takes the plate that is passing there."""
    p, q = (cell(c) for c in k["at"])
    r, n = float(k.get("r", 4.0)), int(k.get("plates", 8))
    way = 2 * dist(p, q) + 2 * math.pi * r
    b.must(3.0 <= r <= 6.0, "Belt", f"radius {r:.1f} cm (3 to 6)")
    b.must(way / n >= 3.4, "Belt", f"a plate every {way / n:.1f} cm (at least 3.4)")
    b.spec["belt"] = {"a": list(p), "b": list(q), "r": r, "plates": n, "lap": float(k.get("lap", 16))}
    b.solid("target", "belt", [p, q], r)


def _zip(b, k):
    """LE JEAN (2027-01-01): knocking down a whole row of falling targets zips the two flippers together for `time`
    seconds, so that no ball fits between them. `at`: the two ends of the zip's slider on the floor, which shows
    the time left."""
    a, e = (cell(p) for p in k["at"])
    b.spec["zip"] = {"a": list(a), "b": list(e), "time": float(k.get("time", 15))}


def _mill(b, m):
    """LE MOULIN (2027-01-01): four sails turning freely round a post on the floor, `at`, `r` cm long. A ball that
    hits a sail spins them; the wind (`wind`, rad/s) keeps them turning, so no ball can balance on them. The
    circle they sweep counts as solid: a ball fits all round it."""
    c, r = cell(m["at"]), float(m.get("r", 4.2))
    b.must(3.0 <= r <= 6.0, "Mill", f"sails {r:.1f} cm long (3 to 6)")
    b.spec["mill"] = {"c": list(c), "r": r, "wind": float(m.get("wind", 0.8))}
    b.solid("target", "mill", [c], r + 0.35)


def _captive(b, c):
    """LE COSTAUD (2027-01-01): a ball kept in a lane of its own. It rests at `at`, its front out of the lane's
    mouth; a ball that hits it drives it up the lane towards `bell`, and it rolls back down. `pull`: how much
    heavier than a ball in play it feels (its speed falls that much faster). The lane is part of a block."""
    a, t = cell(c["at"]), cell(c["bell"])
    b.must(t[1] - a[1] >= 8.0, "Captive ball", f"{t[1] - a[1]:.1f} cm of climb (needs >= 8, and up the table, so it comes back)")
    b.spec["captive"] = {"a": list(a), "b": list(t), "pull": float(c.get("pull", 2.0))}


def _pops(b, pops):
    # a pop is [x, y] or [x, y, r]: its own radius for a big one (Guillaume, 2026-12-15)
    ps = [cell(p[:2]) for p in pops]
    rs = [float(p[2]) if len(p) > 2 else BUMPER_R for p in pops]
    b.spec["bumpers"] = [list(p) + ([r] if r != BUMPER_R else []) for p, r in zip(ps, rs)]
    for i, p in enumerate(ps):
        b.solid("bumper", f"pop {i + 1}", [p], rs[i])
    for i in range(len(ps)):
        for j in range(i + 1, len(ps)):
            g = dist(ps[i], ps[j]) - rs[i] - rs[j]
            b.must(g >= POP_GAP_MIN, "Pop spacing", f"pops {i + 1} and {j + 1}: {g:.1f} cm apart (>= {POP_GAP_MIN:.1f})")
    if ps:
        b.ok(True, "Pop spacing", f"{len(ps)} pops, every pair more than a ball + 1 cm apart")
    for i, p in enumerate(ps):
        # the cabinet top: a pop sits clear of it by more than a ball (no pinch against the rim)
        gap = rim_gap(p) - rs[i]
        b.must(gap >= PART_GAP, "Pop clear of the cabinet", f"pop {i + 1}: {gap:.1f} cm from the cabinet top (>= {PART_GAP:.1f})")


def _top_lanes(b, ln):
    g = [float(x) for x in ln["guides"]]
    y0, y1 = float(ln["y"][0]), float(ln["y"][1])
    # Guillaume, 2026-12-31: "when you have cafe switches, that there are four": with two the bonus
    # came far too easily
    b.must(len(g) == 5, "Four CAFE lanes", f"{len(g) - 1} top lanes (one per letter of CAFE: 4 lanes, 5 guides)")
    for i in range(len(g) - 1):
        b.must(g[i + 1] - g[i] - 2 * WALL_R >= LANE_MIN, "Top lane width", f"{g[i + 1] - g[i] - 0.7:.1f} cm")
    b.spec["lanes"] = {"guides": g, "y0": y0, "y1": y1}
    # `outer: walls`: the first and last guides are the zone's own walls, so the outer lanes run
    # against them and only the inner guides are built (no posts in front of the gates)
    walls = ln.get("outer") == "walls"
    if walls:
        b.spec["lanes"]["outer_walls"] = True
    for x in (g[1:-1] if walls else g):
        b.solid("wall", "top lane guide", [(x, y0), (x, y1)], WALL_R)
        b.must(y1 <= arch_y(x) - LANE_MIN or x in (0, W), "Top lanes under the arch",
               f"guide at x {x:.0f} ends {arch_y(x) - y1:.1f} cm under the arch (a ball must pass over it)")
    b.ok(True, "Top lane width", f"{len(g) - 1} lanes, each >= {LANE_MIN:.1f} cm")


def _rail(b, name, rl):
    pts = [cell(p) for p in rl["pts"]]
    if rl.get("round", True) and len(pts) > 2:
        pts, r = rounded(pts, float(rl.get("r", 8.0)), 4.0, f"Rail {name}")
        pts = pts[::2] + ([pts[-1]] if len(pts) % 2 == 0 else [])
    b.spec.setdefault("rails", []).append([[round(p[0], 2), round(p[1], 2)] for p in pts])
    b.solid("wall", f"rail {name}", pts, WALL_R)


def _bank(b, k):
    c = cell(k["at"])
    n = norm(cell(k["facing"]))
    b.spec.setdefault("banks", []).append({"c": list(c), "n": list(n), "count": int(k.get("count", 3)), "w": float(k.get("w", 3.2))})
    if k.get("flush"):
        b.spec["banks"][-1]["flush"] = True   # a block stands right behind the row: no housing of its own to draw
    if k.get("line") or k.get("row"):
        # one behind another down a lane: each one knocked down opens the way to the next
        cnt, w, gap = int(k.get("count", 3)), float(k.get("w", 3.2)), float(k.get("gap", 3.2))
        b.spec["banks"][-1].update({"line" if k.get("line") else "row": True, "gap": gap})   # line: the scoop at its end; row: a wall
        b.must(gap - 0.6 < BALL - 0.02, "Targets in line", f"{gap - 0.6:.1f} cm between two of them: a ball could sit there when they come back up")
        s = mul(perp(n), w / 2)
        q = sub(c, mul(n, gap * (cnt - 1)))
        b.solid("target", "drop line", [add(c, s), sub(c, s), sub(q, s), add(q, s), add(c, s)], 0.25)
        return
    half = int(k.get("count", 3)) * float(k.get("w", 3.2)) / 2
    al = perp(n)
    if k.get("gate"):
        # side by side across the way to the scoop, open behind: each one down is a way through
        b.spec["banks"][-1]["gate"] = True
        w = float(k.get("w", 3.2)) - 0.5
        b.must(w >= BALL + 0.2, "Targets in a gate", f"{w:.1f} cm where one is down: a ball must pass")
        b.solid("target", "drop gate", [sub(c, mul(al, half)), add(c, mul(al, half))], 0.25)
        return
    a, e = sub(c, mul(al, half)), add(c, mul(al, half))
    apex = sub(c, mul(n, 1.2))
    b.solid("target", "drop bank", [a, apex, e, a], 0.3)
    b.bank_face = (a, e, n)


def _standup(b, name, t):
    """A standup target facing `facing` (it should face the flipper that shoots it), with a
    pointed back so nothing rests on it."""
    c = cell(t["at"])
    n = norm(cell(t["facing"]))
    w = float(t.get("w", 3.0))
    b.spec.setdefault("standups", []).append({"c": list(c), "n": list(n), "w": w})
    if t.get("flush"):
        b.spec["standups"][-1]["flush"] = True    # on a block's face: no back of its own to draw
    al = perp(n)
    a, e = sub(c, mul(al, w / 2)), add(c, mul(al, w / 2))
    apex = sub(c, mul(n, max(2.5, w / 2 * 0.8)))
    b.solid("target", f"standup {name}", [a, apex, e, a], 0.3)


def _standup_bank(b, name, t):
    """Guillaume, 2026-12-12: "rotate them to fill the gaps properly". A row of standups that fills a
    gap: `face` is the line of target faces (one target per segment, so a bent line fans them), `back`
    the points behind it that close the block against the walls around (no pocket behind the bank).
    Each target faces away from the block."""
    face = [cell(p) for p in t["face"]]
    back = [cell(p) for p in t.get("back", [])]
    ctr = mul(reduce_add(back), 1.0 / len(back)) if back else None
    for k in range(len(face) - 1):
        a, e = face[k], face[k + 1]
        c = mul(add(a, e), 0.5)
        n = perp(norm(sub(e, a)))
        # away from the block: the matching back segment when the back follows the face point for point
        bk = mul(add(back[k], back[k + 1]), 0.5) if len(back) == len(face) else ctr
        if bk is not None and dot(n, sub(bk, c)) > 0:
            n = mul(n, -1.0)
        b.spec.setdefault("standups", []).append({"c": list(c), "n": list(n), "w": round(dist(a, e), 2)})
    outline = face + back[::-1] + [face[0]] if back else face
    b.solid("target", f"standup bank {name}", outline, 0.3)
    if back:
        # the game builds the bank's body as a solid block behind its targets
        b.spec.setdefault("blocks", []).append({"name": f"bank {name}", "pts": [list(p) for p in face + back[::-1]], "style": "bank"})
    b.ok(True, f"Standup bank {name}", f"{len(face) - 1} targets, closed behind")


def _block(b, name, bl):
    """Guillaume, 2026-12-12: "assemble groups that belong together as blocks": a solid island
    (wood/plastic) filling the dead space between parts, outlined by `pts` (closed)."""
    pts = []
    for p in (cell(q) for q in bl["pts"]):
        if not pts or dist(p, pts[-1]) > 0.05:
            pts.append(p)   # a repeated corner would make a zero-length wall (NaN in the sim)
    if len(pts) > 2 and dist(pts[0], pts[-1]) <= 0.05:
        pts.pop()
    b.solid("wall", f"block {name}", pts + [pts[0]], 0.3)
    sb = {"name": name, "pts": [list(p) for p in pts]}
    if "h" in bl:
        sb["h"] = float(bl["h"])    # a taller block (board 3's ramp block, the lift tower)
    if bl.get("style"):
        sb["style"] = bl["style"]   # "fill": a small filler drawn like the walls round it
    if bl.get("cabinet"):
        sb["low"] = True   # wood beside the side wall, low enough for a ramp leaving the board above it
    b.spec.setdefault("blocks", []).append(sb)
    b.ok(True, f"Block {name}", f"solid island, {len(pts)} corners")


def _cutout(b, name, cu):
    """Guillaume, 2026-12-13: "D should not be filled at all, it should be removed from the board so
    we can see the background colour behind it". A hole in the board where no ball can go: drawn
    only (the playfield and the wood under it are cut), no solid of its own. The walls round it keep
    the ball out; the dynamic checks (rest points, bot games) prove nothing lands in it."""
    pts = [cell(q) for q in cu["pts"]]
    b.spec.setdefault("cutouts", []).append({"name": name, "pts": [[round(p[0], 2), round(p[1], 2)] for p in pts]})
    b.ok(len(pts) >= 3, f"Cutout {name}", f"hole in the board, {len(pts)} corners")


def _gate(b, name, g):
    """Guillaume, 2026-12-12: "add anti rollback when appropriate". A one-way gate across a lane,
    from `a` to `b`: the ball passes in the `pass` direction and is stopped coming back. It swings
    up out of the way, so it is not a floor solid for the gap rules."""
    a, e = cell(g["a"]), cell(g["b"])
    n = norm(cell(g["pass"]))
    span = dist(a, e)
    b.must(span >= BALL + 0.3, f"Gate {name}", f"{span:.1f} cm wide (a ball needs {BALL + 0.3:.1f})")
    b.spec.setdefault("gates", []).append({"a": list(a), "b": list(e), "pass": [round(n[0], 4), round(n[1], 4)]})
    if g.get("via"):     # one smooth curve that runs on from the walls at both ends
        b.spec["gates"][-1]["via"] = [round(v, 2) for v in cell(g["via"])]
    b.ok(True, f"Gate {name}", f"one way, {span:.1f} cm across")


def reduce_add(pts):
    x = y = 0.0
    for p in pts:
        x += p[0]; y += p[1]
    return (x, y)


def _scoop(b, s):
    p = cell(s["at"])
    if "kick" in s:          # measured with BoardGen.scoop_eject (tools/model/check.gd prints it)
        v = cell(s["kick"])
    else:
        tgt = {"L": (20.0, 20.0), "R": (W - 20.0, 20.0)}[s.get("kick_to", "L")]
        v = mul(norm(sub(tgt, p)), float(s.get("speed", 150)))
    b.spec["scoop"] = {"p": list(p), "kick": [round(v[0], 1), round(v[1], 1)], "fixed": True}
    if "light" in s:         # where its insert goes when the spot in front of it is covered
        b.spec["scoop"]["light"] = list(cell(s["light"]))


def _disc(b, d):
    """The record player (2026-12-23): a record turning flush in the floor, `at`, `r` cm, `spin` rad/s
    (positive anticlockwise). It turns the path of a ball rolling over it and never blocks it, so it
    needs no clearance; every standup hit reverses it. Take it out of the description to remove it."""
    c = cell(d["at"])
    r = float(d.get("r", 4.0))
    b.must(r >= 2.5, "Record", f"{r:.1f} cm radius: a ball needs 2.5 or more to feel it")
    b.spec["disc"] = {"c": [round(c[0], 2), round(c[1], 2)], "r": r, "spin": float(d.get("spin", -9.0))}
    b.ok(True, "Record", f"at {fmt(c)}, {r:.1f} cm radius")


def _small_loop(b, sl):
    """VELODROME (2026-12-31): a short horseshoe lane both flippers can shoot, in at either end and out of
    the other. `ends`: a switch line across each end. Up through one and down through the other is a
    loop (Sim "turn"); a ball that only drops out of one end is not."""
    ends = sl["ends"]
    b.must(len(ends) == 2, "Small loop", f"{len(ends)} ends (needs 2)")
    b.spec["small_loop"] = []
    for k, (p, q) in enumerate(ends):
        p, q = cell(p), cell(q)
        b.spec["small_loop"].append([list(p), list(q)])
        b.must(dist(p, q) >= LANE_MIN, "Small loop", f"end {k + 1}: {dist(p, q):.1f} cm wide (needs >= {LANE_MIN:.1f})")
    b.ok(True, "Small loop", "a switch across each end")


def _lock(b, lk):
    """Guillaume, 2026-12-13: "storing balls here then releasing" (La Cafetiere, inside ramp 3's
    curve). A ball that sinks in the scoop is stored in the next `slots` place (a glass tube drawn
    over the block behind the scoop, `z` cm up) and a new ball is served; when the last place is
    taken, every stored ball comes back out of the scoop: multiball. The slots sit inside a solid
    block, so no ball in play can touch them."""
    slots = [cell(q) for q in lk["slots"]]
    b.spec["lock"] = {"slots": [[round(q[0], 2), round(q[1], 2)] for q in slots], "z": float(lk.get("z", 2.6))}
    # `nest: true` (LA POULE): the stored balls are eggs lying side by side in a hen's nest (Stage._hen)
    if lk.get("nest"):
        b.spec["lock"]["nest"] = True
    # `bars: true` (LE XYLOPHONE): the stored balls are the heads of two crossed mallets, and the seven targets ring bars (Stage._xylo)
    if lk.get("bars"):
        b.spec["lock"]["bars"] = True
    # `shell: true` (LE LAGON): the stored balls are pearls side by side in an open shell (Stage._shell)
    if lk.get("shell"):
        b.spec["lock"]["shell"] = True
    # `vertical: true` (Guillaume, 2026-12-16): one upright glass tube at the slots' centre, filled
    # from below (each stored ball is pushed up into the tube's foot and lifts the ones above)
    if lk.get("vertical"):
        b.spec["lock"]["vertical"] = True
        # Guillaume, 2026-12-17: "angle the cafetière tube so that we can see the balls": the tube
        # leans `tilt` degrees from upright toward `lean` (a plan direction)
        if lk.get("tilt"):
            b.spec["lock"]["tilt"] = float(lk["tilt"])
            b.spec["lock"]["lean"] = [float(v) for v in lk.get("lean", [-1.0, 0.0])]
        # `chimney: true` (Guillaume, 2027-01-01, LE TRAIN): the tube is the chimney of a locomotive
        # that stands on the block, its front toward the player (Stage._loco)
        if lk.get("chimney"):
            b.spec["lock"]["chimney"] = True
        # `cone: true` (LE GLACIER): an ice-cream cone; the stored balls are its scoops (Stage._cone)
        if lk.get("cone"):
            b.spec["lock"]["cone"] = True
    # `feed: <ramp>` (Guillaume, 2026-12-20, ENSEMBLE): at multiball the stored balls shoot up the
    # tube one by one onto that rail (a ramp `from: block` starting at the tube's top)
    if lk.get("feed") is not None:
        fid = str(lk["feed"])
        ok = fid in b.ramp_ids and b.spec["ramps"][b.ramp_ids.index(fid)].get("fed")
        b.must(ok, "Lock feeds a rail", f"ramp {fid} {'starts in the block at the tube' if ok else 'is not a rail out of a block'}")
        if ok:
            b.spec["lock"]["feed"] = b.ramp_ids.index(fid)
    b.ok("scoop" in b.spec and len(slots) >= 2, "Ball lock", f"{len(slots)} places behind the scoop")


# ------------------------------------------------------------------ crossing and spacing rules
def _crossings(b):
    tr = b.tracks
    floor_parts = [f for f in b.floor if f[0] in ("wall", "post", "bumper", "target", "sling", "flipper")]
    for i in range(len(tr)):
        n1, k1, p1, z1, h1, over1 = tr[i]
        # a ramp over floor parts: high enough above them
        if k1 == "ramp":
            low = []
            for kind, name, segs, rr in floor_parts:
                if name.startswith(n1):
                    continue
                if n1 in getattr(b, "plunger_ramps", ()) and (name in ("cabinet", "corner") or (
                        name.startswith("rail ") and (b.d.get("rails") or {}).get(name[5:], {}).get("cabinet"))):
                    continue   # the launch ramp rises out of the shooter lane, between its own walls
                need = FLOOR_PART_H + 1.0
                if name.startswith("track ") and name.endswith(" wall"):
                    need = LANE_UNDER_CLEAR   # a lane's walls stop under the ramp
                if (name == "cabinet" or (name.startswith("block ") and (b.d.get("blocks") or {}).get(name[6:], {}).get("cabinet"))) \
                        and b.d.get("table", {}).get("ramps_outside"):
                    # Guillaume, 2026-12-12 (his sketch): ramp 1 sweeps out over the side wall soon
                    # after its mouth; the side rail is cut under a ramp leaving the board (Stage)
                    need = CABINET_UNDER_CLEAR
                for j, p in enumerate(p1):
                    if j < 12:
                        continue   # its own mouth, on the floor
                    if j > len(p1) - 13 and (b.d.get("ramps") or {}).get(n1[5:], {}).get("back_from"):
                        continue   # a two-way ramp's far end is a mouth too
                    if j > len(p1) - 18 and name in ("inlane guide", "inlane wall", "sling"):
                        continue   # it sets the ball down inside its inlane
                    if any(dist(p, cp) < 14.0 for x, y, cp in b.chains if n1 in (x, y) and name.startswith(x if y == n1 else y)):
                        continue   # it sets the ball down into the part it is chained to
                    near = min(seg_dist(p, a, c) for a, c in segs) - rr - h1
                    if near < 0 and z1[j] < need:
                        low.append((name, p, z1[j]))
                        break
            if low:
                name, p, zz = low[0]
                b.must(False, f"{n1} clears the floor", f"{zz:.1f} cm high over the {name} at {fmt(p)} "
                       f"(needs >= {LANE_UNDER_CLEAR if name.startswith('track ') else FLOOR_PART_H + 1.0:.1f})")
            b.ok(True, f"{n1} clears the floor", "high enough over every floor part it passes")
        for j in range(i + 1, len(tr)):
            n2, k2, p2, z2, h2, over2 = tr[j]
            stacked = 0.0
            worst = None
            links = [cp for x, y, cp in b.chains if {x, y} == {n1, n2}]
            for a in range(len(p1)):
                if any(dist(p1[a], cp) < 16.0 for cp in links):
                    continue      # where the two are chained, they meet on purpose
                for c in range(0, len(p2)):
                    dd = dist(p1[a], p2[c])
                    if dd < h1 + h2:
                        za = z1[a] if z1 else 0.0
                        zc = z2[c] if z2 else 0.0
                        dz = abs(za - zc)
                        lane_under = "floor" in (k1, k2) and "ramp" in (k1, k2)
                        if dz < (LANE_UNDER_CLEAR if lane_under else RAMP_CLEAR):
                            worst = (p1[a], dz)
                        stacked += 1.0
                        break
            if worst:
                b.must(False, f"{n1} / {n2}", f"collide at {fmt(worst[0])}: only {worst[1]:.1f} cm apart in height "
                       f"(needs >= {LANE_UNDER_CLEAR if 'floor' in (k1, k2) and 'ramp' in (k1, k2) else RAMP_CLEAR:.1f})")
            if stacked:
                declared = n2 in over1 or n1 in over2 or n2.split()[-1] in over1 or n1.split()[-1] in over2
                b.must(stacked <= STACK_MAX or declared, f"{n1} / {n2}",
                       f"run {stacked:.0f} cm on top of each other (max {STACK_MAX:.0f} unless `over:` says so)")
                b.ok(True, f"{n1} / {n2}", f"{'rides over' if stacked > STACK_MAX else 'crosses'} with "
                     f">= {RAMP_CLEAR:.1f} cm clearance ({stacked:.0f} cm overlap)")


def _share(b, name, t):
    """A lane beside a ramp mouth shares one wall with it (Guillaume, 2026-12-12: "pull the common
    wall a bit further, but the shared wall should be kept shared"): the ramp's mouth wall on the
    lane's side reaches `pull` cm further towards the flippers, and the lane's wall on that side
    starts where it meets that wall instead of crossing it."""
    rid = str(t["share"])
    rs = b.spec["ramps"][b.ramp_ids.index(rid)]
    m, dv, hw = rs["mouth"], norm(rs["dir"]), rs["half"]
    pull = float(t.get("pull", 3.0))
    pv = perp(dv)
    tm = b.track_geo[name][0]
    sd = 1 if dot(sub(tm, m), pv) > 0 else -1               # the side of the ramp the lane is on
    w0 = add(sub(m, mul(dv, 3.0 + pull)), mul(pv, sd * hw))   # the shared wall, pulled down
    w1 = add(add(m, mul(dv, 5.0)), mul(pv, sd * hw))
    best = None
    for ri, fi in b.track_walls[name]:
        pts = b.spec["rails"][ri]
        for k in range(len(pts) - 1):
            x = seg_hit(w0, w1, pts[k], pts[k + 1])
            if x is not None:
                best = (ri, fi, k, x)
                break
        if best:
            break
    if best is None:
        # the walls don't cross: the lane's wall nearest the mouth wall reaches over to meet it
        cand = []
        for ri, fi in b.track_walls[name]:
            p0 = b.spec["rails"][ri][0]
            u = max(0.0, min(1.0, dot(sub(p0, w0), sub(w1, w0)) / dot(sub(w1, w0), sub(w1, w0))))
            q = add(w0, mul(sub(w1, w0), u))
            cand.append((dist(p0, q), ri, fi, q))
        dd, ri, fi, q = min(cand)
        b.must(dd < 4.0, f"Track {name} shares a wall", f"its wall is {dd:.1f} cm from ramp {rid}'s mouth wall")
        # join: foot: it meets the shared wall at its foot, leaving no pocket below the joint
        best = (ri, fi, -1, w0 if t.get("join") == "foot" else q)
    ri, fi, k, x = best
    pts = [[round(x[0], 2), round(x[1], 2)]] + b.spec["rails"][ri][k + 1:]
    b.spec["rails"][ri] = pts
    kind, nm, segs, r = b.floor[fi]
    b.floor[fi] = (kind, nm, [(tuple(pts[i]), tuple(pts[i + 1])) for i in range(len(pts) - 1)], r)
    # the game's board.gd measures its mouth sides with dir.orthogonal(), the other way round
    ext = rs.setdefault("mouth_back_ext", [0.0, 0.0])
    ext[0 if sd == 1 else 1] = pull
    b.solid("wall", f"ramp {rid} mouth", [w0, add(sub(m, mul(dv, 3.0)), mul(pv, sd * hw))], 0.4)
    b.ok(True, f"Track {name} shares a wall", f"one wall with ramp {rid}'s mouth, {pull:.0f} cm further down")


def seg_hit(a, b_, c, d):
    """Where segments ab and cd cross, or None."""
    r, s_ = sub(b_, a), sub(d, c)
    den = r[0] * s_[1] - r[1] * s_[0]
    if abs(den) < 1e-9:
        return None
    q = sub(c, a)
    tt = (q[0] * s_[1] - q[1] * s_[0]) / den
    uu = (q[0] * r[1] - q[1] * r[0]) / den
    if 0.0 <= tt <= 1.0 and 0.0 <= uu <= 1.0:
        return add(a, mul(r, tt))
    return None


def _filled(b, sa, sb, ra=0.0, rb=0.0):
    """Whether the narrowest spot between two parts lies inside a solid block (ra, rb: the parts'
    radii, so a pop's gap is measured from its rim, not its centre)."""
    def samples(segs):
        out = []
        for a, c in segs:
            for k in range(9):
                out.append(add(a, mul(sub(c, a), k / 8.0)))
        return out
    pa, pb = samples(sa), samples(sb)
    d, p, q = min((dist(p, q), p, q) for p in pa for q in pb)
    m = add(p, mul(sub(q, p), (ra + (d - ra - rb) / 2) / d)) if d > 0 else p
    for bl in b.spec.get("blocks", []):
        poly = bl["pts"]
        inside = False
        for k in range(len(poly)):
            (x1, y1), (x2, y2) = poly[k], poly[(k + 1) % len(poly)]
            if (y1 > m[1]) != (y2 > m[1]) and m[0] < x1 + (m[1] - y1) * (x2 - x1) / (y2 - y1):
                inside = not inside
        if inside:
            return True
    return False


def _pinches(b):
    sol = b.floor
    worst = None
    for i in range(len(sol)):
        for j in range(i + 1, len(sol)):
            gi, gj = sol[i], sol[j]
            if gi[0] == gj[0] == "flipper":
                continue   # two flippers' tips: they move (the gap between them is the drain)
            if gi[1] == gj[1] or {gi[1], gj[1]} <= {"upper flipper", "upper flipper pivot", "upper feed guide"}:
                continue
            if gi[1].split(" (")[0] == gj[1].split(" (")[0]:
                continue
            g = min(segseg(a, c, e, f) for a, c in gi[2] for e, f in gj[2]) - gi[3] - gj[3]
            if 0.2 < g < PART_GAP and _filled(b, gi[2], gj[2], gi[3], gj[3]):
                continue   # a solid block fills the gap
            bk = gj if gi[0] == "bumper" else gi if gj[0] == "bumper" else None
            if bk and bk[1].startswith("block ") and (b.d.get("blocks") or {}).get(bk[1][6:], {}).get("under_ramp"):
                continue   # it only carries a ramp's floor side on: a ball against a pop is kicked out
            if 0.2 < g < PART_GAP and (worst is None or g < worst[0]):
                worst = (g, gi[1], gj[1])
            other = gj if gi[0] == "flipper" else gi
            if "flipper" in (gi[0], gj[0]) and g < -0.1 and other[0] != "flipper" and not other[1].startswith("block "):
                # Guillaume, 2026-12-12: "the upper flipper that is within a wall. That's strange."
                b.must(False, "Flippers clear of walls", f"the {gi[1]} and the {gj[1]} overlap by {-g:.1f} cm")
            if "bumper" in (gi[0], gj[0]) and g < -0.05:
                # a pop bumper never stands in a wall (2026-12-12: a zone wall drawn through a pop passed)
                b.must(False, "Pops clear of walls", f"the {gi[1]} and the {gj[1]} overlap by {-g:.1f} cm")
    for p, name in b.dives:
        room, by = min((min(segseg(p, p, e, f) for e, f in g[2]) - g[3], g[1]) for g in sol)
        b.must(room >= BALL / 2 + 0.3, "Dive landing", f"{room:.1f} cm from ({p[0]:.0f}, {p[1]:.0f}), {name}, to the {by} (a ball fits with .3 to spare)")
    b.must(worst is None, "No pinch gaps", "every gap between floor parts is closed or wider than a ball" if worst is None
           else f"{worst[0]:.1f} cm between the {worst[1]} and the {worst[2]}: close it or open it to a ball")



# ------------------------------------------------------------------ floor tracks, spinners
TRACK_WIDTH = 4.4             # a floor track's default clear width (>= LANE_MIN)
TRACK_R_WANT = 12.0
TRACK_LEAD = 5.0              # straight walls behind a fed track's mouth before the first turn


def _track(b, name, t):
    """A floor track (a lane between two guide walls, like L'Étage on Le Passage) drawn along a
    centre line: mouth, via points, end. `from` (L, R or U) is the flipper that shoots it: the
    mouth then faces that flipper. `to` says where it hands the ball on (see _ends)."""
    w = float(t.get("width", TRACK_WIDTH))
    b.must(w >= LANE_MIN, f"Track {name} width", f"{w:.1f} cm clear (needs >= {LANE_MIN:.1f})")
    half = w / 2 + WALL_R
    mouth = cell(t["mouth"])
    pts = [mouth]
    feeder = t.get("from")
    first = 0.0
    if feeder:
        tip = _tip(b, feeder)
        face = norm(sub(mouth, tip))
        dirv = norm(cell(t["dir"])) if "dir" in t else face
        off = math.degrees(math.acos(max(-1.0, min(1.0, dot(dirv, face)))))
        b.must(off <= 25.0, f"Track {name} faces its flipper", f"mouth turned {off:.0f} deg from flipper {feeder}'s line (max 25)")
        lead = float(t.get("lead", TRACK_LEAD))
        pts.append(add(mouth, mul(dirv, lead)))
        first = lead * 0.5
        b.shots.append((f"track {name}", tip, mouth))
    pts += [cell(p) for p in t.get("via", [])] + [cell(p) for p in t.get("end", [])]
    rmin = max(6.0, half + 4.0)      # the inner wall still turns at >= 4 cm (a rail's minimum)
    if t.get("curve") == "bezier":
        off = 2 if feeder else 1
        arms = {off + k: cell(a_) for k, a_ in enumerate(t.get("arms", [])) if a_ is not None and off + k < len(pts)}
        path, used, tight, ctl = bezier(pts, arms, f"Track {name}", lead_dir=norm(sub(pts[1], pts[0])) if feeder else None)
        b.bez[f"tracks.{name}"] = ctl[off:]
        b.must(used >= rmin - 0.05, f"Track {name} curves",
               f"tightest turn only fits a {used:.1f} cm radius at {fmt(tight)} (needs >= {rmin:.1f}): shorten its arms or move the points apart")
        b.ok(True, f"Track {name} curves", f"tightest turn {min(used, 99):.1f} cm (needs >= {rmin:.1f})")
    else:
        path, used = rounded(pts, float(t.get("r", TRACK_R_WANT)), rmin, f"Track {name}", first)
        b.ok(True, f"Track {name} curves", f"centre line turns at >= {min(used, 99):.1f} cm (needs >= {rmin:.1f}): no corners")
    walls = ([], [])
    for k, p in enumerate(path):
        a, c = path[max(0, k - 1)], path[min(len(path) - 1, k + 1)]
        n = perp(norm(sub(c, a)))
        walls[0].append(add(p, mul(n, half)))
        walls[1].append(sub(p, mul(n, half)))
    # flare: {right: cm, len: cm} opens that side of the mouth outward, easing back over `len`
    # (Guillaume, 2026-12-12: open the back lane entrance on the right "to cover the flipper")
    fl = t.get("flare") or {}
    if fl:
        flen, acc = float(fl.get("len", 5.0)), 0.0
        for k in range(len(path)):
            if k:
                acc += dist(path[k - 1], path[k])
            u = max(0.0, 1.0 - acc / flen)
            e = u * u * (3 - 2 * u)
            a, c = path[max(0, k - 1)], path[min(len(path) - 1, k + 1)]
            n = perp(norm(sub(c, a)))
            walls[0][k] = add(walls[0][k], mul(n, e * float(fl.get("left", 0.0))))
            walls[1][k] = sub(walls[1][k], mul(n, e * float(fl.get("right", 0.0))))
    for side, wl in zip(("left", "right"), walls):
        if t.get("walls", "both") not in ("both", side):
            continue
        thin = wl[::2] + ([wl[-1]] if len(wl) % 2 == 0 else [])
        if t.get("fine"):
            # every point of the wall (Guillaume, 2026-12-21, CARREFOUR: "check the ride smoothness"):
            # on a tight bend the halved wall has 2 cm facets whose corners knock the ball off line
            thin = list(wl)
        if side in t.get("wall_end", {}):
            # the wall stops at that height (`wall_end: {right: y}`): CARREFOUR's middle lane, where
            # balls trapped beside the ramp's low climb drain back into the lane
            top = float(t["wall_end"][side])
            thin = [p for p in thin if p[1] <= top]
        b.spec.setdefault("rails", []).append([[round(p[0], 2), round(p[1], 2)] for p in thin])
        b.solid("wall", f"track {name} wall", thin, WALL_R)
        b.track_walls.setdefault(name, []).append((len(b.spec["rails"]) - 1, len(b.floor) - 1))
    for p in path:
        right = (W + 4.0 if p[1] >= SHOOTER_TOP + half else W) - half   # the shooter column opens above its wall
        if not (half <= p[0] <= right and p[1] <= arch_y(p[0]) - half + 0.01):
            b.must(False, f"Track {name} inside the cabinet", f"its wall leaves the table at {fmt(p)}")
            break
    b.tracks.append((f"track {name}", "floor", path, None, w / 2, []))
    b.track_geo[name] = path
    b.ends.append((f"track {name}", path[-1], t.get("to")))
    if t.get("to"):
        b.chains.append((f"track {name}", str(t["to"]), path[-1]))
    if t.get("sensor", True):
        # a lane switch across the mouth, so the game scores the shot
        m = path[min(len(path) - 1, 3)]
        d = norm(sub(path[min(len(path) - 1, 4)], path[min(len(path) - 1, 2)]))
        n = perp(d)
        b.spec.setdefault("sensors", []).append({"a": [round(v, 2) for v in add(m, mul(n, w / 2))],
                                                 "b": [round(v, 2) for v in sub(m, mul(n, w / 2))],
                                                 "kind": "orbit", "id": 2})


def _tip(b, feeder):
    """The point a flipper shoots from: a main flipper's tip at rest, or the middle of an upper
    flipper's sweep (U, U1 = the first upper flipper, U2 the second...)."""
    if feeder in ("L", "R"):
        return b.tips[feeder]
    k = int(feeder[1:] or 1) - 1
    sw = b.sweeps[k]
    return sw[1][len(sw[1]) // 2]


def _spinner(b, sp):
    """A spinner across a lane: `at` its centre, `along` the lane's direction, `w` its width.
    The game scores it as a spinner switch and draws a blade hanging across the lane."""
    c = cell(sp["at"])
    d = norm(cell(sp.get("along", [0, 1])))
    n = perp(d)
    w = float(sp.get("w", 4.0))
    b.spec.setdefault("sensors", []).append({"a": [round(v, 2) for v in add(c, mul(n, w / 2))],
                                             "b": [round(v, 2) for v in sub(c, mul(n, w / 2))],
                                             "kind": "spinner", "id": 0})
    b.ok(True, "Spinner", f"at {fmt(c)}: a blade across the lane, {w:.1f} cm wide")


# ------------------------------------------------------------------ shot lines and track ends
def _shot_lines(b):
    """A shot's straight line from its flipper's tip to the mouth is clear of floor parts by a
    ball's radius (the ball's centre travels on it). A warning, not a refusal: flippers fan."""
    for name, tip, mouth in b.shots:
        a = add(tip, mul(norm(sub(mouth, tip)), 2.0))
        e = sub(mouth, mul(norm(sub(mouth, tip)), 1.5))
        hit = None
        for kind, pname, segs, rr in b.floor:
            if kind == "flipper" or pname.startswith(name.split(" from ")[0]):
                continue
            g = min(segseg(a, e, p, q) for p, q in segs) - rr - BALL / 2
            if g < 0 and (hit is None or g < hit[0]):
                hit = (g, pname)
        b.ok(hit is None, f"{name[0].upper() + name[1:]} shot line", "clear from the flipper tip to the mouth" if hit is None
             else f"the {hit[1]} stands in the way: move it or the mouth")


def _ends(b):
    """Every track end hands the ball on to something: `to:` names it and the end must reach it.
    to: inlane L|R, flipper L|R, upper N, pops, scoop, lanes (top lanes), track X, ramp X, or
    open (said on purpose: the track opens into a zone)."""
    sp = b.spec
    for name, end, to in b.ends:
        rule = f"{name[0].upper() + name[1:]} end"
        if not to:
            b.ok(False, rule, f"ends at {fmt(end)} in the open: connect it (`to:` inlane, flipper, pops, scoop, a track...)")
            continue
        to = str(to)
        d, what = None, to
        if to.startswith("upper"):
            k = int(to.split()[-1]) - 1 if to.split()[-1].isdigit() else 0
            fl = ([sp["upper"]] if "upper" in sp else []) + sp.get("flippers", [])
            if k < len(fl):
                d = dist(end, tuple(fl[k]["pivot"])) - 5.0
        elif to.startswith("flipper"):
            piv = b.flipper[0] if to.endswith("L") else mirror(b.flipper[0])
            d = dist(end, piv) - 9.0
        elif to.startswith("inlane"):
            x = b.inlane_x if to.endswith("L") else W - b.inlane_x
            d = dist(end, (x, b.inlane_top)) - 6.0
        elif to == "pops" and sp.get("bumpers"):
            d = min(dist(end, tuple(p)) for p in sp["bumpers"]) - BUMPER_R - 9.0
        elif to == "scoop" and "scoop" in sp:
            d = dist(end, tuple(sp["scoop"]["p"])) - 5.0
        elif to == "lanes" and "lanes" in sp:
            g = sp["lanes"]["guides"]
            d = max(0.0, min(g) - 4 - end[0], end[0] - max(g) - 4) + max(0.0, sp["lanes"]["y0"] - 6 - end[1])
        elif to.startswith(("track ", "ramp ")):
            other = [t for t in b.tracks if t[0] == to]
            if other:
                d = min(dist(end, p) for p in other[0][2]) - other[0][4] - 1.0
        elif to == "open":
            b.ok(True, rule, "opens into the playfield on purpose")
            continue
        if d is None:
            b.ok(False, rule, f"`to: {to}` names nothing on this board")
        else:
            b.ok(d <= 0.0, rule, f"reaches {what}" if d <= 0 else f"stops {d:.1f} cm short of {what}")

def main(src, out=None):
    desc = yaml.safe_load(open(src))
    try:
        b = compile_board(desc)
    except Refused as e:
        print("REFUSED:", e)
        return None
    for ok, rule, detail in b.checks:
        print(("  ok  " if ok else "  BAD ") + rule + ": " + detail)
    if out is None:
        out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(src))), b.spec["id"] + ".json")
    json.dump(b.spec, open(out, "w"), indent=1, ensure_ascii=False)
    print("wrote", out)
    return b


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
