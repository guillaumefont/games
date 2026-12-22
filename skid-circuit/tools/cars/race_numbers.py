#!/usr/bin/env python3
"""Draws cars/numbers.png: every race number of View3D.NUMBERS in a white roundel, 6 x 5 cells."""
import re
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent.parent
CELL, BIG = 128, 4
nums = re.search(r"const NUMBERS := \[(.*?)\]", (ROOT / "scripts/view3d.gd").read_text()).group(1).split(", ")
sheet = Image.new("RGBA", (CELL * 6, CELL * 5), (246, 244, 236, 0))
for k, n in enumerate(nums):
    c = CELL * BIG
    im = Image.new("RGBA", (c, c), (246, 244, 236, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((c * 0.04, c * 0.04, c * 0.96, c * 0.96), fill=(246, 244, 236, 255))
    font = ImageFont.truetype(str(ROOT / "fonts/ChakraPetch-Bold.ttf"), int(c * (0.78 if len(n) == 1 else 0.62)))
    d.text((c / 2, c / 2), n, font=font, anchor="mm", fill=(24, 26, 31, 255))
    sheet.paste(im.resize((CELL, CELL), Image.LANCZOS), (k % 6 * CELL, k // 6 * CELL))
sheet.save(ROOT / "cars/numbers.png")
