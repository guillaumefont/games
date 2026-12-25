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

Pickup arch rules (Guillaume's review, 2026-12-25), for every vehicle with flares: squared-off
openings hugging the tyre, straight sides ending square at the sill, the flare's top rolling up into
the bonnet edge in a convex shoulder, and a small groove where each flare ends (front matches rear).

## Snowmobile (Snow, default)

- **What it is:** a sporty modern trail sled, the snow world's light and quick one. Its rounded,
  sculpted body is the benchmark the other vehicles are measured against.
- **Proportions:** about 140 long and 70 wide over the skis; a long pointed hood that swells into a
  high cowl at the front third, a narrow square-shouldered tunnel behind it, carrying a long saddle.
- **Silhouette:** a low pointed nose rising in one smooth curve to the cowl, a small raked
  windscreen on top, then a drop to the flat seat line, ending in a short tail.
- **Crisp vs rounded:** the hood is fully rounded and smooth, with one crisp shoulder line along each
  flank running back to the footwells; the tunnel stays square-shouldered; the seat is firm, with
  crisp edges.
- **Character:** slim lamps set flush into the nose, a flat tinted windscreen (never bulging), a
  handlebar with hand guards just behind it, dark running boards either side of the tunnel, a dark
  track with grey bogie wheels showing on its flank, light skis with upturned tips on dark spindles
  and arms, and tail lamps at the back of the tunnel.

Snowmobile nose (Guillaume's review): short, blunt and wide, the hood staying high to a rounded,
nearly upright front. No long sloping "TGV" nose, no pointed beak.

## Buggy (Sand, default)

- **What it is:** a light, open dune buggy, the sand world's starter: a slim tub on big rear tyres
  and small front ones, built to skim over dunes.
- **Proportions:** about 140 long; a long narrow nose tapering from the cockpit to a small rounded
  point; the widest part at the back, over big wide rear wheels; small narrow front wheels set well
  out on dark arms, so the stance rakes forward.
- **Silhouette:** low and flat; an open cockpit, one roll hoop behind the seats, the engine
  showing at the back.
- **Crisp vs rounded:** the tub is smooth with one crisp chine down each side; the rear mudguards
  follow the arch rules (squared, hugging the tyre, ending square at the axle).
- **Character:** two dark bucket seats and a small steering wheel; a single dark roll hoop, no cage
  and no roof; a dark engine block with a round metal air filter and twin exhaust stubs; two small
  round lamps on the nose; tail lamps on the back panel.
