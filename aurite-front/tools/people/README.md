# People generator

Blender (`bpy` pip module) scripts that build the rigged people in `godot/art/people/` from the MakeHuman CC0 base mesh,
skeleton, targets and eye proxy (path set in `mh.py`). Everything is vertex coloured: alpha 0 = team paint, 0.5 = glow.

- `build_cast.py --who roe|quill|harrow|brann|vey|cantor <out.glb>`: briefing speakers (`cast.py`), face shapes open / wide / round / blink
- `build_dace.py <out.glb>`: Marshal Dace (`dace.py`)
- `roster.py <type>`: map infantry (`u_<type>.glb`): idle, walk, aim, fire; `build_units.py rifle|brute|thrall` for the first three
- `render_e.py`: a film-quality still (Cycles), not used in game

The game shows them on Medium and High graphics; Low keeps the light code-built figures.
