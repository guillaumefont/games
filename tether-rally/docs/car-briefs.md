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

First version rejected ("looks like a tractor": thin nose, boxy rear guards, big rear / small front
wheels, upright engine). Rewritten:

- **What it is:** a classic beach dune buggy: one flowing body, low and wide, fun rather than
  mechanical.
- **Proportions:** about 135 long; short wheelbase; wheels close in size (the rear a little
  bigger); a short snub nose, a low open tub, a short rounded tail.
- **Silhouette:** low and wide; slim fenders arc over the top of each tyre only (not full guards), separate pieces held off the body on slim dark stays, high over each
  tyre and dipping between them, so the side view is a gentle wave.
- **Crisp vs rounded:** everything rounded and smooth here; round wheel openings close round the
  tyres; no boxes stuck on.
- **Character:** two dark bucket seats, a small steering wheel, one roll hoop behind the seats (no
  cage, no roof); the engine hidden under a small dark rear deck, only a round air filter peeking
  up; twin exhaust stubs under the tail; two small round lamps low in the nose.

## Monster truck (Rock, default)

- **What it is:** a short, chunky pickup body perched high on four giant tyres; the fun is in how much
  air sits under it.
- **Proportions:** about 145 long; the tyres reach above the body's sill, so the body is mostly above
  them, narrower than the track so the tyres stand out on both sides.
- **Silhouette:** boxy and squared: flat bonnet, upright cab with flat glass, short open bed; small
  squared flares over the wheels (the Pickup's arch rules), not full guards.
- **Crisp vs rounded:** crisp, squared panels with small bevels; only the tyres are round.
- **Character:** giant tyres with chunky staggered tread blocks and deep plain steel rims; what lifts it
  shows underneath: a dark ladder frame, axle tubes with round diffs and two long shocks at every wheel
  (dark body, bare metal rod); a roll bar in the bed with two square lamp pods; chunky dark bumpers.

## Snowcat (Snow)

- **What it is:** a small mountain work machine: a squared body and a tall glass cab riding on four
  triangular track pods.
- **Proportions:** about 140 long; body low on the pods, the cab tall and upright in the middle, a short
  bonnet ahead, a short open load box behind with a tool chest.
- **Silhouette:** crisp boxes with small bevels; the pods are rounded triangles, flat on the ground.
- **Character:** each pod is a lugged rubber band round a sprocket on top and idlers below, open on the
  outside so the pale wheels show; dark arms carry the body; a roof rack with a light bar and an amber
  beacon; a dark push bar, square lamps, mirrors.

## Arctic van (Snow)

- **What it is:** an expedition van on tracks: one tall box that carries a team and their skis.
- **Proportions:** about 140 long, the longest roofline of the snow vehicles; a short blunt nose, a
  steep raked screen, flat sides, a flat roof, a square tail.
- **Silhouette:** one crisp box with generous rounded corners in plan; the same four triangular track
  pods as the Snowcat.
- **Character:** a row of flat side windows with body-colour pillars, a rear window; a roof rack with
  two pairs of pale skis; a ladder up the tail; dark bumpers, square lamps, mirrors.

## Jeep (Forest)

- **What it is:** a classic open four-by-four: flat panels, no roof, built to be hosed down.
- **Proportions:** about 135 long; a long flat bonnet, a short open tub, wheels at the corners.
- **Silhouette:** flat-sided and squared; flat wings stand out over the front wheels and drop steeply
  at the nose; flat shelves over the rear wheels; square-cut wheel openings.
- **Crisp vs rounded:** all crisp, small bevels; only the lamps and wheels are round.
- **Character:** a flat windscreen frame with one pane, leaning back a little, two front seats and a rear bench, a steering
  wheel, one roll bar; a dark grille panel with three body-colour bars, round lamps on the wing noses;
  plain steel rims; a spare wheel on the tail; dark bumpers.

## Log hauler (Forest)

- **What it is:** a working log truck: a squared cab-over cab and a bare frame carrying a load of logs.
- **Proportions:** about 140 long; a short cab at the front over the front wheels, a long bed behind,
  a tandem of wheels at the back.
- **Silhouette:** a tall flat-faced box up front, then a low dark chassis with upright stakes and the
  round log ends showing at the back.
- **Crisp vs rounded:** the cab is crisp with small bevels; only logs, tanks and wheels are round.
- **Character:** flat glass, a dark grille band with body-colour bars and square lamps, mirrors on arms,
  a low roof deflector; a vertical exhaust stack and round fuel tanks behind the cab; a headboard rack,
  four bunks with dark stakes and five logs; dark flat fenders over the tandem, mud flaps, plain steel rims.

## Rally raid (Sand)

- **What it is:** a desert rally-raid car: low, wide and tough, built to cross dunes for days.
- **Proportions:** about 140 long; big wheels at the corners, a short bonnet, a compact cab in the middle,
  a long flat rear deck.
- **Silhouette:** squared and wide; proud squared flares over all four wheels (the Pickup's arch rules),
  a hard-raked screen, a low flat roof with a scoop.
- **Crisp vs rounded:** crisp panels with small bevels; lamps, spares and wheels round.
- **Character:** a dark light pod with four round lamps across the bonnet's nose, a dark skid plate; two
  spare wheels lying in a well in the rear deck under straps; mud flaps behind the rear wheels; plain
  steel rims.

## Beach bug (Sand)

- **What it is:** a small, cheerful beach car lifted on chunky tyres, a surfboard on the roof.
- **Proportions:** about 130 long; short and tall-shouldered, the wheels pushed out to the corners.
- **Silhouette:** one rounded pebble of a lower body with round wheel openings; a small painted cabin on
  top with flat panes, leaning pillars and a flat roof (round body, crisp cabin; no bubbly glass).
- **Character:** a roof rack with a teal surfboard; two small round lamps in the nose; a dark bash bar;
  a louvred engine lid and round tail lamps at the back; dished rims.

## Rock crawler (Rock)

- **What it is:** a rock crawler: a narrow body pod in an open tube cage, slung high between giant tyres.
- **Proportions:** about 135 long; the wheels stand fully outside a body less than half the track wide;
  steep cut-off nose and tail for climbing, a high belly.
- **Silhouette:** a low painted pod with an exo cage over it: a main hoop, roof rails, A pillars running
  down to the nose, rear stays.
- **Crisp vs rounded:** a crisp pod with small bevels; thin dark tubes; round tyres.
- **Character:** two seats and a wheel in the open cockpit, a slatted engine cover; two round lamps on
  the cage's front bar; a dark bumper with a winch; long links and a shock at each corner, axle tubes
  with diffs; plain steel rims.

## Expedition truck (Rock)

- **What it is:** an overland camper truck: a short bonneted cab pulling a home on six wheels.
- **Proportions:** about 150 long, the biggest vehicle; a short bonnet and cab up front, a tall camper box
  over the rear tandem.
- **Silhouette:** two crisp boxes: the cab and bonnet, then the taller camper box with generous rounded
  edges; one squared opening over the tandem.
- **Character:** flat glass, small flat windows and a darker door in the box; a roof rack with a folded
  green tent and three jerry cans; a ladder and a spare wheel on the back; a dark grille with round lamps,
  a crisp bull bar, mud flaps; plain steel rims.
