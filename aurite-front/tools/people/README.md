# People generator (preview)

Blender (bpy) scripts that build the rigged people in `godot/art/people/` from the MakeHuman CC0 base mesh, skeleton and targets.

- `build_dace.py`: briefing Dace -> `dace.glb`
- `build_units.py`: Trooper, Brute, Thrall -> `u_rifle.glb`, `u_brute.glb`, `u_thrall.glb`
- `render_e.py`: option E film frame (Cycles)

Needs the `bpy` pip module and a MakeHuman assets checkout (path set in `mh.py`).
