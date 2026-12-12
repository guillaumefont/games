"""The board editor's bridge to the model (tools/editor/index.html runs this in Pyodide, in a web
worker). No rules live here: every check is tools/model/zmodel.py's. This only

- compiles a description leniently (every broken rule at once, each tied to its part),
- smooths drawn tracks automatically: when zmodel refuses a corner (it can't take the minimum
  radius), drop the via point whose removal keeps the track closest to what was drawn, and try
  again, so the drawing ends as the sweeping curve the rules allow,
- hands the geometry back for drawing and snapping (spec, track centre lines, floor parts).
"""
import copy, json, math, re
import zmodel as zm

PARTS = {"ramps": ("via", zm._ramp), "tracks": ("via", zm._track), "rails": ("pts", zm._rail)}


def constants():
    return {"W": zm.W, "BALL": zm.BALL, "LANE_MIN": zm.LANE_MIN, "WALL_R": zm.WALL_R, "BUMPER_R": zm.BUMPER_R,
            "POP_GAP_MIN": zm.POP_GAP_MIN, "PART_GAP": zm.PART_GAP, "MOUTH_CENTRE_CLEAR": zm.MOUTH_CENTRE_CLEAR,
            "RAMP_R_MIN": zm.RAMP_R_MIN, "RAMP_STRAIGHT": zm.RAMP_STRAIGHT, "TRACK_WIDTH": zm.TRACK_WIDTH,
            "TRACK_LEAD": zm.TRACK_LEAD, "FLIP_L": zm.FLIP_L, "RAMP_HALF": zm.RAMP_HALF}


def _try(b, kind, name, part, i):
    fn = PARTS[kind][1]
    scratch = copy.copy(b)
    scratch.spec = copy.deepcopy(b.spec)
    scratch.checks, scratch.where, scratch.floor, scratch.tracks = [], [], list(b.floor), list(b.tracks)
    scratch.shots, scratch.ends, scratch.lenient = [], [], False
    try:
        if kind == "ramps":
            fn(scratch, name, part, i)
        else:
            fn(scratch, name, part)
        return None
    except zm.Refused as e:
        return str(e)
    except Exception as e:
        return f"{type(e).__name__}: {e}"


def _deviation(orig, pts):
    """How far a control polygon strays from the drawn one (max distance of the drawn corners)."""
    if len(pts) < 2:
        return 1e9
    segs = list(zip(pts[:-1], pts[1:]))
    return max(min(zm.seg_dist(tuple(p), tuple(a), tuple(c)) for a, c in segs) for p in orig)


def smooth(desc):
    """Drop via points until every corner takes zmodel's minimum radius. Returns the fixes made."""
    fixes = []
    b = zm.compile_board(desc, lenient=True)
    for kind, (key, _fn) in PARTS.items():
        for i, (name, part) in enumerate(list(desc.get(kind, {}).items())):
            for _ in range(12):
                err = _try(b, kind, name, part, i)
                if err and "plastic part" in err and float(part.get("plastic_to", 0.45)) > 0.16:
                    # the plastic can't take its tighter radius that far: switch to wire sooner
                    part["plastic_to"] = round(float(part.get("plastic_to", 0.45)) - 0.05, 2)
                    if not fixes or fixes[-1]["part"] != f"{kind}.{name}" or "wireform" not in fixes[-1]["what"]:
                        fixes.append({"part": f"{kind}.{name}", "what": "turns into a wireform sooner (wire takes tighter curves)"})
                    continue
                if err and "plastic part" in err:
                    part["kind"] = "wire"
                    part.pop("plastic_to", None)
                    fixes.append({"part": f"{kind}.{name}", "what": "became a wireform: its first turn is too tight for plastic"})
                    continue
                if not err or "only fits" not in err:
                    break
                if part.get("curve") == "bezier" and any(a_ is not None for a_ in part.get("arms") or []):
                    break          # shaped by hand: leave its points, the warning says which arm to ease
                pts = part.get(key, [])
                lo = 1 if kind == "rails" else 0          # a wall keeps its two ends
                hi = len(pts) - 1 if kind == "rails" else len(pts)
                if hi - lo < 1:
                    # no corner left to drop: a longer straight behind the mouth leaves room for the turn
                    if kind == "ramps" and float(part.get("lead", 14)) < 18:
                        part["lead"] = float(part.get("lead", 14)) + 3.0
                        fixes.append({"part": f"{kind}.{name}", "what": "smoothed: a longer straight behind the mouth so its first turn takes the minimum radius"})
                        continue
                    break
                orig = [zm.cell(p) for p in pts]
                best = None
                for k in range(lo, hi):
                    trial = dict(part)
                    trial[key] = pts[:k] + pts[k + 1:]
                    e2 = _try(b, kind, name, trial, i)
                    ok = not e2 or "only fits" not in e2
                    dev = _deviation(orig, [zm.cell(p) for p in trial[key]] or orig[:1])
                    score = (0 if ok else 1, dev)
                    if best is None or score < best[0]:
                        best = (score, k)
                k = best[1]
                gone = pts[k]
                part[key] = pts[:k] + pts[k + 1:]
                if part.get("arms"):
                    part["arms"] = part["arms"][:k] + part["arms"][k + 1:]
                fixes.append({"part": f"{kind}.{name}", "what": f"smoothed: dropped the corner at "
                              f"({zm.cell(gone)[0]:.0f}, {zm.cell(gone)[1]:.0f}) so every turn takes the minimum radius"})
    return fixes


