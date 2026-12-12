"""Writes starters.json, the boards the editor can start from: a blank 48 x 107 table (the model's
bottom and two orbits), every described board in boards/src/, and every other board in the game
(boards/*.json with no description), converted to a description as closely as the model allows:
ramps become Bezier ramps through their path, walls rails, plus pops, targets, bank, scoop, top
lanes, orbits and the upper flipper. What the model has no word for is listed in `lost`. Run after a
board changes:

    python3 tools/editor/starters.py
"""
import glob, json, os, sys
import yaml

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "model"))
import assist

here = os.path.dirname(os.path.abspath(__file__))
src = os.path.join(here, "..", "..", "boards", "src")
blank = {"board": {"id": "my_board", "name": "MY BOARD", "about": "Drawn in the board editor · 48 x 107 cm"},
         "table": {"length": 107},
         "bottom": {"inlane": 4.2, "outlane": 3.75, "top": 34},
         "orbits": {"left": {"guide": 5.4, "from": 46, "to": 80, "gate": True, "name": "LEFT ORBIT"},
                    "right": {"guide": 42.6, "from": 46.8, "to": 80, "gate": False, "name": "RIGHT ORBIT"}}}
out = [{"id": "blank", "title": "Blank table (48 x 107)", "desc": blank}]
def _r(v, k=1):
    return round(float(v), k)


def _pt(p):
    return [_r(p[0]), _r(p[1])]


def _thin(pts, every):
    """Points every `every` cm along a polyline, its ends kept."""
    out, acc = [pts[0]], 0.0
    for a, c in zip(pts, pts[1:]):
        acc += ((c[0] - a[0]) ** 2 + (c[1] - a[1]) ** 2) ** 0.5
        if acc >= every:
            out.append(c)
            acc = 0.0
    if out[-1] != pts[-1]:
        if len(out) > 1 and ((out[-1][0] - pts[-1][0]) ** 2 + (out[-1][1] - pts[-1][1]) ** 2) ** 0.5 < every * 0.5:
            out[-1] = pts[-1]
        else:
            out.append(pts[-1])
    return out


