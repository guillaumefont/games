"""Draws tools/shot_map.gd's shots on the table: one panel per flipper, each shot coloured by
what it reaches first. Usage: python3 tools/shot_map.py out_dir  (writes out_dir/shot-map.png)"""
import json
import sys
from PIL import Image, ImageDraw, ImageFont

out = sys.argv[1]
board = Image.open(f"{out}/board.png").convert("RGB").crop((0, 128, 720, 1560))
shots = json.load(open(f"{out}/shots.json"))
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
f_t = ImageFont.truetype(FONT, 30)
f_l = ImageFont.truetype(FONT, 20)
COL = {"ramp0": "#e0442b", "ramp1": "#e0442b", "ramp_fail0": "#f0a030", "ramp_fail1": "#f0a030",
       "orbit": "#7b3fbf", "spinner": "#7b3fbf", "scoop": "#1f8a5c", "drop": "#2266cc",
       "standup": "#2266cc", "bumper": "#9a9a9a", "lane": "#9a9a9a", "none": "#555555"}
NAMES = [("ramp made", "#e0442b"), ("ramp, rolled back", "#f0a030"), ("orbit / spinner", "#7b3fbf"),
         ("la caisse (saucer)", "#1f8a5c"), ("croissants / la carte", "#2266cc"),
         ("cups / lanes", "#9a9a9a"), ("nothing", "#555555")]


def col(h):
    for k, c in COL.items():
        if h == k or h.startswith(k):
            return c
    return "#555555"


W, H = board.size
panels = []
for fl in (1, 2, 3):
    im = board.copy()
    d = ImageDraw.Draw(im, "RGBA")
    made = 0
    for s in shots:
        if s["flipper"] != fl or not s["pts"]:
            continue
        pts = [(x, y - 128) for x, y in s["pts"]]
        c = col(s["hit"])
        d.line(pts, fill=c + "c0", width=4 if s["hit"] != "none" else 2)
        if s["hit"].startswith("ramp") and "fail" not in s["hit"]:
            made += 1
    total = sum(1 for s in shots if s["flipper"] == fl)
    d.rectangle((0, 0, W, 52), fill="#fbf6ecee")
    d.text((14, 10), f"Flipper {fl}: {made}/{total} shots make a ramp", font=f_t, fill="#33415a")
    panels.append(im)
legend_h = 70
img = Image.new("RGB", (W * 3 + 40, H + legend_h), "#fbf6ec")
for i, p in enumerate(panels):
    img.paste(p, (i * (W + 20), 0))
d = ImageDraw.Draw(img)
x = 20
for name, c in NAMES:
    d.rectangle((x, H + 25, x + 28, H + 45), fill=c)
    d.text((x + 36, H + 23), name, font=f_l, fill="#33415a")
    x += 60 + int(d.textlength(name, font=f_l))
img.save(f"{out}/shot-map.png")
