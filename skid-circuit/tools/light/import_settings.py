#!/usr/bin/env python3
"""How Godot should take in light/: run after bake.py made a picture that wasn't there before, then --import.
The light keeps its smooth steps (lossy WebP, never the phones' block compression); the sky's has mipmaps, for its blurred reads; the
shapes' shading is plain bytes."""
import glob, os

LIGHT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "light")
TEXTURE = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://light/%s"

[params]

compress/mode=1
compress/lossy_quality=%s
mipmaps/generate=%s
detect_3d/compress_to=0
"""
IMAGE = """[remap]

importer="image"
type="Image"

[deps]

source_file="res://light/%s"

[params]

"""
for f in sorted(glob.glob(LIGHT + "/*.webp") + glob.glob(LIGHT + "/*.png")):
    if not os.path.exists(f + ".import"):
        name = os.path.basename(f)
        text = IMAGE % name if name.endswith(".png") else TEXTURE % (name, *(("0.85", "true") if "_sky" in name else ("0.6", "false")))
        open(f + ".import", "w").write(text)