def from_spec(sp, title):
    """A game board's spec (boards/<id>.json) as an editor description."""
    length = float(sp.get("length", 128))
    d = {"board": {"id": sp["id"], "name": sp.get("name", sp["id"]).upper(),
                   "about": (sp.get("about") or "") + " · imported from the game into the editor"},
         "table": {"length": length}, "bottom": {"inlane": 4.2, "outlane": 3.75, "top": 34}}
    lost = []
    orbits = {}
    for o in sp.get("orbits") or []:
        side = o.get("side", "left")
        orbits[side] = {"guide": _r(o.get("guide_x", 5.4 if side == "left" else 42.6)),
                        "from": _r(o.get("y0", 46)), "to": _r(o.get("y1", 80)), "gate": side == "left",
                        "name": ("LEFT" if side == "left" else "RIGHT") + " ORBIT"}
    if orbits:
        d["orbits"] = orbits
    u = sp.get("upper")
    if isinstance(u, dict) and "pivot" in u:
        d["upper"] = {"pivot": _pt(u["pivot"]), "side": "right" if u.get("right") else "left",
                      "length": _r(u.get("len", 6.0)), "rest": _r(u.get("rest", -30)), "up": _r(u.get("up", 28))}
    ramps = {}
    for i, rm in enumerate(sp.get("ramps") or []):
        path = [p[:2] for p in rm.get("path") or []]
        if len(path) < 3:
            continue
        pts = _thin(path, 12.0)
        fl = rm.get("flipper")
        frm = "R" if fl == 1 else "L" if fl == 0 else ("R" if path[0][0] < 24 else "L")
        r = {"name": str(rm.get("name") or f"RAMP {chr(65 + i)}"), "from": frm, "mouth": _pt(path[0]),
             "dir": [_r(rm["dir"][0], 3), _r(rm["dir"][1], 3)] if rm.get("dir") else None,
             "kind": "wire" if rm.get("wire") or rm.get("kind") == "wire" else "plastic>wire",
             "curve": "bezier", "via": [_pt(p) for p in pts[1:-1]], "exit": [_pt(pts[-1])],
             "peak": _r(max(p[2] for p in rm["path"] if len(p) > 2) or 6.5)}
        if r["dir"] is None:
            del r["dir"]
        ramps[chr(65 + i)] = r
    if ramps:
        d["ramps"] = ramps
    rails = {}
    for i, w in enumerate((sp.get("rails") or []) + [w.get("pts") for w in sp.get("walls") or [] if isinstance(w, dict)]):
        if not w or len(w) < 2:
            continue
        rails[f"w{i + 1}"] = {"pts": [_pt(p) for p in _thin(w, 6.0)]}
    if rails:
        d["rails"] = rails
    if sp.get("bumpers"):
        d["pops"] = [_pt(p) for p in sp["bumpers"]]
    ln = sp.get("lanes")
    if isinstance(ln, dict) and ln.get("guides"):
        d["lanes"] = {"guides": [_r(g) for g in ln["guides"]], "y": [_r(ln.get("y0", 109)), _r(ln.get("y1", 116))]}
    st = {}
    for i, t in enumerate(sp.get("standups") or []):
        st[f"t{i + 1}"] = {"at": _pt(t["c"]), "facing": [_r(t["n"][0], 2), _r(t["n"][1], 2)]}
    if st:
        d["standups"] = st
    banks = sp.get("banks") or []
    if banks:
        k = banks[0]
        d["bank"] = {"at": _pt(k["c"]), "facing": [_r(k["n"][0], 2), _r(k["n"][1], 2)], "count": int(k.get("count", 3)), "w": _r(k.get("w", 3.2))}
        if len(banks) > 1:
            lost.append(f"{len(banks) - 1} more drop bank(s)")
    sc = sp.get("scoop")
    if isinstance(sc, dict) and "p" in sc:
        d["scoop"] = {"at": _pt(sc["p"])}
    known = {"about", "id", "name", "length", "orbits", "upper", "ramps", "rails", "walls", "bumpers", "lanes",
             "standups", "banks", "scoop", "pattern", "archetype", "fitness", "metrics", "seed", "shots", "lower",
             "corner", "corner_r", "shooter_top", "sensors", "deflectors"}
    for k in sorted(sp):
        if k not in known and sp[k]:
            lost.append(k.replace("_", " "))
    # the ramps keep the game's shape: their arms are written out (the model's defaults), so the
    # editor's auto-smoothing treats them as shaped by hand and only reports what is too tight
    if ramps:
        import zmodel as zm
        b = zm.compile_board(d, lenient=True)
        for n, r in ramps.items():
            ctl = b.bez.get(f"ramps.{n}")
            if ctl:
                r["arms"] = [[_r(a[0], 2), _r(a[1], 2)] for _, a in ctl[:len(r["via"]) + len(r["exit"])]]
    return {"id": sp["id"], "title": title + " (imported)", "desc": d, "lost": lost}


described = set()
# drafts: boards being designed in a thread, not in the game yet (tools/editor/drafts/*.yaml)
for p in sorted(glob.glob(os.path.join(src, "*.yaml")) + glob.glob(os.path.join(here, "drafts", "*.yaml"))):
    if p.endswith(".sketch.yaml"):
        continue
    d = yaml.safe_load(open(p))
    d.setdefault("table", {}).setdefault("length", 128)
    described.add(d["board"]["id"])
    out.append({"id": d["board"]["id"], "title": d["board"]["name"].title(), "desc": d})
# every other board in the game, converted from its spec
for p in sorted(glob.glob(os.path.join(src, "..", "*.json"))):
    sp = json.load(open(p))
    if sp.get("id") in described:
        continue
    st = from_spec(sp, str(sp.get("name", sp.get("id"))).title())
    # smooth it here once (assist.py, as the editor would on opening), so opening it on a phone is quick
    for _ in range(4):
        r = json.loads(assist.run(json.dumps(st["desc"])))
        st["desc"] = r["desc"]
        if not r["fixes"]:
            break
    out.append(st)
json.dump(out, open(os.path.join(here, "starters.json"), "w"), ensure_ascii=False, indent=1)
print("wrote", len(out), "starters")
