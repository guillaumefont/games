#!/bin/bash
# After bake.py, when the mountain, the houses or the trees have changed: the dotted lines, then the shadows and the light on the trees.
#   bash tools/mountain/light.sh       (from carre/; needs godot and xvfb; about five minutes)
set -e
T=${TMPDIR:-/tmp}
python3 tools/mountain/paint.py
godot --headless --path . --script tools/nets.gd
godot --headless --path . --script tools/furnish.gd
# as many trees as there are now, or the game doesn't start
python3 -c "import os;n=os.path.getsize('assets/mountain/things.bin');import json;t=json.load(open('assets/mountain/mountain.json'))['trees'];f='assets/mountain/tree_stand.bin'
if os.path.getsize(f)!=3*t: open(f,'wb').write(b'\xc8'*3*t)"
rm -f $T/built.bin
xvfb-run -a godot --audio-driver Dummy --rendering-driver opengl3 --path . --script tools/buildings.gd -- $T/built.bin
godot --headless --path . --script tools/trees.gd -- $T/trees.bin $T/stands.bin
python3 tools/mountain/shadows.py $T/built.bin $T/trees.bin $T/stands.bin
python3 tools/mountain/trees.py $T/trees.bin
godot --headless --path . --script tools/stands.gd
echo ALLDONE
