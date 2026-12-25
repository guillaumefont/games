# Vehicle briefs

Each vehicle is modelled in Blender from its brief alone (Guillaume, 2026-12-25: "start building
3D models from scratch with a brief of what each car looks like"). The scripts are in
`tools/cars/` (`kit.py` holds the modelling helpers; one script per vehicle writes
`art/cars/<id>.glb`). Run one with Blender's Python module:

    pip install bpy        # in a venv; bpy 5.3 works on Python 3.13
    python tools/cars/pickup.py

then rerun `tools/bake_car_ao.gd`. `WorldView._modelled` loads the model: a sprung `body` mesh and a
`wheels` mesh, one surface per material name (paint, trim, glass, lamp, tail, tyre, rim, wood...),
which take the clean look's flat colours; `paint` is the player's colour.

House rules for every brief: matte flat colour, no decals or graphics, rounding only where it suits
the vehicle, flat glass set into the body (never puffy), pillars flowing into the roof.

## Pickup (Forest, default)

- **What it is:** a compact, honest work truck, the forest's everyman. Think of a small
  1980s-90s pickup drawn as a well-made toy: square-shouldered, friendly, built to haul logs.
- **Proportions:** about 150 long and 75 wide over the flares; a long flat bonnet, an upright
  single cab sitting a little behind the middle, an open bed as long as the cab and bonnet
  together. Wheels at the corners, sitting flush with the flares.
- **Silhouette:** three clean boxes in profile (bonnet, cab, bed) at one waist line. Raked
  windscreen, near-upright rear window, flat roof.
- **Crisp vs rounded:** flat panels with small eased edges everywhere; the nose corners are
  rounded generously in plan so the front reads friendly from above, the rear corners stay tight.
  Flanks lean in slightly above the waist.
- **Character:** boxy, squared-off wheel flares standing proud of the flanks; a full-width dark
  grille band with square lamps in its ends and a body-colour bar across it; chunky dark bumpers;
  small dark mirrors; dark caps on the bed rails; a tailgate with a handle; wheel tubs inside the bed.
- **Load:** five logs stacked in the bed.
- **Wheels:** chunky tyres with rounded shoulders and a dished light rim.
