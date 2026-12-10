"""Plan view of a generated board: python3 tools/board_plan.py dump.json out.png
Walls grey, ramps blue by height, the measured flips coloured by the shot they make."""
import json, sys, colorsys
from PIL import Image, ImageDraw, ImageFont

d = json.load(open(sys.argv[1]))
S = 12          # px per cm
W, H = 52, 130
img = Image.new("RGB", (W * S + 40, H * S + 40), "#f6efe4")
dr = ImageDraw.Draw(img, "RGBA")
def P(x, y): return (20 + x * S, 20 + (H - 2 - y) * S)

shots = sorted({f["shot"] for f in d["flips"] if f["shot"]})
pal = {}
for i, s in enumerate(shots):
    r, g, b = colorsys.hsv_to_rgb(i / max(1, len(shots)), 0.75, 0.85)
    pal[s] = (int(r * 255), int(g * 255), int(b * 255))
for f in d["flips"]:
    pts = [P(*p) for p in f["path"]]
    if len(pts) < 2: continue
    c = pal.get(f["shot"], (120, 120, 120))
    dr.line(pts, fill=c + ((150,) if f["shot"] else (35,)), width=2)
if len(sys.argv) > 3:
    only = sys.argv[3]
    for f in d["flips"]:
        if f["shot"] == only and len(f["tail"]) > 1:
            dr.line([P(*p) for p in f["tail"]], fill=(0, 0, 0, 90) if f["after"] == "control" else (220, 0, 0, 160), width=2)
for s in d["segs"]:
    if s[6] > 0: continue
    w = max(2, int(2 * max(s[4], 0.15) * S))
    col = {"sling": "#c0392b", "drop": "#e67e22", "standup": "#d35400", "gate": "#7f8c8d", "espresso": "#2c7a4b"}.get(s[5], "#3d3530")
    dr.line([P(s[0], s[1]), P(s[2], s[3])], fill=col, width=w)
for c in d["circles"]:
    x, y = P(c[0], c[1]); r = c[2] * S
    col = "#b0702a" if c[3] == "bumper" else "#3d3530"
    dr.ellipse([x - r, y - r, x + r, y + r], fill=col)
for ramp in d["ramps"]:
    for i in range(len(ramp) - 1):
        a, b = ramp[i], ramp[i + 1]
        z = (a[2] + b[2]) / 2
        dr.line([P(a[0], a[1]), P(b[0], b[1])], fill=(40, 90, 200, 110 + int(min(z, 7) * 20)), width=int(3.6 * S))
if d["scoop"]:
    x, y = P(*d["scoop"]); r = 1.25 * S
    dr.ellipse([x - r, y - r, x + r, y + r], fill="#222")
font = ImageFont.load_default(size=22)
y = 30
for k, sh in sorted(d["shots"].items()):
    c = pal.get(sh["shot"], (0, 0, 0))
    txt = "%s  flipper %s  window %.0f ms  ctrl %d/%d" % (sh["shot"], "LR"[sh["flipper"]], sh["window"], sh.get("control", 0), sh["n"])
    dr.text((30, y), txt, fill=c, font=font); y += 26
img.save(sys.argv[2])