def _bad(desc):
    b = zm.compile_board(desc, lenient=True)
    return b, [(rule, detail) for ok, rule, detail in b.checks if not ok]


def _severity(bad):
    """How badly the rules are broken, so small steps that help count even before a rule passes."""
    total = 0.0
    for rule, detail in bad:
        m = (re.search(r"reaches ([\d.]+) of ([\d.]+)", detail) or re.search(r"only ([\d.]+) cm apart in height \(needs >= ([\d.]+)", detail)
             or re.search(r"([\d.]+) cm high over .* \(needs >= ([\d.]+)", detail))
        total += 1.0 + (float(m.group(2)) - float(m.group(1)) if m else 5.0)
    return total


def heights(desc, b, bad):
    """Ramps that collide where they cross, or pass too low over the floor: try raising one of
    them or making it climb sooner (within zmodel's limits), keep whatever breaks the fewest rules."""
    fixes, changed = [], {}
    for _ in range(8):
        hit = set()
        for rule, detail in bad:
            if "apart in height" in detail or rule.endswith("clears the floor") or rule.endswith(" height"):
                hit |= set(re.findall(r"[Rr]amp ([A-Za-z0-9_]+)", rule))
        hit = [h for h in hit if h in desc.get("ramps", {})]
        if not hit:
            break
        best = None
        for rid in hit:
            r = desc["ramps"][rid]
            pk, cl = float(r.get("peak", 6.5)), float(r.get("climb", 0.13))
            for what, key, val in (("higher", "peak", min(11.0, pk + 1.0)), ("lower", "peak", max(4.5, pk - 1.0)),
                                   ("climbs sooner", "climb", min(zm.RAMP_CLIMB_MAX, cl + 0.015)),
                                   ("climbs later", "climb", max(0.08, cl - 0.015))):
                if abs(val - float(r.get(key, pk if key == "peak" else cl))) < 1e-6:
                    continue
                trial = copy.deepcopy(desc)
                trial["ramps"][rid][key] = round(val, 3)
                _b, tb = _bad(trial)
                score = _severity(tb)
                if best is None or score < best[0]:
                    best = (score, rid, key, round(val, 3), what, _b, tb)
        if best is None or best[0] >= _severity(bad) - 0.05:
            break
        _, rid, key, val, what, b, bad = best
        desc["ramps"][rid][key] = val
        changed.setdefault(rid, {})[key] = val
    for rid, kv in changed.items():
        fixes.append({"part": f"ramps.{rid}", "what": "height profile adjusted to clear what it crosses (" +
                      ", ".join(f"{k} {v}" for k, v in kv.items()) + ")"})
    return fixes, b


def run(desc_json):
    desc = json.loads(desc_json)
    fixes = smooth(desc)
    b, bad = _bad(desc)
    if any("apart in height" in d or r.endswith("clears the floor") for r, d in bad):
        more, b = heights(desc, b, bad)
        fixes += more
    checks = [{"ok": ok, "rule": rule, "detail": detail, "part": where}
              for (ok, rule, detail), where in zip(b.checks, b.where)]
    tracks = [{"name": n, "kind": k, "pts": [[round(p[0], 2), round(p[1], 2)] for p in pts[::2]],
               "half": h} for n, k, pts, z, h, over in b.tracks]
    floor = [{"kind": k, "name": n, "segs": [[list(a), list(c)] for a, c in segs], "r": r} for k, n, segs, r in b.floor]
    shots = []
    bad = {c["rule"].split(" shot line")[0].lower() for c in checks if c["rule"].endswith("shot line") and not c["ok"]}
    for name, tip, mouth in b.shots:
        shots.append({"name": name, "tip": list(tip), "mouth": list(mouth), "ok": name.lower() not in bad})
    return json.dumps({"desc": desc, "fixes": fixes, "spec": b.spec, "checks": checks, "tracks": tracks,
                       "floor": floor, "shots": shots, "L": zm.L,
                       "bez": {k: [[list(p), list(a)] for p, a in v] for k, v in b.bez.items()}})
