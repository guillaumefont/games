"""The piste map on the boards by the lifts: python3 tools/mountain/board.py <the open map, 1440x2880, without its buttons>."""
import os, sys
from PIL import Image, ImageDraw, ImageFont

here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../..")
im = Image.open(sys.argv[1]).convert("RGB").crop((0, 720, 1410, 2110))
o = Image.new("RGB", (1024, 1024), (222, 232, 244))
o.paste(im.resize((960, 960 * im.height // im.width), Image.LANCZOS), (32, 78))
d = ImageDraw.Draw(o)
d.rectangle((0, 0, 1024, 92), fill=(29, 58, 92))
f = ImageFont.truetype(os.path.join(here, "fonts/Inter-Variable.ttf"), 58)
f.set_variation_by_axes([32, 800] if len(f.get_variation_axes()) > 1 else [800])
d.text((34, 12), "PISTE MAP", font=f, fill=(255, 255, 255))
for i, c in enumerate(((30, 33, 40), (224, 69, 58), (47, 111, 224))):
    d.ellipse((956 - 62 * i, 24, 1000 - 62 * i, 68), fill=c, outline=(255, 255, 255), width=4)
o.save(os.path.join(here, "assets/mountain/board.bin"), "WEBP", quality=80)
o.save("/tmp/s/panel.png")
