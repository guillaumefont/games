"""Draws the labelled board map from tools/board_map.gd's output: numbered badges on the table
and a legend with the element names (and their names in the code).
Usage: python3 tools/board_map.py out_dir   (writes out_dir/board-map.png)"""
import json
import sys
from PIL import Image, ImageDraw, ImageFont

out = sys.argv[1]
board = Image.open(f"{out}/board.png").convert("RGB")
pts = json.load(open(f"{out}/points.json"))
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
REG = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
f_badge = ImageFont.truetype(FONT, 20)
f_name = ImageFont.truetype(FONT, 24)
f_code = ImageFont.truetype(REG, 18)
f_title = ImageFont.truetype(FONT, 34)

W, H = board.size
legend_w = 560
img = Image.new("RGB", (W + legend_w, H), "#fbf6ec")
img.paste(board, (0, 0))
d = ImageDraw.Draw(img)
red, green, navy = "#d3543f", "#2f7a5b", "#33415a"
for i, p in enumerate(pts, 1):
    x, y = p["x"], p["y"]
    r = 16
    d.ellipse((x - r, y - r, x + r, y + r), fill=red, outline="white", width=3)
    d.text((x, y), str(i), font=f_badge, fill="white", anchor="mm")
x0 = W + 30
d.text((x0, 40), "Zinc board map", font=f_title, fill=green)
row = (H - 140) / len(pts)
for i, p in enumerate(pts, 1):
    y = 110 + (i - 1) * row
    d.ellipse((x0, y, x0 + 32, y + 32), fill=red)
    d.text((x0 + 16, y + 16), str(i), font=f_badge, fill="white", anchor="mm")
    d.text((x0 + 46, y - 1), p["name"], font=f_name, fill=navy)
    d.text((x0 + 46, y + 27), p["code"], font=f_code, fill="#8a8170")
img.save(f"{out}/board-map.png")
