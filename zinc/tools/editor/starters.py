"""Writes starters.json, the boards the editor can start from: a blank 48 x 107 table (the model's
bottom and two orbits) and every described board in boards/src/. Run after a description changes:

    python3 tools/editor/starters.py
"""
import glob, json, os
import yaml

here = os.path.dirname(os.path.abspath(__file__))
src = os.path.join(here, "..", "..", "boards", "src")
blank = {"board": {"id": "my_board", "name": "MY BOARD", "about": "Drawn in the board editor · 48 x 107 cm"},
         "table": {"length": 107},
         "bottom": {"inlane": 4.2, "outlane": 3.75, "top": 34},
         "orbits": {"left": {"guide": 5.4, "from": 46, "to": 80, "gate": True, "name": "LEFT ORBIT"},
                    "right": {"guide": 42.6, "from": 46.8, "to": 80, "gate": False, "name": "RIGHT ORBIT"}}}
out = [{"id": "blank", "title": "Blank table (48 x 107)", "desc": blank}]
# drafts: boards being designed in a thread, not in the game yet (tools/editor/drafts/*.yaml)
for p in sorted(glob.glob(os.path.join(src, "*.yaml")) + glob.glob(os.path.join(here, "drafts", "*.yaml"))):
    if p.endswith(".sketch.yaml"):
        continue
    d = yaml.safe_load(open(p))
    if float(d.get("table", {}).get("length", 128)) != 107:
        continue        # the editor draws the real-proportions table
    out.append({"id": d["board"]["id"], "title": d["board"]["name"].title(), "desc": d})
json.dump(out, open(os.path.join(here, "starters.json"), "w"), ensure_ascii=False, indent=1)
print("wrote", len(out), "starters")
