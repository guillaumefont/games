class_name Sim
extends RefCounted
## Skidit: the simulation (tracks, car handling, AI, laps). No nodes here, so the
## headless test runs exactly the code the game runs. A 1:1 port of the web prototype's
## web/sim.js (the spec). Units: metres, seconds, radians. World axes are screen axes
## (y points down), so a positive heading change turns the car clockwise (to its right).

## Handling numbers: the drift feel, the only one since Skidit became a drift game (Guillaume,
## 2026-12-12: "Remove" the races, cups and time trial; git history keeps the racing presets
## Easy / Medium / Hard). The car always accelerates by itself; a tap turns gently, holding turns
## harder and the tail steps out. Past the slide point the wheel asks for a slide angle and the nose
## settles on it (`hold_*`). No boost after a drift (Guillaume removed it, 2026-12-06). Walls never
## stop you: they turn you along the road.
const TUNING := {
	"top": 37.0,         # top speed on the road (m/s)
	"accel": 0.42,       # how fast it gets there (1/s)
	"launch": 3.0, "launch_s": 0.3,  # traction: the car gains at most launch + launch_s x speed m/s^2 (x accel / 0.42)
	"grip": 1.15,        # turn rate at speed, gripping (rad/s)
	"drift": 2.35,       # turn rate while drifting (rad/s)
	"drift_delay": 0.5,  # seconds of holding a turn to reach the tightest, sliding turn
	"slide": 2.6,        # how fast the direction of travel follows the nose in a drift
	"assist": 0.75,      # eases the nose along the road when you don't steer (0 = off)
	"grip_g": 1.35,      # tyre grip on clean rubbered road, in g: caps how fast the car can change direction
	# (1.5 until 2026-12-16, Guillaume: "I want more drift": less grip, so the car slides wider and more)
	"slide_drag": 0.7,   # how much a sideways slide scrubs speed (fraction of grip)
	"draft": 0.09,       # top speed gained right behind another car
	"dirt": 0.18,        # grip lost on fully dirty road
	"rubber": 0.07,      # grip lost on road black with skid marks (slightly; dirt is worse)
	"offline": 0.05,     # grip lost off the rubbered racing line (dust)
	"bite": 2.0,         # turning harder than the tyres hold: they scrub this much speed (m/s per second), so the car tightens its line instead of running wide
	"loose": 0.7,        # grip on a gravel road, as a share of tarmac; rally cars keep more
	"loose_k": 0.85,     # and a little less again: dirt is "more progressive because you have less grip"
	"catch": 4.0,        # with no input, how fast the car straightens its own slide
	"catch_mul": 0.65,   # x every class's catch: a slide lingers after you ease off ("I want more drift")
	"grass_mu": 0.55,    # grip on the grass
	"grass_top": 17.0,   # top speed on the grass (m/s)
	"top_k": 1.0,        # the car class's share of the top speed
	"spin": 0.8,         # rad of slide where the nose stops swinging further (the Angle rating widens it)
	"lift": 0.5,         # a held hard turn keeps the throttle half on, so a slide is driven, not bogged
	# a powered drift (Guillaume, 2026-12-16: "I'm not having as much fun as I hoped going around the
	# corners"). A thumb in a bend sat at 11-13 m/s for 5-8 s: the slide scrubbed ~7 m/s every second
	# and the throttle lifted. Now, once the car is properly sideways, the throttle stays on and the
	# rear wheels push the nose's way, so part of the drive bends the path into the bend: more angle
	# turns the car tighter instead of only slowing it. The drift carries speed and the angle is a tool.
	# power_slide = share of the slide scrub left while sideways (1 = the old scrub); power_turn = m/s^2
	# of drive turned into cornering at 45 degrees of slide (x the ground's grip)
	"power_brake": 0.2,  # rad under full lock (the spin guard) where the speed keeping starts to fade
	# full lock is the hairpin brake (Guillaume, 2026-12-18: "I want tighter bends and hairpins"): a
	# drift keeps its speed, so a car arriving at a hairpin had no way to slow for it and ran wide.
	# Wheel at full lock and the slide within lock_from (rad) of the spin guard: m/s^2 more scrub.
	"lock_brake": 10.0, "lock_from": 0.12,
	"power_slide_tarmac": 0.7, "power_gas_tarmac": 1.0, "power_turn_tarmac": 10.0,
	# dirt and ice keep more of their scrub and lift (the scrub is how you slow on loose ground: with
	# the tarmac numbers a clumsy test thumb went off half as often again on dirt and twice on ice)
	"power_slide_gravel": 0.85, "power_gas_gravel": 0.3, "power_turn_gravel": 10.0,
	"power_slide_ice": 1.0, "power_gas_ice": 0.0, "power_turn_ice": 10.0,
	# how the tail lets go, per surface (Guillaume, 2026-12-12: "asphalt should stick, and when you
	# go into drift, should be quite sudden"; dirt "more progressive because you have less grip"):
	# onset = the curve of the hold-to-slide ramp, slide_from = where on it the slide starts,
	# kick = turn rate once it lets go
	"onset_tarmac": 3.2, "slide_from_tarmac": 0.62, "kick_tarmac": 1.35,
	"onset_gravel": 0.7, "slide_from_gravel": 0.3, "kick_gravel": 0.8,
	# dirt runs at this share of the top speed (Guillaume, 2026-12-13: "It's too hard to stay on track
	# on dirt"). Same grip and slide, so it stays loose and progressive, but the car reaches each bend
	# slower: a late, wobbly test thumb went off 17 times in two laps at full speed, 7 here (tarmac: 8.5).
	"top_gravel": 0.85,
	# the wheel holds the slide angle: past `wheel_from` (touch) the wheel asks for an angle from
	# `angle_from` up to the spin guard at full lock, and the nose settles on it at `hold` per second
	"wheel_from_tarmac": 0.34, "angle_from_tarmac": 0.3, "hold_tarmac": 6.0,
	# one curve (2026-12-20): the share of `wheel_from` where the tail starts to step out, the same
	# wheel going in and coming out (tarmac late and quick, loose ground early and gradual)
	"slide_lo_tarmac": 0.5, "slide_lo": 0.4, "one_curve": 1.0,
	"wheel_from_gravel": 0.15, "angle_from_gravel": 0.1, "hold_gravel": 3.5,
	# ice (Guillaume, 2026-12-15: dedicated ice tracks and ice cars). Little grip, so the tail lets go
	# early and gently, the slide swings in slowly and floats long, and it scrubs little speed: you
	# set the car up early and carry the slide. Slower everywhere, so a thumb can place it.
	"ice": 0.42,         # grip on ice, as a share of tarmac; ice cars on studded tyres keep more
	"top_ice": 0.77,
	"onset_ice": 0.55, "slide_from_ice": 0.22, "kick_ice": 0.72,
	"wheel_from_ice": 0.14, "angle_from_ice": 0.14, "hold_ice": 2.6,
}

## Car classes (Guillaume, 2026-12-07: car types with their own feel, races that don't mix them, and
## each class on its own kind of track). Applied over TUNING, per car. Same two controls;
## only the feel changes, and it should be felt in the first corner, not read off a stats sheet.
## "gt" (Guillaume, 2026-12-07, "I want it for GT series"): the road-going racers, on the tarmac
## circuits with kerbs. The reference feel the game was tuned on: planted, and it slides when you push.
## (A Formula class was tried and removed the same day: "Remove F1 class", "F1 cars don't skid".)
## "rally": built for gravel. The tail steps out sooner and
## further, the car catches its own slide quicker when you let go, and the verge beside the road is
## only a little slower: loose, but calm. (A slide still scrubs speed like any car's: that is how you
## slow for the bend on gravel. With less scrub, a test driver went into the trees 4x as often.)
const CLASSES := {
	# "street" (Guillaume, 2026-12-16: the tarmac's serious class, replacing the supercar GTs):
	# front-engined rear-drive drift coupes and saloons, on the reference feel the game was tuned on
	"street": {},
	"gt": {},  # retired (the supercar GTs): kept so an old run's class still resolves
	# "muscle" (Guillaume, 2026-12-07: muscle cars don't race the others, their handling and
	# performance should be different): big power, little grip. It pulls hard off the corner, the tail
	# steps out early and wide, and it comes back lazily: you steer it with the slide.
	"muscle": {
		"accel": 0.6,        # pulls hardest of all
		"top_k": 0.97,       # but tops out lower
		"grip_k": 0.95,       # x the tyre grip: less grip
		"grip": 1.05,        # a lazier turn-in
		"drift_delay": 0.42, # the tail steps out early
		"slide": 2.1,        # and wide
		"catch": 4.0,        # and comes back lazily when you let go
	},
	"rally": {
		"loose": 0.9,        # keeps most of its grip on gravel
		"drift_delay": 0.36, # the tail steps out sooner when you hold a turn
		"slide": 1.9,        # and further (the direction of travel lags the nose more)
		"catch": 5.5,        # let go and it straightens quickly by itself
		"grass_mu": 0.78,    # the verge is just looser gravel
		"grass_top": 25.0,
		"accel": 0.5,
		"top_k": 0.96,       # a touch slower flat out (on tarmac, against GT cars)
	},
	# "buggy" (Guillaume, 2026-12-16: the dirt's playful class, "slower but very slippery and fun"):
	# light open buggies. Less grip on gravel than a rally car, the tail goes the moment you ask and
	# swings wide, and it comes back lazily; a lower top speed keeps that slide in hand. The top
	# buggies are more planted through their Control rating.
	"buggy": {
		"loose": 0.76,       # rally cars keep 0.9 of their grip on gravel
		"top_k": 0.86,       # slower
		"accel": 0.52,
		"drift_delay": 0.3,  # lets go at once
		"slide": 1.6,        # the path lags the nose a lot: big, floaty slides
		"catch": 3.0,        # and straightens lazily
		"grass_mu": 0.74,    # the verge is just looser dirt
		"grass_top": 22.0,
	},
	# "pickup" (Guillaume, 2026-12-16: the ice's playful class, ice-racing pickups: "tall, heavy,
	# slow, wallowy", they lean and slide a lot). Studs, but heavy: less grip than the ice cars,
	# slow to pull and to turn in, long lazy slides; the body leans in the world (World draws it).
	"pickup": {
		"ice": 0.52,         # studded, but heavy (ice cars keep 0.62)
		"top_k": 0.9,
		"accel": 0.36,       # heavy: slow to pull
		"grip": 0.95,        # a lazy turn-in
		"drift_delay": 0.46,
		"slide": 1.5,        # the direction of travel lags far behind the nose
		"catch": 2.6,        # and the body comes back slowly
		"grass_mu": 0.6,
		"grass_top": 16.0,
		"roll": 1.0,         # body lean, drawn
	},
	# "ice" (Guillaume, 2026-12-15: "develop dedicated cars as well ... not yet for ice"): studded
	# tyres and four-wheel drive, raced on the ice tracks only. They keep far more grip on ice than a
	# road car would, slide long and lazily, and come back gently when you let go.
	"ice": {
		"ice": 0.62,         # studs: most of the grip a car can find on ice
		"drift_delay": 0.4,
		"slide": 1.8,        # the direction of travel lags the nose: long, floating slides
		"catch": 3.6,        # let go and it straightens, but lazily
		"grass_mu": 0.6,     # the snowbank beside the ice
		"grass_top": 18.0,
		"accel": 0.48,
	},
}
## Which garage models (Garage.MODELS indices) belong to which class (Guillaume, 2026-12-07: "Proto
## should be a gt, roadster a muscle car"): GT = Proto, Dart, Wedge, Speedster; Muscle = Muscle,
## Roadster; Rally = Arches (2010s), Hybrid (2020). The first of each is the
## class's starter. Retired models (Formula, the old Rally) are in none.
## Ice = Frost (a studded hatch), Fjord (a four-wheel-drive saloon), Aurora (a wide ice racer).
## 2026-12-16 (Guillaume, worlds): three worlds, two classes each, about five cars a class from a
## starter up (Garage.MODELS order; the first is the starter, owned from the start). The supercar
## GTs (Dart, Wedge, Proto, Speedster) were retired for the street drift class.
const CLASS_MODELS := {
	"street": [13, 14, 15, 16, 17],  # Notch, Box, Slide, Rotor, Kaiju
	"muscle": [4, 3, 18, 19, 20],    # Muscle, Roadster, Fastback, Brute, Outlaw
	"rally": [21, 8, 22, 23, 9],     # Pocket, Arches, Ridge, Storm, Hybrid
	"buggy": [24, 25, 26, 27, 28],   # Dune, Scamp, Rail, Stinger, Talon
	"ice": [10, 29, 11, 30, 12],     # Frost, Sleet, Fjord, Taiga, Aurora
	"pickup": [31, 32, 33, 34, 35],  # Mule, Ranch, Hauler, Yeti, Mammoth
}
## The worlds (Guillaume, 2026-12-16: "pick the world first", then the cars and tracks of that
## ground): each ground and its two classes, a serious one first and a playful one.
const WORLDS := {"tarmac": ["street", "muscle"], "gravel": ["rally", "buggy"], "ice": ["ice", "pickup"]}
const WORLD_NAMES := {"tarmac": "Tarmac", "gravel": "Dirt", "ice": "Ice"}


## The world (ground) a class drives on.
static func world_of(cls: String) -> String:
	for w in WORLDS:
		if WORLDS[w].has(cls):
			return w
	return "tarmac"
## A garage car's ratings (Garage.MODELS rating, 1-10), for drifting (Guillaume, 2026-12-12: the
## acceleration / top speed / grip ratings were "tuned for racing, not for drifting"; he picked
## Power, Angle and Control). Grip as its own rating made a car drift worse (a straighter, slower
## slide), so it is folded into Control.
##   pow  Power: pull out of a slide and top speed. Speed multiplies drift points.
##   ang  Angle: the slide swings wider and lasts longer after you let go. More points, harder to
##        place.
##   ctl  Control: the tail comes out the moment you ask and the car follows its nose more tightly:
##        fewer trips off the track, fewer lost chains.
## Measured with Drift.bot_key on four circuits (2026-12-12): from 1 to 10, Power adds ~40% slide
## points, Angle ~14%, and both lose more chains; Control cuts the chains lost by about a third.
## CLASS_RATING is what each class's tuning (CLASSES) already is; a car's rating is applied as the
## difference from it, so the numbers in the garage compare across classes. Rivals drive the class
## as tuned.
const CLASS_RATING := {
	"street": {"pow": 2, "ang": 4, "ctl": 6},  # the Notch drives the reference feel as tuned
	"gt": {"pow": 3, "ang": 3, "ctl": 4},
	"buggy": {"pow": 3, "ang": 7, "ctl": 3},
	"pickup": {"pow": 2, "ang": 7, "ctl": 2},
	"muscle": {"pow": 5, "ang": 5, "ctl": 2},
	"rally": {"pow": 4, "ang": 6, "ctl": 5},
	"ice": {"pow": 3, "ang": 6, "ctl": 4},
}


static func rating_tuning(tun: Dictionary, r: Dictionary, cls := "street") -> void:
	var b: Dictionary = CLASS_RATING.get(cls, CLASS_RATING.street)
	var p: float = r.get("pow", b.pow) - b.pow
	var a: float = r.get("ang", b.ang) - b.ang
	var c: float = r.get("ctl", b.ctl) - b.ctl
	tun.accel = tun.accel * (1.0 + 0.04 * p)
	tun.top_k = tun.top_k * (1.0 + 0.015 * p)
	tun.slide = clampf(tun.slide * (1.0 - 0.06 * a), 1.2, 4.0)
	tun.spin = tun.spin + 0.025 * a
	tun.catch = clampf(tun.catch * (1.0 - 0.06 * a), 1.5, 8.0)
	tun.drift_delay = clampf(tun.drift_delay * (1.0 - 0.05 * c), 0.2, 0.8)
	# a faster car grips more, so it follows the same bends as a slow one (Guillaume, 2026-12-16:
	# "low speed cars and high speed cars have to drift along the same curve. So the faster a car
	# is, the less it should drift"). Measured with tools/probe/arc.gd: holding the same wheel, the
	# Kaiju (Power 8) drifted a 90 m arc where the Notch (Power 2) drifted 63 m; ~8% grip a Power
	# point brings them within a few metres on every ground.
	tun.grip_g = tun.grip_g * (1.0 + 0.015 * c) * (1.0 + tun.get("pace_grip", 0.08) * p)


## The names shown in menus. Read class labels from here.
const CLASS_NAMES := {"street": "Street", "gt": "GT", "muscle": "Muscle", "rally": "Rally", "buggy": "Buggy", "ice": "Ice", "pickup": "Pickup"}


static func class_of(model: int) -> String:
	for k in CLASS_MODELS:
		if CLASS_MODELS[k].has(model):
			return k
	return "street"


## The classes a track is raced by: tarmac circuits are shared by GT and Muscle (separate races,
## Guillaume 2026-12-07), gravel stages are the rally class's alone.
static func track_classes(def: Dictionary) -> Array:
	return WORLDS.get(ground_of(def), WORLDS.tarmac)


## The ground a track is on: "tarmac", "gravel" (dirt) or "ice".
static func ground_of(def: Dictionary) -> String:
	return def.get("surface", "tarmac")


## A per-ground handling number: tun["<key>_<ground>"], the tarmac one when the ground has none.
static func gk(tun: Dictionary, key: String, ground: String) -> float:
	return tun.get(key + "_" + ground, tun[key + "_tarmac"])


## The main class of a track (the first of track_classes).
static func track_class(def: Dictionary) -> String:
	return track_classes(def)[0]


## The class a race on this track is run in: the one asked for, else the player's car's class when
## the track is raced by it, else the track's main class. Rivals all drive it: no mixing.
static func race_class(def: Dictionary, opts: Dictionary) -> String:
	if opts.has("car_class"):
		return opts.car_class
	if opts.has("player_model") and track_classes(def).has(class_of(opts.player_model)):
		return class_of(opts.player_model)
	return track_class(def)

const G := 9.81

const CAR_LENGTH := 4.3
const CAR_WIDTH := 1.9
const PHYS_DT := 1.0 / 120.0

const ROSTER := [
	{"name": "Vega", "color": Color("#2e86de")}, {"name": "Moss", "color": Color("#20bf6b")},
	{"name": "Ruby", "color": Color("#eb3b5a")}, {"name": "Sol", "color": Color("#f7b731")},
	{"name": "Iris", "color": Color("#8854d0")}, {"name": "Kit", "color": Color("#0fb9b1")},
]
const PLAYER_COLOR := Color("#ff7a1a")


## Two paints a glance can tell apart (rivals never wear the player's colour).
static func far_from(a: Color, b: Color) -> bool:
	var dh := absf(a.h - b.h)
	dh = minf(dh, 1.0 - dh)
	return dh > 0.06 or absf(a.v - b.v) > 0.35 or absf(a.s - b.s) > 0.45


class Track:
	var def: Dictionary
	var n: int
	var ds: float
	var length: float
	var x := PackedFloat64Array()
	var y := PackedFloat64Array()
	var tx := PackedFloat64Array()
	var ty := PackedFloat64Array()
	var nx := PackedFloat64Array()  # normal, pointing to the driver's right
	var ny := PackedFloat64Array()
	var curv := PackedFloat64Array()
	var line_d := PackedFloat64Array()  # racing line: offset from the centreline
	var lx := PackedFloat64Array()
	var ly := PackedFloat64Array()
	var line_curv := PackedFloat64Array()
	var width: float
	var half: float
	var runoff: float
	var wall: float  # distance from the centreline to the tyre wall
	var apron := 0.0  # paved run-off beyond each road edge (drift tracks): no grass until past it
	## Dirt on the road: lanes of 2 m across the road and kerbs, per sample. 0 clean, 1 filthy.
	## Cars that run wide onto the grass drag dirt back onto the road; it wears off as cars
	## drive over it.
	var dirt := PackedFloat32Array()
	var lanes := 0
	## 1 where the road is on a bridge, over another stretch of itself (found where it crosses).
	var over := PackedByteArray()
	## Kerbs only on the inside of bends (Guillaume, 2026-12-06): per sample, the side of the road
	## that has a kerb, +1 (offset > 0) or -1, or 0 on the straights. Elsewhere past the edge is grass.
	var kerb_side := PackedInt32Array()
	## Rubber laid down by sliding tyres, per lane and sample like the dirt: slightly slippery.
	var rubber := PackedFloat32Array()
	var crossings: Array = []  # [lower index, upper index] where the road crosses itself
	var dirt_version := 0  # bumps when dirt changes a lot, for the renderer
	## The corners worth warning about: [entry index, apex index, direction (+1 right),
	## speed it can be taken at (m/s), grade 1 fast .. 3 hairpin]
	var corners: Array = []

	func lane_of(off: float) -> int:
		return clampi(int((off + half + 1.4) / 2.0), 0, lanes - 1)

	func dirt_at(i: int, off: float) -> float:
		return dirt[i * lanes + lane_of(off)]

	func add_dirt(i: int, off: float, amount: float) -> void:
		var k := i * lanes + lane_of(off)
		dirt[k] = minf(1.0, dirt[k] + amount)

	func pos(i: int, off := 0.0) -> Vector2:
		return Vector2(x[i] + nx[i] * off, y[i] + ny[i] * off)

	func heading(i: int) -> float:
		return atan2(ty[i], tx[i])


class AI:
	var skill: float
	var bias: float
	var wobble: float
	var dodge := 0.0
	var next := 0.0


class Car:
	var x := 0.0
	var y := 0.0
	var h := 0.0      # heading (where the nose points)
	var vx := 0.0
	var vy := 0.0
	var r := 0.0      # yaw rate
	var va := 0.0     # direction of travel
	var s := 0.0      # speed
	var steer := 0.0  # front wheel angle, for drawing
	var in_steer := 0.0
	var in_analog := false
	var color := Color.WHITE
	var model := 0  # Garage.MODELS index: its looks, and its class (Sim.CLASSES)
	var tun := {}  # the race's tuning with this car's class over it (empty: the race's)
	var name := "Car"
	var ai: AI = null
	var is_player := false
	var skill := 1.0
	# effects, read by the renderer and the sound
	var skid := 0.0
	var surface := "road"
	var body_slip := 0.0
	var wheelspin := 0.0
	# race state
	var idx := 0
	var off := 0.0
	var lap := 0
	var halfway := false
	var finished := false
	var finish_time := 0.0
	var lap_start := 0.0
	var last_lap := 0.0
	var best_lap := 0.0
	var lap_times: Array[float] = []
	var place := 0
	var hold_t := 0.0
	var hold_dir := 0
	var drifting := 0
	var drift := 0.0
	var drift_time := 0.0
	var hit := 0.0
	var knocks := 0  # wall hits so far (the drift score loses its chain on one; `hit` is eaten by the renderer)
	var wrong_t := 0.0
	var grip := 1.0      # grip under the car right now (1 = clean racing line)
	var draft := 0.0     # 0..1, how much slipstream the car is in
	var understeer := 0.0  # 0..1, how much the tyres are past their limit
	var throttle := 1.0
	var was_off := false
	var level := 0  # 1 on a bridge
	# realistic physics only (Sim._step_real)
	var delta := 0.0  # front wheel angle (rad, + = right)
	var ax := 0.0     # longitudinal acceleration felt by the body (weight transfer)
	var stuck_t := 0.0
	var help_i := 0.0  # countersteer help's integral (Sim._step_real)
	var slide_dir := 0  # the drift it is in (+1 nose right of travel, 0 none), latched
	var want_f := 0.0  # the slide angle asked for, smoothed
	var slip_last := 0.0  # the slide angle a step ago
	var slip_rate := 0.0  # how fast it moves (rad/s, smoothed)


class Race:
	var track: Track
	var tun: Dictionary
	var cars: Array[Car] = []
	var laps := 3
	var time := -3.2  # countdown: the race starts at 0
	var finish_order: Array[Car] = []
	var mode := "drift"  # "drift" (Score Attack, alone) or "drift_race"


static func wrap_angle(a: float) -> float:
	while a > PI:
		a -= TAU
	while a < -PI:
		a += TAU
	return a


# ---------------------------------------------------------------------------------------
# Tracks

## A smooth closed curve through the control points, resampled every `ds` metres: [x, y, length].
## Since 2026-12-18 a periodic cubic spline (its curvature is continuous, unlike the Catmull-Rom it
## replaced, whose radius jumped at every control point), knots spaced centripetally, then the
## curvature blurred a little more (_smooth_bends).
static func _resample(def: Dictionary, ds: float) -> Array:
	var P: Array = def.points
	var n := P.size()
	var pts: Array[Vector2] = []
	for i in n:
		pts.append(_v(P[i]))
	var hk := PackedFloat64Array()  # knot spacing
	hk.resize(n)
	for i in n:
		hk[i] = _tj(pts[i], pts[(i + 1) % n])
	var M := _periodic_spline(pts, hk)
	var dense: Array[Vector2] = []
	var seg := 48
	for i in n:
		var h := hk[i]
		var y0 := pts[i]
		var y1 := pts[(i + 1) % n]
		var m0: Vector2 = M[i]
		var m1: Vector2 = M[(i + 1) % n]
		for k in seg:
			var u := h * (float(k) / seg)  # t - t_i
			var w := h - u                 # t_(i+1) - t
			dense.append(m0 * (w * w * w / (6.0 * h)) + m1 * (u * u * u / (6.0 * h)) \
				+ (y0 / h - m0 * (h / 6.0)) * w + (y1 / h - m1 * (h / 6.0)) * u)
	if def.get("smooth", SMOOTH_BENDS) > 0.0:
		dense = _smooth_bends(dense, def.get("smooth", SMOOTH_BENDS))
	var cum := PackedFloat64Array([0.0])
	for i in range(1, dense.size() + 1):
		cum.append(cum[i - 1] + dense[i - 1].distance_to(dense[i % dense.size()]))
	var length := cum[cum.size() - 1]
	var N := roundi(length / ds)
	var step := length / N
	var x := PackedFloat64Array()
	var y := PackedFloat64Array()
	x.resize(N); y.resize(N)
	var j := 0
	for i in N:
		var s := i * step
		while cum[j + 1] < s:
			j += 1
		var a := dense[j]
		var b := dense[(j + 1) % dense.size()]
		var d := cum[j + 1] - cum[j]
		var f := (s - cum[j]) / (d if d != 0.0 else 1.0)
		x[i] = a.x + (b.x - a.x) * f
		y[i] = a.y + (b.y - a.y) * f
	return [x, y, length]


## Bends without breaks (Guillaume, 2026-12-18: "no break in the smoothness of the curves because that
## makes it difficult to handle during a drift ... the curve can tighten or loosen, but not break").
## The Catmull-Rom spline the circuits were drawn with kept the road's direction smooth but not its
## curvature: bends started at full lock within a few metres and the radius jumped at every control
## point, so a held drift angle was suddenly wrong. Now a periodic cubic spline (curvature continuous)
## and, on top, its curvature blurred over SMOOTH_BENDS metres (a Gaussian's spread) and the road
## rebuilt from it: bends wind in and out like clothoids, and tighten or open gradually. The road
## moves at most ~3 m from where it was drawn. A track can set its own "smooth" (0 = spline only).
const SMOOTH_BENDS := 4.0


static func _smooth_bends(dense: Array[Vector2], sigma: float) -> Array[Vector2]:
	# 1. the spline, evenly spaced every h metres
	var h := 0.5
	var n0 := dense.size()
	var cum := PackedFloat64Array([0.0])
	for i in range(1, n0 + 1):
		cum.append(cum[i - 1] + dense[i - 1].distance_to(dense[i % n0]))
	var length := cum[n0]
	var N := roundi(length / h)
	h = length / N
	var p: Array[Vector2] = []
	var j := 0
	for i in N:
		var s := i * h
		while cum[j + 1] < s:
			j += 1
		var d := cum[j + 1] - cum[j]
		p.append(dense[j].lerp(dense[(j + 1) % n0], (s - cum[j]) / (d if d != 0.0 else 1.0)))
	# 2. heading of each step and the curvature between steps
	var head := PackedFloat64Array()
	head.resize(N)
	for i in N:
		var v := p[(i + 1) % N] - p[i]
		head[i] = atan2(v.y, v.x)
	var k := PackedFloat64Array()
	k.resize(N)
	for i in N:
		k[i] = wrap_angle(head[i] - head[(i - 1 + N) % N])  # turn at point i, radians per step
	# 3. blur the curvature round the loop: three box passes ~ a Gaussian of spread sigma
	var w := maxi(1, roundi(sqrt(4.0 * pow(sigma / h, 2.0) + 1.0)))
	if w % 2 == 0:
		w += 1
	for _pass in 3:
		var out := PackedFloat64Array()
		out.resize(N)
		var r := w / 2
		var acc := 0.0
		for q in range(-r, r + 1):
			acc += k[(q + N) % N]
		for i in N:
			out[i] = acc / w
			acc += k[(i + r + 1) % N] - k[(i - r + N) % N]
		k = out
	# 4. rebuild the headings (the turn round the lap is kept exactly), lined up with the old ones
	var nh := PackedFloat64Array()
	nh.resize(N)
	nh[0] = 0.0
	for i in range(1, N):
		nh[i] = nh[i - 1] + k[i]
	var sx := 0.0
	var sy := 0.0
	for i in N:
		var e := wrap_angle(head[i] - nh[i])
		sx += cos(e)
		sy += sin(e)
	var off := atan2(sy, sx)
	# 5. walk the road again from the start line, then close the small gap left at the end evenly
	var q: Array[Vector2] = [p[0]]
	for i in range(0, N - 1):
		q.append(q[i] + Vector2(cos(nh[i] + off), sin(nh[i] + off)) * h)
	var gap := (q[N - 1] + Vector2(cos(nh[N - 1] + off), sin(nh[N - 1] + off)) * h) - p[0]
	for i in N:
		q[i] -= gap * (float(i) / N)
	# keep the circuit where it was: same centre as the spline
	var c0 := Vector2.ZERO
	var c1 := Vector2.ZERO
	for i in N:
		c0 += p[i]
		c1 += q[i]
	var shift := (c0 - c1) / N
	for i in N:
		q[i] += shift
	return q


## A circuit's centre line only, evenly spaced: what a map needs. Cheap, unlike build_track, whose
## racing line and corner search took ~0.4 s a circuit on a desktop (seconds on a phone), which made
## the Quick race menu slow to open when it built every circuit for its maps (Guillaume, 2026-12-07).
static func centre_line(def: Dictionary, ds := 2.0) -> PackedVector2Array:
	var r := _resample(def, ds)
	var out := PackedVector2Array()
	for i in r[0].size():
		out.append(Vector2(r[0][i], r[1][i]))
	return out


static func build_track(def: Dictionary, ds := 2.0) -> Track:
	var r := _resample(def, ds)
	var tr := Track.new()
	tr.def = def
	tr.x = r[0]
	tr.y = r[1]
	tr.length = r[2]
	tr.n = tr.x.size()
	tr.ds = tr.length / tr.n
	var N := tr.n
	tr.tx.resize(N); tr.ty.resize(N); tr.nx.resize(N); tr.ny.resize(N)
	for i in N:
		var ia := (i - 1 + N) % N
		var ib := (i + 1) % N
		var dx := tr.x[ib] - tr.x[ia]
		var dy := tr.y[ib] - tr.y[ia]
		var l := sqrt(dx * dx + dy * dy)
		tr.tx[i] = dx / l
		tr.ty[i] = dy / l
		tr.nx[i] = -tr.ty[i]
		tr.ny[i] = tr.tx[i]
	tr.width = def.width
	tr.half = def.width / 2.0
	tr.runoff = def.runoff
	tr.apron = def.get("apron", 0.0)
	tr.wall = def.width / 2.0 + 1.4 + def.runoff
	tr.curv = _curvature(tr.x, tr.y, N, tr.ds, 4)
	_racing_line(tr)
	_find_corners(tr)
	_find_bridges(tr)
	tr.lanes = int(ceil((tr.width + 2.8) / 2.0))  # (gravel stages have no kerbs: see _find_kerbs)
	tr.dirt.resize(N * tr.lanes)
	tr.rubber.resize(N * tr.lanes)
	_find_kerbs(tr)
	return tr


## Kerbs on the inside of the bends: where the road turns (as the renderer always had it), on the
## side toward the centre of the turn.
static func _find_kerbs(t: Track) -> void:
	var n := t.n
	t.kerb_side.resize(n)
	if ground_of(t.def) != "tarmac":
		return  # a rally stage or a frozen lake: loose all the way to the trees, no kerbs
	for i in n:
		var m := 0.0
		var at := i
		for k in range(-6, 7):
			var j := (i + k + n) % n
			if absf(t.curv[j]) > m:
				m = absf(t.curv[j])
				at = j
		if m <= 0.012:
			t.kerb_side[i] = 0
			continue
		var a := t.pos((at + 3) % n) - 2.0 * t.pos(at) + t.pos((at - 3 + n) % n)  # toward the centre
		t.kerb_side[i] = 1 if a.dot(Vector2(t.nx[at], t.ny[at])) > 0.0 else -1


## Second derivatives of the closed (periodic) cubic spline through pts, knot spacing hk.
static func _periodic_spline(pts: Array[Vector2], hk: PackedFloat64Array) -> Array:
	var n := pts.size()
	var A: Array = []
	var B: Array = []
	for i in n:
		var row := PackedFloat64Array()
		row.resize(n)
		var hp := hk[(i - 1 + n) % n]
		var h := hk[i]
		row[(i - 1 + n) % n] += hp
		row[i] += 2.0 * (hp + h)
		row[(i + 1) % n] += h
		A.append(row)
		B.append(6.0 * ((pts[(i + 1) % n] - pts[i]) / h - (pts[i] - pts[(i - 1 + n) % n]) / hp))
	# Gaussian elimination (a few dozen points, diagonally dominant: no pivoting needed)
	for c in n:
		for r in range(c + 1, n):
			var f: float = A[r][c] / A[c][c]
			if f == 0.0:
				continue
			for q in range(c, n):
				A[r][q] -= f * A[c][q]
			B[r] -= B[c] * f
	var M: Array = []
	M.resize(n)
	for r in range(n - 1, -1, -1):
		var acc: Vector2 = B[r]
		for q in range(r + 1, n):
			acc -= M[q] * A[r][q]
		M[r] = acc / A[r][r]
	return M


static func _v(p) -> Vector2:
	return Vector2(p[0], p[1])


static func _tj(a: Vector2, b: Vector2) -> float:
	var d := pow(a.distance_to(b), 0.5)
	return d if d > 0.0 else 1e-4


static func _lerp_t(pa: Vector2, pb: Vector2, ta: float, tb: float, t: float) -> Vector2:
	return (pa * (tb - t) + pb * (t - ta)) / (tb - ta)


static func _curvature(x: PackedFloat64Array, y: PackedFloat64Array, N: int, ds: float, win: int) -> PackedFloat64Array:
	var k := PackedFloat64Array()
	k.resize(N)
	for i in N:
		var a := (i - win + N) % N
		var b := (i + win) % N
		var h1 := atan2(y[i] - y[a], x[i] - x[a])
		var h2 := atan2(y[b] - y[i], x[b] - x[i])
		k[i] = wrap_angle(h2 - h1) / (win * ds)
	return k


## Racing line: an elastic band inside the road, relaxed towards low curvature.
static func _racing_line(t: Track) -> void:
	var N := t.n
	var lim := t.half - 2.2
	var d := PackedFloat64Array()
	d.resize(N)
	var span := 7
	for it in 600:
		for i in N:
			var a := (i - span + N) % N
			var b := (i + span) % N
			var ax := t.x[a] + t.nx[a] * d[a]
			var ay := t.y[a] + t.ny[a] * d[a]
			var bx := t.x[b] + t.nx[b] * d[b]
			var by := t.y[b] + t.ny[b] * d[b]
			var mx := (ax + bx) / 2.0 - t.x[i]
			var my := (ay + by) / 2.0 - t.y[i]
			var target := mx * t.nx[i] + my * t.ny[i]
			d[i] = clampf(d[i] + (target - d[i]) * 0.5, -lim, lim)
	t.line_d.resize(N)
	t.lx.resize(N)
	t.ly.resize(N)
	for i in N:
		var s := 0.0
		for k in range(-3, 4):
			s += d[(i + k + N) % N]
		t.line_d[i] = s / 7.0
		t.lx[i] = t.x[i] + t.nx[i] * t.line_d[i]
		t.ly[i] = t.y[i] + t.ny[i] * t.line_d[i]
	t.line_curv = _curvature(t.lx, t.ly, N, t.ds, 5)


## Where the road crosses itself, the second pass goes over on a bridge long enough to clear the
## road below, walls and all (Guillaume, 2026-12-06: "hairpins, loops, bridges").
static func _find_bridges(t: Track) -> void:
	var N := t.n
	t.over.resize(N)
	t.over.fill(0)
	t.crossings = []
	var sep := roundi(t.width * 4.0 / t.ds)
	var hit := PackedByteArray()
	hit.resize(N)
	for i in N:
		for j in range(i + sep, N):
			if N - (j - i) < sep or hit[j] == 1:
				continue
			var dx := t.x[i] - t.x[j]
			var dy := t.y[i] - t.y[j]
			if dx * dx + dy * dy > t.ds * t.ds * 1.2:
				continue
			# the closest pair of this crossing
			var bi := i
			var bj := j
			var bd := INF
			for a in range(-6, 7):
				for b in range(-6, 7):
					var ia := (i + a + N) % N
					var jb := (j + b + N) % N
					var d2 := pow(t.x[ia] - t.x[jb], 2) + pow(t.y[ia] - t.y[jb], 2)
					if d2 < bd:
						bd = d2
						bi = ia
						bj = jb
			var cross := absf(sin(t.heading(bi) - t.heading(bj)))
			var half := (t.wall + 3.0) / maxf(cross, 0.35) + 6.0
			var k := roundi(half / t.ds)
			for m in range(-k, k + 1):
				t.over[(bj + m + N) % N] = 1
			for m in range(-k - 4, k + 5):
				hit[(bj + m + N) % N] = 1
			t.crossings.append([bi, bj])
	# one long viaduct rather than bridges that dip to the ground between close crossings
	var gap := roundi(40.0 / t.ds)
	var i := 0
	while i < N:
		if t.over[i] == 1 and t.over[(i + 1) % N] == 0:
			for g in range(2, gap):
				if t.over[(i + g) % N] == 1:
					for f in range(1, g):
						t.over[(i + f) % N] = 1
					break
		i += 1


## Speed a bend of curvature k can be taken at, on the limit of grip.
static func corner_speed(k: float, grip_g: float = TUNING.grip_g) -> float:
	return sqrt(grip_g * G * 0.95 / maxf(absf(k), 1e-4))


## Finds the corners slower than flat out, so the game can warn about them before they come.
static func _find_corners(t: Track) -> void:
	t.corners = []
	var N := t.n
	var slow := TUNING.top * 0.8
	# start the scan on a fast sample so no corner is cut in two
	var s0 := 0
	for i in N:
		if corner_speed(t.line_curv[i]) >= slow:
			s0 = i
			break
	var run_start := -1
	var gap := 0
	var j := 0
	while j <= N:
		var i := (s0 + j) % N
		var sharp := j < N and corner_speed(t.line_curv[i]) < slow
		if sharp:
			if run_start < 0:
				run_start = j
			gap = 0
		elif run_start >= 0:
			gap += 1
			if gap > 4 or j == N:
				_add_corner(t, s0, run_start, j - gap)
				run_start = -1
				gap = 0
		j += 1


static func _add_corner(t: Track, s0: int, a: int, b: int) -> void:
	var N := t.n
	var apex := (s0 + a) % N
	var v := INF
	for j in range(a, b + 1):
		var i := (s0 + j) % N
		var vi := corner_speed(t.line_curv[i])
		if vi < v:
			v = vi
			apex = i
	var top: float = TUNING.top
	var grade := 3 if v < top * 0.5 else (2 if v < top * 0.66 else 1)
	t.corners.append([(s0 + a) % N, apex, signf(t.line_curv[apex]), v, grade])


## The corner whose apex comes next: [metres to the apex, the corner], or [].
static func next_corner(t: Track, c: Car) -> Array:
	var best: Array = []
	var best_d := INF
	for k in t.corners:
		var d_apex: float = ((int(k[1]) - c.idx + t.n) % t.n) * t.ds
		if d_apex < best_d:
			best_d = d_apex
			best = k
	return [] if best.is_empty() else [best_d, best]


## Nearest centreline sample to (px, py), searching around `hint`.
## Returns [index, signed offset (right +), distance].
static func locate(t: Track, px: float, py: float, hint := -1, window := 40) -> Array:
	var N := t.n
	var best := -1
	var bd := INF
	if hint >= 0:
		for k in range(-window, window + 1):
			var i := (hint + k + N) % N
			var dx := px - t.x[i]
			var dy := py - t.y[i]
			var d2 := dx * dx + dy * dy
			if d2 < bd:
				bd = d2
				best = i
	if hint < 0 or bd > 900.0:
		for i in N:
			var dx := px - t.x[i]
			var dy := py - t.y[i]
			var d2 := dx * dx + dy * dy
			if d2 < bd:
				bd = d2
				best = i
	var off := (px - t.x[best]) * t.nx[best] + (py - t.y[best]) * t.ny[best]
	return [best, off, sqrt(bd)]


# ---------------------------------------------------------------------------------------
# Car handling

## Traction: the most the car's speed can grow per second (Skidit model).
static func launch_cap(tun: Dictionary, s: float) -> float:
	return (tun.get("launch", 99.0) + tun.get("launch_s", 0.0) * s) * tun.accel / 0.42


static func step_car(c: Car, dt: float, tun: Dictionary, t: Track) -> void:
	if tun.get("physics", "") == "real":
		_step_real(c, dt, tun, t)
		return
	if tun.get("physics", "") == "clean":
		_step_clean(c, dt, tun, t)
		return
	# collisions may have changed the velocity: read it back
	c.s = sqrt(c.vx * c.vx + c.vy * c.vy)
	if c.s > 0.05:
		c.va = atan2(c.vy, c.vx)

	var loc := locate(t, c.x, c.y, c.idx, 20)
	c.idx = loc[0]
	c.off = loc[1]
	c.level = t.over[c.idx] if t.over.size() > c.idx else 0
	var ao := absf(c.off)
	c.surface = "road" if ao <= t.half else ("kerb" if ao <= t.half + 1.4 and t.kerb_side[c.idx] == int(signf(c.off)) else ("apron" if ao <= t.half + t.apron else "grass"))
	var tangent := t.heading(c.idx)

	var steer := clampf(c.in_steer, -1.0, 1.0)
	var dir := 0 if absf(steer) < 0.06 else int(signf(steer))

	# how long the turn has been held: a tap turns gently, holding turns harder and harder,
	# and past a point the tail steps out (the slide is a result of holding, not a mode)
	if dir != 0 and dir == c.hold_dir:
		c.hold_t += dt
	else:
		c.hold_t = dt if dir != 0 else 0.0
		c.hold_dir = dir
	# how the tail lets go, per surface: a high "onset" holds grip and then lets go at once
	# (tarmac), a low one slides early and builds (dirt)
	var ground := ground_of(t.def)
	var gravel := ground == "gravel"
	var onset: float = gk(tun, "onset", ground)
	var ramp := 0.0 if dir == 0 else minf(1.0, 0.3 + 0.7 * pow(minf(1.0, c.hold_t / tun.drift_delay), onset))
	# analog input (the touch slide): how far you slide is how hard you turn; a deep slide drifts
	if c.in_analog:
		ramp = 0.0 if absf(steer) < 0.06 else minf(1.0, 0.3 + 0.7 * pow((absf(steer) - 0.06) / 0.94, 1.3))

	var mu := _ground_mu(c, dt, tun, t, ground)

	# speed: always accelerating toward a top speed; holding a hard turn lifts off the throttle
	c.throttle = 1.0 - tun.lift * maxf(0.0, (ramp - 0.55) / 0.45)
	# sideways in the turn's direction: a driven drift, throttle back on
	var bs0 := wrap_angle(c.h - c.va)
	var sideways := clampf((absf(bs0) - 0.15) / 0.25, 0.0, 1.0) if dir == int(signf(bs0)) and c.s > 9.0 and c.surface != "grass" else 0.0
	sideways *= tun.get("power", 1.0)  # 0 = the old unpowered drift (tools/probe/power_drift.gd)
	# ...but the last of the angle, up to full lock, is the brake: the slide scrubs and the throttle
	# lifts as before, so a hairpin is still made by throwing the car fully sideways
	var keep := sideways * clampf((tun.spin - absf(bs0)) / tun.get("power_brake", 0.2), 0.0, 1.0)
	c.throttle = lerpf(c.throttle, 1.0, keep * gk(tun, "power_gas", ground))
	var top: float = tun.top * tun.top_k * c.skill * (1.0 + tun.draft * c.draft)
	top *= tun.get("top_" + ground, 1.0)  # loose ground (dirt, ice): the car runs slower into the bends
	if c.surface == "grass":
		top = tun.grass_top
	var rate: float
	var s_was := c.s
	if c.s < top:
		rate = tun.accel * (1.0 + c.draft) * c.throttle
	else:
		rate = 2.2 if c.surface == "grass" else 1.8  # back down to top speed (off a slipstream, onto grass)
	c.s += (top - c.s) * minf(1.0, rate * dt)
	if c.s < top and c.throttle > 0.5:
		c.s = minf(top, c.s + 2.5 * dt)  # a firm push off the line
	# the tyres can only push so hard (Guillaume, 2026-12-20, liked the realistic model's slower
	# pull: 0-100 km/h took 2.5 s here, 4.9 s there). The pull above toward top speed is strongest
	# from low speed (1.6 g off the line); traction caps it at `launch` m/s^2 (x the class's accel),
	# so the start and the exit of a slow hairpin build up, while at drift pace (over ~70 km/h) the
	# pull is as before and a slide still carries its speed.
	c.s = minf(c.s, s_was + launch_cap(tun, s_was) * dt) if c.s > s_was else c.s

	# turning: from a gentle grip turn (tap) up to a tight sliding turn (held)
	var speed_k := minf(1.0, c.s / 9.0)
	var w_grip: float = tun.grip * 1.6 / (1.0 + c.s / 28.0)
	# a gentle turn stays within what the tyres can hold here (fast and planted when gripping)
	w_grip = minf(w_grip, tun.grip_g * G * mu / maxf(c.s, 4.0) * 0.95)
	var w_max: float = maxf(w_grip, tun.drift * gk(tun, "kick", ground))
	var w := dir * speed_k * (w_grip + (w_max - w_grip) * maxf(0.0, (ramp - 0.3) / 0.7)) * ramp
	var w_cmd := w  # the grip turn the wheel asks for (the one-curve wheel below starts from it)
	# assist: not steering, nose near the road's direction: ease it along the road
	if dir == 0 and tun.assist > 0.0 and c.surface != "grass":
		var e0 := wrap_angle(tangent - c.h)
		if absf(e0) < 0.5:
			w += clampf(e0 * 3.0, -0.8, 0.8) * tun.assist
	# hard turns scrub speed: tight corners slow you down by themselves
	c.s *= 1.0 - maxf(0.0, ramp - 0.4) * 0.22 * dt * minf(1.0, c.s / 25.0) * (1.0 - keep)
	# spin guard: past ~45 degrees of slide the nose stops swinging further; and with no
	# input the car catches its own slide (the nose swings back to where it is going)
	var bs := wrap_angle(c.h - c.va)
	if dir == 0 and absf(bs) > 0.05:
		w -= clampf(bs * tun.catch * tun.get("catch_mul", 1.0), -2.5, 2.5)
	var guard: float = tun.spin  # the car's Angle rating widens it
	if signf(w) == signf(bs) and absf(bs) > guard:
		w *= maxf(0.0, 1.0 - (absf(bs) - guard) / 0.4)
	var from: float = gk(tun, "slide_from", ground)
	# how far the tyres can bend the path this frame: lateral acceleration <= grip
	var max_dva: float = tun.grip_g * G * mu / maxf(c.s, 4.0) * dt
	# the drive pushes the nose's way: in a slide part of it bends the path into the bend
	var pw: float = gk(tun, "power_turn", ground) * sideways * minf(1.0, absf(sin(bs)) / 0.707) * mu
	max_dva += pw / maxf(c.s, 4.0) * dt
	# The wheel holds the slide angle (Guillaume, 2026-12-12: "I was imagining bliss
	# while chasing the right angle ... I'm struggling"). Without this the wheel sets how fast the
	# nose swings, while the tyres cap how fast the path can follow: any wheel past the grip limit
	# makes the angle grow until the spin guard (a 9 degree finger move went from 8 to 47 degrees of
	# slide), so no thumb position held an angle in between. Here, below the slide point the car
	# turns on its tyres and never turns its nose faster than the path; past it, the wheel asks for
	# an angle (more wheel, more angle and a tighter line) and the nose settles on it.
	var depth := 0.0
	var sustain := false
	# Countersteer catches the slide (Guillaume, 2026-12-15: "when I overshoot the drift, it's over
	# ... when I overshoot, I want to overcorrect"). Before this, a wheel turned against a slide
	# either killed it (the car gripped and turned out of the bend) or, past the slide point, flung
	# it the other way. Now, in a real slide, turning against it eases the angle back and the path
	# keeps bending round the bend: a little countersteer trims the angle, more straightens it, and
	# held on, once the tail is back in line, the car swings into a slide the other way (a link).
	var share := -1.0  # the one-curve wheel's share of a slide (-1: the older stateful model)
	var s0c: float = gk(tun, "wheel_from", ground) if c.in_analog else from
	var a := absf(steer) if c.in_analog else ramp
	if c.in_analog and tun.get("one_curve", 1.0) > 0.0:
		# One curve, both ways (Guillaume, 2026-12-20: "You're in drift mode, it's hard to get out
		# of it, and when you're in not drift mode, it's hard to get into it"). The touch wheel used
		# to work like a switch with memory: under the slide point (0.34 on tarmac) the car could not
		# slide at all, past it the tail went straight to 17 degrees, and once sliding a wheel down to
		# 0.15 (or a little countersteer) still held a slide for seconds. The same wheel gave a grip
		# turn or a drift depending on what the car was doing before. Now every wheel position asks
		# for one slide angle, the same going in and coming out: nothing up to `slide_lo` of the
		# slide point, then the tail steps out smoothly (quicker on tarmac) up to `angle_from` at the
		# slide point, and on to the spin guard at full lock as before. Ease the wheel off and the
		# angle comes off with it; go under `slide_lo` and the car grips again.
		var lo: float = s0c * gk(tun, "slide_lo", ground)
		var want_u := 0.0
		var b0u: float = gk(tun, "angle_from", ground)
		if c.s > 9.0 and a > lo:
			if a < s0c:
				var f := (a - lo) / (s0c - lo)
				want_u = b0u * f * f * (3.0 - 2.0 * f)
			else:
				depth = (a - s0c) / (1.0 - s0c)
				want_u = b0u + (guard - b0u) * depth
			want_u *= signf(steer) * clampf((c.s - 9.0) / 3.0, 0.0, 1.0)
		share = clampf(absf(want_u) / b0u, 0.0, 1.0)
		var pr_u: float = max_dva / dt  # the path bends as hard as the tyres allow
		var k_u: float = lerpf(tun.catch * tun.get("catch_mul", 1.0), gk(tun, "hold", ground), share)
		w = lerpf(clampf(w_cmd, -pr_u, pr_u), signf(want_u) * pr_u, share) + k_u * wrap_angle(want_u - bs)
		if dir != 0 and c.s > 9.0 and absf(bs) > tun.get("catch_from", 0.2) and dir != int(signf(bs)) and a < s0c:
			# a little countersteer in a slide trims it (Guillaume, 2026-12-15: "when I overshoot, I
			# want to overcorrect"): the path keeps bending round the bend while the angle comes off,
			# quicker the more you countersteer. It no longer holds a slide there: that kept the car
			# sideways for seconds after he asked it to straighten.
			w = signf(bs) * pr_u - tun.get("trim_k", 2.0) * (0.5 + a / s0c) * bs
		if dir == 0 and tun.assist > 0.0 and c.surface != "grass":
			var e1 := wrap_angle(tangent - c.h)
			if absf(e1) < 0.5:
				w += clampf(e1 * 3.0, -0.8, 0.8) * tun.assist
		w = clampf(w, -tun.drift * 1.4, tun.drift * 1.4)
		max_dva *= lerpf(1.0, 0.85 + 0.15 * depth, share)
	elif dir != 0 and c.s > 9.0 and absf(bs) > tun.get("catch_from", 0.2) and dir != int(signf(bs)) and a < s0c:
		var sd := signf(bs)
		var b0c: float = gk(tun, "angle_from", ground)
		var want_c: float = sd * (b0c + (guard - b0c) * tun.get("catch_keep", 0.4)) * (1.0 - clampf(a / s0c, 0.0, 1.0)) * (1.0 if c.in_analog else 0.5)
		var pr_c: float = max_dva / dt
		w = clampf(sd * pr_c + tun.get("catch_k", 5.0) * wrap_angle(want_c - bs), -tun.drift * 1.4, tun.drift * 1.4)
		depth = 0.5
	elif dir != 0 and c.s > 9.0:
		if c.in_analog:
			var s0: float = gk(tun, "wheel_from", ground)
			depth = clampf((absf(steer) - s0) / (1.0 - s0), 0.0, 1.0)
		else:
			depth = clampf((ramp - from) / (1.0 - from), 0.0, 1.0)
		var b0: float = gk(tun, "angle_from", ground)
		var pr: float = max_dva / dt  # the path bends as hard as the tyres allow
		if depth <= 0.0 and c.in_analog and dir * bs > tun.get("sustain_from", 0.12) and a >= s0c * tun.get("sustain_band", 0.45):
			# Under the slide point while already sliding this way (Guillaume, 2026-12-16: "the
			# angle is not big enough, so you end up ending your drift too soon ... you just get on
			# grip and it stops your drift"): the slide carries on at a shallower angle, less wheel
			# less angle. Below that band (a gentle steer to follow the road out of the bend), the
			# car grips as before. Before, the car gripped at once and the
			# catch straightened it in a fraction of a second, so a thumb dipping a little under
			# the slide point ended the drift.
			sustain = true
			var want_s: float = dir * b0 * clampf(a / s0c, 0.0, 1.0)
			w = clampf(dir * pr + gk(tun, "hold", ground) * tun.get("sustain_k", 0.6) * wrap_angle(want_s - bs), -tun.drift * 1.4, tun.drift * 1.4)
			max_dva *= 0.85
		elif depth <= 0.0:
			# gripping: the nose turns no faster than the path can follow (no creeping slide)
			w = clampf(w, -pr, pr) - clampf(bs * tun.catch * tun.get("catch_mul", 1.0), -2.5, 2.5)
		else:
			var want: float = dir * (b0 + (guard - b0) * depth)
			var k_hold: float = gk(tun, "hold", ground)
			w = clampf(dir * pr + k_hold * wrap_angle(want - bs), -tun.drift * 1.4, tun.drift * 1.4)
			# a shallow slide carries the car wider than a deep one
			max_dva *= 0.85 + 0.15 * depth
	c.r = w
	c.h = wrap_angle(c.h + w * dt)

	# direction of travel follows the nose: snappy in a gentle turn, lagging in a hard one
	var follow: float = 12.0 - (12.0 - tun.slide) * clampf((ramp - from) / (1.0 - from), 0.0, 1.0) * minf(1.0, c.s / 20.0)
	if share >= 0.0:
		follow = lerpf(follow, tun.slide, share)
	elif depth > 0.0 or sustain:
		follow = tun.slide
	var e := wrap_angle(c.h - c.va)
	var dva := e * minf(1.0, follow * dt)
	c.understeer = 0.0
	if absf(dva) > max_dva:
		c.understeer = clampf((absf(dva) - max_dva) / max_dva, 0.0, 1.0)
		dva = signf(dva) * max_dva
	c.va = wrap_angle(c.va + dva)
	# forgiving handling: turning harder than the tyres hold sheds speed (Guillaume, 2026-12-05:
	# "cornering is hard"). The edge pull-back that kept the car on the road was removed at his
	# request ("completely remove the drive assist that prevents me from going off track").
	if tun.bite > 0.0 and c.understeer > 0.0:
		c.s = maxf(12.0, c.s - tun.bite * minf(1.0, c.understeer * 3.0) * dt)
	c.body_slip = wrap_angle(c.h - c.va)
	# a sideways slide scrubs speed: tyres dragged across the road
	c.s = maxf(0.0, c.s - tun.slide_drag * lerpf(1.0, gk(tun, "power_slide", ground), keep) * tun.grip_g * G * mu * absf(sin(c.body_slip)) * dt)
	# full lock is the hairpin brake: thrown fully sideways the turn's way, the car sheds speed hard
	var lock := clampf((absf(c.body_slip) - (tun.spin - tun.get("lock_from", 0.12))) / tun.get("lock_from", 0.12), 0.0, 1.0)
	if lock > 0.0 and ramp > 0.95 and dir == int(signf(c.body_slip)) and c.s > 14.0:
		c.s = maxf(14.0, c.s - tun.get("lock_brake", 0.0) * lock * mu * dt)
	var slide := absf(c.body_slip)
	if slide > 0.2 and c.s > 12.0:
		c.drifting = int(signf(-c.body_slip)) if c.body_slip != 0.0 else 1
	else:
		c.drifting = 0
	var want_steer := c.body_slip * 0.8 if c.drifting != 0 else steer * 0.45 * ramp
	c.steer += (want_steer - c.steer) * minf(1.0, dt * 14.0)

	# how long the car has been sliding (the HUD's drift meter); no boost when it straightens
	if c.drifting != 0 and c.surface != "grass":
		c.drift_time += dt
		c.drift = minf(1.2, c.drift + dt * 0.8)
	elif slide < 0.1 or c.surface == "grass":
		c.drift = 0.0
		c.drift_time = 0.0

	c.vx = cos(c.va) * c.s
	c.vy = sin(c.va) * c.s
	c.x += c.vx * dt
	c.y += c.vy * dt

	_after_move(c, dt, tun, t, ao, tangent, slide)


## Skidit, rebuilt clean (Guillaume, 2026-12-20, after a critique of the Skidit model as a pile of
## patches: "go for rebuild"). Settings > Physics "Skidit clean". The same idea as Skidit (the wheel
## asks for a slide angle) with one small model under it and no special cases:
##  - The wheel asks for a slide angle (`clean_want`: one curve, the same going in and coming out)
##    plus the little slip a grip turn needs. Nothing knows where the road goes.
##  - The nose turns toward that angle through one layer of turning momentum: the yaw rate eases to
##    the rate wanted at `yaw_<ground>` per second, so the car has weight to throw and to catch.
##  - The tyres: sideways slip makes a side force, `stiff` x slip up to the grip (`grip_g` x the
##    ground), across the nose. Across the path it bends the path; along the path it scrubs speed. The
##    drive pushes along the nose, so sideways it also bends the path into the bend (a powered drift
##    with no rule for it) and full lock scrubs hard (a hairpin brake with no rule for it).
##  - Auto throttle, always on, capped by traction (`launch`, `launch_s`).
const CLEAN := {
	"stiff": 12.0,      # side force per rad of slip, as path turn rate (1/s) at grip
	"grip": 1.0, "grip_gravel": 1.2, "grip_ice": 1.4,  # x grip_g (x the ground's share): loose ground keeps
	# a little more of its grip here, since nothing else bends the path for it
	"push": 1.0,        # the spinning rear wheels' push in a slide, x the grip
	# a bit of effort in, easy out (Guillaume, 2026-12-20: "it should take a bit of effort to go into
	# a drift, but it should be slightly easier to get out of it, as soon as the car straightens out"),
	# as a tyre does: past its peak it lets go, and once nearly straight it bites again
	"enter_lo": 0.75,   # the tail only steps out past this share of the slide point (Skidit: slide_lo)
	"in_k": 0.8,        # x hold while the angle grows
	"out_k": 1.8,       # x hold while the angle comes off
	"regrip": 0.14, "regrip_k": 2.5,  # under this slide (rad), easing off: the tyres bite, x this again
	"swing": 1.8,       # rad/s: the fastest the tail swings into a slide or across to the other side
	"grip_curve": 1.5,  # grip turn = the most the tyres hold x (wheel / where the slide starts) ^ this
	"slow_from": 10.0, "slow_to": 16.0,  # m/s: under slow_to the slide asked for fades out, gone at slow_from
	"scrub": 1.6,       # side force dragging along the path, x its share (1 = a flat tyre; more: the body's scrub too)
	"lift": 0.2,        # how much the automatic foot lifts at full lock
	"yaw_tarmac": 14.0, "yaw_gravel": 8.0, "yaw_ice": 8.0,  # 1/s: how quickly the turning settles
	"spin_k": 1.4,      # the nose's turn rate never past tun.drift x this
}


static func _ck(tun: Dictionary, key: String, ground := "") -> float:
	var o: Dictionary = tun.get("clean", {})
	if ground != "" and o.has(key + "_" + ground):
		return o[key + "_" + ground]
	if o.has(key):
		return o[key]
	if ground != "" and CLEAN.has(key + "_" + ground):
		return CLEAN[key + "_" + ground]
	return CLEAN.get(key, 0.0)


## Skidit clean's numbers for one car on one ground, read once (the rivals' planner runs the same
## equations thousands of times a decision).
class CleanK:
	var A0 := 0.0       # grip in m/s^2 before the ground under the wheels (x mu)
	var stiff := 12.0
	var s0 := 0.34
	var lo := 0.17
	var b0 := 0.3
	var spin := 0.8
	var grip_turn := 1.15
	var slow_from := 10.0
	var slow_to := 16.0
	var lift := 0.0
	var push := 1.0
	var scrub := 1.0
	var hold := 6.0
	var yaw := 14.0
	var lim := 3.0
	var accel := 0.42
	var launch := 99.0
	var launch_s := 0.0
	var in_k := 1.0
	var out_k := 1.0
	var regrip := 0.0
	var regrip_k := 1.0
	var grip_curve := 1.5
	var swing := 99.0


static var _clean_ks := {}


static func clean_k(tun: Dictionary, ground: String) -> CleanK:
	var key := "%s:%d" % [ground, tun.hash()]
	if _clean_ks.has(key):
		return _clean_ks[key]
	var k := CleanK.new()
	k.A0 = tun.grip_g * G * _ck(tun, "grip", ground)
	k.stiff = _ck(tun, "stiff")
	k.s0 = gk(tun, "wheel_from", ground)
	k.lo = k.s0 * _ck(tun, "enter_lo")
	k.in_k = _ck(tun, "in_k")
	k.out_k = _ck(tun, "out_k")
	k.regrip = _ck(tun, "regrip")
	k.regrip_k = _ck(tun, "regrip_k")
	k.grip_curve = _ck(tun, "grip_curve")
	k.swing = _ck(tun, "swing")
	k.b0 = gk(tun, "angle_from", ground)
	k.spin = tun.spin
	k.grip_turn = tun.grip
	k.slow_from = _ck(tun, "slow_from")
	k.slow_to = _ck(tun, "slow_to")
	k.lift = _ck(tun, "lift")
	k.push = _ck(tun, "push", ground)
	k.scrub = _ck(tun, "scrub")
	k.hold = gk(tun, "hold", ground)
	k.yaw = _ck(tun, "yaw", ground)
	k.lim = tun.drift * _ck(tun, "spin_k")
	k.accel = tun.accel
	k.launch = tun.get("launch", 99.0) * tun.accel / 0.42
	k.launch_s = tun.get("launch_s", 0.0) * tun.accel / 0.42
	if _clean_ks.size() > 64:
		_clean_ks.clear()
	_clean_ks[key] = k
	return k


## The slide angle a wheel asks for (rad, signed): none up to slide_lo of the slide point, a smooth
## rise to angle_from at the slide point, then on to the spin guard at full lock.
static func clean_want(k: CleanK, wheel: float) -> float:
	var a := absf(wheel)
	if a <= k.lo:
		return 0.0
	if a < k.s0:
		var f := (a - k.lo) / (k.s0 - k.lo)
		return signf(wheel) * k.b0 * f * f * (3.0 - 2.0 * f)
	return signf(wheel) * (k.b0 + (k.spin - k.b0) * (a - k.s0) / (1.0 - k.s0))


## One step of Skidit clean: [path turn rate, new yaw rate, speed change per second, throttle,
## understeer]. s speed, bs slide angle, r yaw rate, mu grip share under the wheels, top speed.
static func clean_rates(k: CleanK, wheel: float, s: float, bs: float, r: float, mu: float, top: float, draft: float, grass: bool, dt: float) -> Array:
	var sp := maxf(s, 4.0)
	var A := k.A0 * mu  # the most the tyres can push (m/s^2)
	# what the wheel asks for: a grip turn (the slip it takes) and a slide angle on top
	var w_grip := minf(k.grip_turn * 1.6 / (1.0 + s / 28.0), A / sp * 0.95) * minf(1.0, s / 9.0)
	# a grip turn: gentle for small wheels (so holding a straight is easy), up to all the tyres can
	# hold by the time the tail starts to step out (Guillaume, 2026-12-20: "When I'm going forwards
	# and I want to turn, the car doesn't turn. Until suddenly it drifts. I should be able to turn
	# without drifting": the grip turn only reached its full strength at the slide point, past where
	# the slide had already begun, so the tightest grip turn was half what the tyres allow)
	var wf := clampf(absf(wheel) / k.lo, 0.0, 1.0)
	var w_cmd := signf(wheel) * w_grip * pow(wf, k.grip_curve)
	# a slow car can't hold a slide (sideways, the tyres drag as hard at any speed, so it would never
	# pick up speed again): under slow_to the angle asked for fades out
	var want := clean_want(k, wheel) * clampf((s - k.slow_from) / (k.slow_to - k.slow_from), 0.0, 1.0) + w_cmd / k.stiff
	want = clampf(want, -k.spin, k.spin)
	# the tyres: side force from the slip, capped by grip, across the nose
	var side := clampf(k.stiff * sp * bs, -A, A)  # m/s^2, + bends the path toward +
	var under := clampf((absf(k.stiff * sp * bs) - A) / A, 0.0, 1.0)
	# the automatic foot: full throttle, eased off as the wheel asks for more angle than the slide
	# point's (the one coordination a single input needs: lifting tightens the arc)
	var deep := clampf((absf(want) - k.b0) / maxf(0.05, k.spin - k.b0), 0.0, 1.0)
	var thr := 1.0 - k.lift * deep
	# drive along the nose: toward top speed, capped by traction
	var drive := 0.0
	if s < top:
		drive = minf(k.accel * (1.0 + draft) * (top - s) + 2.5, k.launch + k.launch_s * s) * thr
	else:
		drive = -(s - top) * (2.2 if grass else 1.8)
	# sideways with the throttle on, the rear wheels spin: they push along the nose as hard as their
	# grip allows (`push` x the grip), not just as hard as the engine pulls. Along a nose that points
	# into the bend, that push bends the path (the powered drift) and holds the speed against the
	# scrub; the further sideways, the more of it bends and the less of it drives
	var thrust := drive
	if drive > 0.0 and want != 0.0 and signf(bs) == signf(want):
		var slid := clampf((absf(bs) - 0.12) / 0.25, 0.0, 1.0)
		thrust = maxf(drive, k.push * A * slid * thr)
	var lat := side * cos(bs) + thrust * sin(bs)
	var lon := thrust * cos(bs) - k.scrub * absf(side * sin(bs))
	var path_rate := lat / sp
	# the nose: toward the angle asked for, through its turning momentum
	# into a slide at in_k of the hold rate; out of it (the wheel asks for less than there is) at
	# out_k, and once nearly straight the tyres bite and pull it the rest of the way at regrip_k more
	var err := wrap_angle(want - bs)
	var kh := k.hold * k.in_k
	var easing := absf(want) < k.regrip or (signf(want) == signf(bs) and absf(want) < absf(bs))
	if absf(want) < absf(bs) or signf(want) != signf(bs):
		kh = k.hold * k.out_k
		if absf(bs) < k.regrip and absf(want) < k.regrip:
			kh *= k.regrip_k
	var swing := kh * err
	if not easing:
		# the tail swings no faster than `swing` rad/s into a slide or across to the other side
		# (Guillaume, 2026-12-21, in the Kaiju: "the tilting is too lively, the car goes too fast from
		# one drift to the other": +20 to -20 degrees took 0.23 s); easing off stays quick
		swing = clampf(swing, -k.swing, k.swing)
	var r_want := clampf(path_rate + swing, -k.lim, k.lim)
	r += (r_want - r) * minf(1.0, k.yaw * dt)
	return [path_rate, r, lon, thr, under]


static func _step_clean(c: Car, dt: float, tun: Dictionary, t: Track) -> void:
	c.s = sqrt(c.vx * c.vx + c.vy * c.vy)
	if c.s > 0.05:
		c.va = atan2(c.vy, c.vx)
	var loc := locate(t, c.x, c.y, c.idx, 20)
	c.idx = loc[0]
	c.off = loc[1]
	c.level = t.over[c.idx] if t.over.size() > c.idx else 0
	var ao := absf(c.off)
	c.surface = "road" if ao <= t.half else ("kerb" if ao <= t.half + 1.4 and t.kerb_side[c.idx] == int(signf(c.off)) else ("apron" if ao <= t.half + t.apron else "grass"))
	var tangent := t.heading(c.idx)
	var ground := ground_of(t.def)
	var mu := _ground_mu(c, dt, tun, t, ground)

	# the wheel: touch is analog; keys ramp up while held (a tap is a small wheel)
	var steer := clampf(c.in_steer, -1.0, 1.0)
	var dir := 0 if absf(steer) < 0.06 else int(signf(steer))
	if dir != 0 and dir == c.hold_dir:
		c.hold_t += dt
	else:
		c.hold_t = dt if dir != 0 else 0.0
		c.hold_dir = dir
	var wheel := steer
	if not c.in_analog:
		# a key starts as a gentle wheel (a tap is a small correction, no slide) and winds on to
		# full lock while held (Guillaume, 2026-12-20, on Skidit clean in a browser: "it's pretty
		# hard to keep the car going straight": a tap used to start at 0.3, already a slide)
		var w0: float = 0.5 * gk(tun, "wheel_from", ground) * gk(tun, "slide_lo", ground)
		wheel = dir * (w0 + (1.0 - w0) * pow(minf(1.0, c.hold_t / tun.drift_delay), gk(tun, "onset", ground)))
	if absf(wheel) < 0.04:
		wheel = 0.0

	var bs := wrap_angle(c.h - c.va)  # the slide angle now
	var k := clean_k(tun, ground)
	var top: float = tun.top * tun.top_k * c.skill * (1.0 + tun.draft * c.draft)
	top *= tun.get("top_" + ground, 1.0)
	var grass := c.surface == "grass"
	if grass:
		top = tun.grass_top
	var o := clean_rates(k, wheel, c.s, bs, c.r, mu, top, c.draft, grass, dt)
	c.throttle = o[3]
	c.understeer = o[4]
	c.r = o[1]
	c.h = wrap_angle(c.h + c.r * dt)
	c.va = wrap_angle(c.va + o[0] * dt)
	c.s = maxf(0.0, c.s + o[2] * dt)

	c.body_slip = wrap_angle(c.h - c.va)
	var slide := absf(c.body_slip)
	if slide > 0.2 and c.s > 12.0:
		c.drifting = int(signf(-c.body_slip)) if c.body_slip != 0.0 else 1
	else:
		c.drifting = 0
	var want_steer := c.body_slip * 0.8 if c.drifting != 0 else wheel * 0.45
	c.steer += (want_steer - c.steer) * minf(1.0, dt * 14.0)
	if c.drifting != 0 and c.surface != "grass":
		c.drift_time += dt
		c.drift = minf(1.2, c.drift + dt * 0.8)
	elif slide < 0.1 or c.surface == "grass":
		c.drift = 0.0
		c.drift_time = 0.0

	c.vx = cos(c.va) * c.s
	c.vy = sin(c.va) * c.s
	c.x += c.vx * dt
	c.y += c.vy * dt
	_after_move(c, dt, tun, t, ao, tangent, slide)


## What every handling model shares once the car has moved: the tyre walls, dirt dragged off the
## grass, the wrong-way check, skid effects.
static func _after_move(c: Car, dt: float, tun: Dictionary, t: Track, ao: float, tangent: float, slide: float) -> void:
	# tyre walls: slide along them
	if ao > t.wall:
		var i := c.idx
		var sg := signf(c.off)
		var wnx := t.nx[i] * sg
		var wny := t.ny[i] * sg
		c.x -= wnx * (ao - t.wall)
		c.y -= wny * (ao - t.wall)
		var vn := c.vx * wnx + c.vy * wny
		if vn > 0.0:
			var fwd := cos(c.va - tangent) >= 0.0
			var along := tangent if fwd else tangent + PI
			var impact := vn / maxf(1.0, c.s)
			c.s *= 1.0 - 0.45 * impact
			c.va = along - sg * 0.08 * (1.0 if fwd else -1.0)
			c.h = wrap_angle(c.h + wrap_angle(along - c.h) * minf(1.0, 0.5 + impact))
			c.vx = cos(c.va) * c.s
			c.vy = sin(c.va) * c.s
			c.r *= 0.4  # the knock takes most of the spin out of the car
			c.hit = maxf(c.hit, minf(1.0, vn / 18.0))
			if vn > 2.5:
				c.knocks += 1
			c.drift = 0.0

	# coming back from the grass drags dirt onto the road (where the wheels rejoin)
	var off_now := c.surface == "grass"
	if c.was_off and not off_now and c.s > 6.0:
		for k in 8:
			var ii := (c.idx + k * 2) % t.n
			t.add_dirt(ii, c.off - signf(c.off) * k * 0.4, 0.8 - k * 0.07)
		t.dirt_version += 1
	elif off_now and absf(c.off) < t.half + 4.0 and c.s > 8.0:
		t.add_dirt(c.idx, signf(c.off) * (t.half + 1.0), dt * 2.0)  # kicked up onto the kerb
	c.was_off = off_now

	# facing the wrong way for a while: turned around automatically
	if cos(c.h - tangent) < -0.2:
		c.wrong_t += dt
	else:
		c.wrong_t = 0.0

	# effects
	c.skid = 0.0 if c.surface == "grass" else minf(1.0, maxf(0.0, (slide - 0.12) * 3.0) * minf(1.0, c.s / 10.0))
	# lay rubber where the tyres slide (the skid marks drawn by the world, as the sim sees them)
	if c.skid > 0.12 and c.surface != "grass":
		var rk := c.idx * t.lanes + t.lane_of(c.off)
		t.rubber[rk] = minf(1.0, t.rubber[rk] + dt * 0.8 * c.skid)
	c.wheelspin = 1.0 - c.s / 8.0 if c.s < 8.0 else 0.0



## Grip under the tyres: surface, then dust off the rubbered line, then dirt dragged on.
static func _ground_mu(c: Car, dt: float, tun: Dictionary, t: Track, ground: String) -> float:
	var gravel := ground == "gravel"
	var mu: float = tun.loose * tun.loose_k if gravel else (tun.ice if ground == "ice" else 1.0)
	if c.surface == "kerb":
		mu = 0.9
	elif c.surface == "apron":
		mu = 0.85  # paved run-off: dusty, a touch less grip
	elif c.surface == "grass":
		mu = tun.grass_mu
	if c.surface != "grass":
		var away := absf(c.off - t.line_d[c.idx])
		mu *= 1.0 - tun.offline * clampf((away - 2.0) / 4.0, 0.0, 1.0)
		var dd := t.dirt_at(c.idx, c.off)
		mu *= 1.0 - tun.dirt * dd
		# skid marks: rubber laid by sliding tyres makes the road a touch slippery (Guillaume, 2026-12-06)
		if ground == "tarmac":
			mu *= 1.0 - tun.rubber * t.rubber[c.idx * t.lanes + t.lane_of(c.off)]
		# tyres clean the road a little as they pass (and pick some up)
		if dd > 0.0:
			t.dirt[c.idx * t.lanes + t.lane_of(c.off)] = maxf(0.0, dd - dt * 0.04 * minf(1.0, c.s / 20.0))
	c.grip = mu
	return mu


## Realistic physics (Guillaume, 2026-12-19: "I want to try having a realistic physics engine"),
## a Settings choice next to the Skidit handling. A rear-drive car as a single-track (bicycle)
## model: mass, yaw inertia, the load moving front to back as it speeds up and slows, and a
## Pacejka "magic formula" tyre on each axle. Nothing is scripted: a slide happens when the rear
## tyres run out of grip (turning hard, power, the load coming off them), the drive spinning the rear
## wheels eats the grip they have for cornering, and the angle is held by countersteering.
## The controls stay the same, so a driver's foot is automatic (REAL.foot_*): it holds the rear
## tyres under wheelspin on grip, floors it when you turn past the kick point or the car is
## sideways (the power-over that starts and feeds a drift), and lifts when the car goes too far
## round, as a drifter would. Body axes: u forward, v to the right, r turning right.
const REAL := {
	"mass": 1250.0,      # kg
	"inertia": 2100.0,   # kg m^2 about the vertical axis
	"cg_front": 1.2,     # m, centre of gravity to the front axle
	"cg_rear": 1.35,     # m, to the rear axle
	"cg_h": 0.48,        # m, height of the centre of gravity (weight transfer)
	"mu": 0.85,          # x Sim grip_g (1.35 on tarmac -> 1.15: a sticky road tyre)
	"mu_rear": 1.0,      # x the rear tyres' grip (a drift car runs harder rear tyres)
	"lock": 0.6,         # rad of front wheel at full wheel (34 degrees, a drift car's lock)
	"curve": 1.5,        # wheel -> front wheels: x^curve
	"lock_speed": 20.0,  # m/s over 8 that halve the lock
	"angle_kit": 1.0,    # rad: the most the front wheels turn (drift cars fit angle kits); the help can use it all
	"steer_rate": 4.0,   # rad/s the front wheels can turn (a quick rack and a quick hand)
	"power": 190000.0,   # W at the rear wheels; x the class's accel against the reference 0.42
	"push": 0.7,         # most drive force in the low gears, in g
	"drag": 0.45,        # N per (m/s)^2
	"roll": 0.015,       # rolling resistance, share of the weight
	"grass_drag": 0.35,  # extra rolling resistance on the grass, share of the weight
	# tyres: F = D sin(C atan(B a - E (B a - atan(B a)))), D = mu x load. B sets how quickly the grip
	# builds with slip angle (peak near 2.1/B rad), C how much is left once the tyre slides
	"B_tarmac": 12.0, "C_tarmac": 1.35, "E_tarmac": -0.3,
	"B_gravel": 7.0, "C_gravel": 1.3, "E_gravel": 0.0,
	"B_ice": 6.0, "C_ice": 1.25, "E_ice": 0.0,
	"spin_grip": 0.9,    # a spinning tyre still pushes with this share of its grip
	# the automatic foot
	"foot_grip": 0.95,   # on grip: the share of the rear tyres' grip it lets the drive and cornering use
	"foot_kick": 0.55,   # wheel past this, not yet sliding: a clutch kick breaks the rear loose
	"kick_grip": 1.3,    # drive of the kick, x the rear grip
	"kick_top": 30.0,    # m/s where it fades out (fast, lift-off and trail braking turn the car in)
	# Guillaume, 2026-12-20: "when I start to exit the drift and I want to re enter it, it doesn't work"
	# (easing out then back in took 1-1.6 s to swing the tail out again): a kick is also a handbrake
	# pull, the rear loses side grip (x kick_side) and scrubs (kick_drag x its grip), and in a drift
	# the angle falling rekick_gap rad short of the one asked for (not already swinging back out
	# faster than rekick_rate rad/s) kicks again
	"kick_side": 0.4, "kick_drag": 0.15, "rekick_gap": 0.15, "rekick_rate": 0.6,
	"flick_angle": 0.3,  # rad: a slide under this, wheel thrown past foot_kick the other way = a new drift that way
	# swing: with the wheel past swing_from the slide's way, the car is helped to rotate toward the
	# angle it asks for, up to swing_rate rad/s (less within swing_soft rad of it), at swing_k per s,
	# at most swing_max rad/s^2
	"swing_from": 0.35, "swing_rate": 2.0, "swing_soft": 0.3, "swing_k": 10.0, "swing_max": 12.0,
	# hairpins: past hairpin_from of the wheel the tyres get up to hairpin_grip more grip, and the
	# slide asks for up to hairpin_angle (fading out below hairpin_slow + hairpin_fade m/s)
	"hairpin_from": 0.8, "hairpin_grip": 1.0, "hairpin_grip_r": 0.5, "hairpin_angle": 1.1, "hairpin_slow": 8.0, "hairpin_fade": 8.0,
	"foot_slide": 0.12,  # rad of slide from which it is a drift (the foot and the help hold it)
	"foot_slide_off": 0.08, # and under which it is over
	"want_follow": 10.0, # how quickly the angle asked for follows the thumb (1/s)
	# the wheel draws the curve (Settings > Physics "realistic, wheel draws the curve": tun.real_draw):
	# full wheel asks for a draw_r m radius (x wheel^draw_curve as curvature); on grip the front wheels
	# are steered for it (+ draw_kp per rad/s short); asked for over draw_kick x draw_grip of the tyres'
	# grip, the rear is kicked loose
	"draw_r": 12.0, "draw_curve": 1.5, "draw_grip": 0.9, "draw_kick": 1.1, "draw_kp": 0.15,
	# in a slide the wheel asks for an angle: foot_angle_from at foot_wheel_from, up to foot_angle_full
	"foot_wheel_from": 0.2, "foot_angle_from": 0.3, "foot_angle_full": 0.85,
	"foot_exit": 0.2,    # wheel against the slide past this: no angle wanted, the foot comes off
	# in a slide the foot asks for a share of the rear grip (over 1: the wheels spin, the rear stays
	# loose): foot_drift at the angle asked for, + foot_angle_k per rad short of it, - foot_rate_k per
	# rad/s of the angle growing (so it eases off before the tail swings past), within foot_min..foot_max
	"foot_drift": 1.12, "foot_angle_k": 3.0, "foot_rate_k": 2.0, "foot_min": 0.95, "foot_max": 1.8,
	"help_from": 0.04, "help_ramp": 0.14,  # the help comes in from this slide angle (rad), fully over this
	# in a slide the wheel says the angle (foot_* above); the help's hands hold it and the foot feeds it
	"help_kp": 0.5,      # help: front wheel per rad of angle off the one asked for
	"help_ki": 0.5,      # help: and per rad of angle short, per second
	"help_damp": 0.1,    # help: countersteer per rad/s of the angle swinging
	"foot_hot_slide": 1.0,  # sliding, it only brakes for a bend when this much faster still
	"foot_brake": 0.85,  # wheel past this at speed: it brakes (full at full lock)
	"brake_g": 0.9,      # braking force at full lock, in g
	"brake_front": 0.65, # share of the braking on the front wheels (full lock: trail braking)
	"foot_plan_g": 0.6,  # how hard it brakes for the bend ahead, in g (rivals only)
	"plan_player": 0.0,  # 1: your car brakes for the bend ahead too (Guillaume, 2026-12-20: "I feel like the
	                     # auto pilot is doing the most. The car brakes itself": it doesn't; you brake by
	                     # turning the wheel to full lock, or by throwing the car sideways)
	"brake_front_plan": 0.8, # and how much of that on the front: the car stays straight
	"foot_hot": 0.8,     # x the grip speed of the bend ahead it brakes down to
	"foot_lift": 0.9,    # rad of slide where it starts lifting (gone too far round)
	"foot_off": 1.3,     # fully off here
}


static func _step_real(c: Car, dt: float, tun: Dictionary, t: Track) -> void:
	var R: Dictionary = REAL
	if tun.has("real"):  # tools: numbers to try over REAL
		if not tun.has("_real"):
			tun["_real"] = REAL.merged(tun.real, true)
		R = tun["_real"]
	var loc := locate(t, c.x, c.y, c.idx, 20)
	c.idx = loc[0]
	c.off = loc[1]
	c.level = t.over[c.idx] if t.over.size() > c.idx else 0
	var ao := absf(c.off)
	c.surface = "road" if ao <= t.half else ("kerb" if ao <= t.half + 1.4 and t.kerb_side[c.idx] == int(signf(c.off)) else ("apron" if ao <= t.half + t.apron else "grass"))
	var tangent := t.heading(c.idx)
	var ground := ground_of(t.def)
	var mu: float = _ground_mu(c, dt, tun, t, ground) * tun.grip_g * float(R.mu)

	# the wheel: the touch wheel is the front wheel angle; keys turn it in over a fraction of a second
	var steer := clampf(c.in_steer, -1.0, 1.0)
	var dir := 0 if absf(steer) < 0.06 else int(signf(steer))
	if dir != 0 and dir == c.hold_dir:
		c.hold_t += dt
	else:
		c.hold_t = dt if dir != 0 else 0.0
		c.hold_dir = dir
	# keys: a tap turns a little, holding winds on to three quarters, a long hold goes to full lock
	var want_d: float = steer if c.in_analog else dir * (minf(0.75, 0.25 + c.hold_t / 0.5) if c.hold_t < 1.0 else 1.0)
	var wheel: float = want_d
	# Hairpins (Guillaume, 2026-12-20: "even when I try to turn the steering wheel all the way, it
	# doesn't turn as sharply as it should for the hairpins"). Borrowed from arcade racers (Kenney's
	# Starter Kit Racing turns the car at the rate the stick asks, whatever the tyres): the last of the
	# wheel, past hairpin_from, lends the tyres up to hairpin_grip more grip, so full wheel always bends
	# the path hard. It knows nothing of the track: only how far the thumb is out.
	var hp: float = clampf((absf(wheel) - float(R.hairpin_from)) / (1.0 - float(R.hairpin_from)), 0.0, 1.0)
	var mu_r: float = mu * (1.0 + float(R.hairpin_grip_r) * hp)
	mu *= 1.0 + float(R.hairpin_grip) * hp
	# like a game pad's steering curve: the middle of the wheel is finer, and at speed the same
	# thumb turns the front wheels less (a real car's few degrees at 120 km/h are a hair on a phone)
	# In a slide the whole lock comes back, so you can always countersteer.
	var slow_k: float = 1.0 / (1.0 + maxf(0.0, absf(c.s) - 8.0) / float(R.lock_speed))
	var bs0: float = absf(wrap_angle(c.h - c.va)) if c.s > 2.0 else 0.0
	slow_k = lerpf(slow_k, 1.0, clampf((bs0 - 0.05) / 0.25, 0.0, 1.0))
	want_d = signf(want_d) * pow(absf(want_d), float(R.curve)) * float(R.lock) * slow_k
	c.delta = move_toward(c.delta, want_d, float(R.steer_rate) * dt)
	var d: float = c.delta

	# body velocities
	var ch: float = cos(c.h)
	var sh: float = sin(c.h)
	var u: float = c.vx * ch + c.vy * sh
	var v: float = -c.vx * sh + c.vy * ch
	var r: float = c.r
	var m: float = R.mass
	var a: float = R.cg_front
	var b: float = R.cg_rear
	var L: float = a + b
	# load on each axle, moving back as the car speeds up and forward as it slows
	var shift: float = m * c.ax * float(R.cg_h) / L
	var fz_f: float = maxf(0.0, m * G * b / L - shift)
	var fz_r: float = maxf(0.0, m * G * a / L + shift)
	# slip angles: how far each axle's travel is from where its wheels point
	var ux: float = maxf(absf(u), 4.0)
	# Countersteer help (on unless the race says `real_assist` 0), like the counter-steering
	# assistance of racing sims on a game pad: in a slide the front wheels line up with the way
	# they are travelling by themselves, as a real car's caster pulls them when the driver lets the
	# wheel slip through their hands, and the thumb steers from there (more into the bend = more
	# angle, the other way = straighten up). On grip it does nothing.
	var bs: float = wrap_angle(c.h - c.va) if c.s > 2.0 else 0.0
	# The drift is latched (Guillaume, 2026-12-20: "Difficult to sustain a drift, it wobbles"): once
	# the tail is out it counts as a drift, the way it went, until the angle has really gone
	# (foot_slide_off) or the tail swings out past foot_slide the other way (a link). Before, each
	# swing of the angle through the slide point dropped the foot and the help and kicked again.
	# A small slide and the wheel thrown hard the other way is a new drift that way, not a catch
	# (Guillaume, 2026-12-20: "if I haven't gone out of it completely, just started to... I cannot go
	# back until I actually am completely out of it": coming out, the tail swung a little past
	# straight, that latched a slide the other way, and the wheel thrown back in only straightened
	# it). Under flick_angle with the wheel hard against it, the slide isn't latched (or is let go):
	# the car kicks the wheel's way as from grip.
	var flick: bool = absf(steer) > float(R.foot_kick) and signf(steer) != signf(bs) and absf(bs) < float(R.flick_angle)
	if c.s < 6.0 or flick:
		c.slide_dir = 0
	elif absf(bs) > float(R.foot_slide) and signf(bs) != c.slide_dir:
		c.slide_dir = int(signf(bs))
	elif c.slide_dir != 0 and bs * c.slide_dir < float(R.foot_slide_off):
		c.slide_dir = 0
	# how fast the slide angle is moving, for the damping of the help and the foot. (It was read as
	# bs - c.body_slip, but body_slip is this same angle saved at the end of the last step, so the
	# damping always saw 0 and nothing stopped the tail swinging through the angle and back.)
	c.slip_rate += ((wrap_angle(bs - c.slip_last) / dt if c.s > 3.0 else 0.0) - c.slip_rate) * minf(1.0, 40.0 * dt)
	c.slip_last = bs
	var sliding: bool = c.slide_dir != 0
	var sd: float = c.slide_dir
	var kicking: bool = absf(steer) > float(R.foot_kick) and not sliding
	var want_a := 0.0
	# The wheel draws the curve (`draw`, Guillaume 2026-12-20: "Keep the realistic. But bring up the
	# assistance. So it's usable", and he wants "ease of use and freedom to draw a curve"). The wheel
	# says how tight a bend you want (full wheel: a draw_r m radius, finer in the middle), and q is how
	# much that asks of the tyres at this speed (1: all their grip). On grip the assists steer the front
	# wheels for that curve; asked for more than draw_kick of the grip, the rear is kicked loose, and in
	# the drift the wheel sets the slide angle as before (foot_* below). No brake: the slide is the brake.
	var draw: bool = float(tun.get("real_draw", 0.0)) > 0.0
	var psi_now: float = r - c.slip_rate  # how fast the path turns (rad/s, + = right)
	var psi_want := 0.0
	var lim: float = mu * G * float(R.draw_grip) / maxf(absf(u), 4.0)
	if draw:
		var kappa: float = pow(absf(wheel), float(R.draw_curve)) / float(R.draw_r)  # 1/m asked for
		psi_want = signf(wheel) * minf(kappa * absf(u), absf(u) * tan(float(R.lock)) / L)
		var q: float = absf(psi_want) / lim
		kicking = q > float(R.draw_kick) and not sliding and c.s > 8.0
		if not sliding:
			c.want_f = absf(bs)
			# on grip the front wheels are steered for the curve: the geometry of it, plus a nudge for
			# whatever the tyres' slip leaves short
			var dg: float = atan(L * psi_want / ux) + float(R.draw_kp) * (psi_want - psi_now)
			c.delta = move_toward(c.delta, clampf(dg, -float(R.lock), float(R.lock)), float(R.steer_rate) * 2.0 * dt)
			d = c.delta
	if sliding:
		var into: float = steer * sd  # + = the wheel held the slide's way
		var a0: float = R.foot_angle_from
		var w0: float = R.foot_wheel_from
		if into >= w0:
			want_a = a0 + (float(R.foot_angle_full) - a0) * clampf((into - w0) / (1.0 - w0), 0.0, 1.0)
			# hairpins: the last of the wheel asks for a lot more angle, and the extra sideways scrubs speed
			var hp_in: float = clampf((into - float(R.hairpin_from)) / (1.0 - float(R.hairpin_from)), 0.0, 1.0)
			hp_in *= clampf((c.s - float(R.hairpin_slow)) / float(R.hairpin_fade), 0.0, 1.0)
			want_a += (float(R.hairpin_angle) - float(R.foot_angle_full)) * hp_in
		elif into > -float(R.foot_exit):
			want_a = a0 * clampf((into + float(R.foot_exit)) / (w0 + float(R.foot_exit)), 0.0, 1.0)
		# the angle asked for follows the thumb smoothly: a shaky thumb doesn't shake the car
		c.want_f += (want_a - c.want_f) * minf(1.0, float(R.want_follow) * dt)
		want_a = c.want_f
	else:
		c.want_f = absf(bs)
	var bs_now: float = absf(bs) if c.s > 3.0 else 0.0
	var help: float = float(tun.get("real_assist", 1.0)) * clampf((bs_now - float(R.help_from)) / float(R.help_ramp), 0.0, 1.0)
	if help > 0.0:
		# In a slide the help drives the front wheels like a drifter's hands: lined up with their
		# travel (caster), then steered to hold the angle the thumb asks for (want_a, below the
		# foot) and to damp the swing, so the car neither spins nor snaps back. Your thumb sets the
		# angle; turned against the slide it asks for none and the help straightens the car.
		var bs_rate: float = c.slip_rate
		# (with a slow integral: a steady drift needs the front pushing the nose in against the rear)
		c.help_i = clampf(c.help_i + (want_a - bs * sd) * float(R.help_ki) * dt, -0.3, 0.5) if sliding else 0.0
		var hold: float = sd * (float(R.help_kp) * (want_a - bs * sd) + c.help_i) - float(R.help_damp) * bs_rate if sliding else 0.0
		d = d * (1.0 - help) + help * (atan2(v + a * r, ux) + hold)
		d = clampf(d, -float(R.angle_kit), float(R.angle_kit))
	var slip_f: float = atan2(v + a * r, ux) - d * signf(u if absf(u) > 0.5 else 1.0)
	var slip_r: float = atan2(v - b * r, ux)
	var B: float = R["B_" + ground]
	var C: float = R["C_" + ground]
	var E: float = R["E_" + ground]
	var fy_f: float = -_pacejka(slip_f, B, C, E) * mu * fz_f
	var fy_r: float = -_pacejka(slip_r, B, C, E) * mu_r * float(R.mu_rear) * fz_r

	# the automatic foot
	var thr := 1.0
	var grip_r: float = mu_r * float(R.mu_rear) * fz_r
	var top: float = tun.top * tun.top_k * c.skill * (1.0 + tun.draft * c.draft) * tun.get("top_" + ground, 1.0)
	var power: float = R.power * tun.accel / 0.42
	var f_eng: float = minf(float(R.push) * m * G, power / maxf(u, 1.0))
	f_eng *= clampf((top - u) / 2.0, 0.0, 1.0)  # the top gear runs out
	# the foot works in the rear tyres' friction circle: what cornering asks of them comes first, the
	# drive gets what is left (x foot_grip). Kicking or sliding, it asks for a little more than there
	# is (foot_drift): the rear wheels spin up, lose some side grip and the slide is fed
	# The foot holds the drift (Guillaume, 2026-12-19: "It's so hard to sustain a drift now", and
	# "check the mechanics of Absolute Drift": there the throttle held through the bend keeps the
	# rear loose and sets the angle; countersteer stops a spin). Here the wheel says the angle and
	# the foot works the rear wheelspin to hold it: in a slide, the wheel held the slide's way asks
	# for foot_angle_from at foot_wheel_from up to foot_angle_full at full lock, centred it keeps a
	# shallow slide, and turned against the slide (past foot_exit) it asks for none: the foot comes
	# off, the rear grips and the car straightens.
	var use: float = R.foot_grip
	if sliding:
		use = clampf(float(R.foot_drift) + float(R.foot_angle_k) * (want_a - bs * sd) - float(R.foot_rate_k) * sd * c.slip_rate, float(R.foot_min), float(R.foot_max))
	var fy_need: float = minf(absf(fy_r), grip_r)
	var fx_ok: float = sqrt(maxf(0.0, use * use * grip_r * grip_r - fy_need * fy_need))
	if use > 1.0:
		fx_ok = maxf(fx_ok, (use - 1.0) * grip_r * 3.0)
	if f_eng > 0.0:
		thr = minf(1.0, fx_ok / f_eng)
	# gone too far round: lift
	thr *= 1.0 - clampf((absf(bs) - float(R.foot_lift)) / (float(R.foot_off) - float(R.foot_lift)), 0.0, 1.0)
	if c.surface == "grass":
		thr = minf(thr, 0.6)
	# too fast for the bend: the front tyres are past their grip and the wheel is near full lock.
	# It brakes, as hard as the wheel is past foot_brake: the car slows, the load comes onto the
	# nose and off the tail, so the front bites and the rear lets go (trail braking into a slide)
	var brake: float = clampf((absf(steer) - float(R.foot_brake)) / (1.0 - float(R.foot_brake)), 0.0, 1.0) if u > 12.0 and not sliding and not draw else 0.0
	# the driver's foot also knows the road: it brakes for the bend ahead, down to a little over the
	# speed the tyres could carry round it (foot_hot), so the car arrives hot enough to be thrown
	# into a slide but not so fast that nothing can save it. In a drift the slide is the brake:
	# it only steps in when far too fast
	var v_ok: float = _real_speed_ahead(t, c.idx, u, mu, float(R.foot_plan_g) * 0.7) * float(R.foot_hot) * (float(R.foot_hot_slide) if sliding else 1.0)
	var bias: float = R.brake_front
	if u > v_ok and brake <= 0.0 and (not c.is_player or float(R.plan_player) > 0.0):
		# braking for the bend: steady, mostly on the front wheels, the car stays straight
		brake = clampf((u - v_ok) / 3.0, 0.0, 1.0) * float(R.foot_plan_g) / float(R.brake_g)
		bias = R.brake_front_plan
	if brake > 0.0:
		thr = 0.0
	elif c.understeer > 0.3 and not sliding and not kicking:
		thr *= 0.3  # the nose is washing wide: lift
	c.throttle = thr
	var fx_dem: float = f_eng * thr
	# well short of the angle asked for in a drift: kick the clutch again (the engine alone can't spin
	# the rear up fast enough at speed, so coming back into a drift took a second or more)
	var rekick: bool = sliding and float(R.rekick_gap) > 0.0 and want_a - bs * sd > float(R.rekick_gap) and c.slip_rate * sd < float(R.rekick_rate)
	if (kicking or rekick) and brake <= 0.0 and u > 8.0:
		# the clutch kick: revs dumped into the rear wheels break them loose at any speed
		fx_dem = maxf(fx_dem, float(R.kick_grip) * grip_r * clampf((float(R.kick_top) - u) / 8.0, 0.0, 1.0))
	var f_brk: float = brake * float(R.brake_g) * m * G
	# combined slip at the rear: asked for more than the tyre has, it spins and keeps spin_grip of it,
	# shared between drive and cornering in the ratio asked for
	var fx_r: float = fx_dem - f_brk * (1.0 - bias)
	var ask: float = sqrt(fx_dem * fx_dem + fy_r * fy_r)
	var spin: float = clampf((ask - grip_r) / maxf(1.0, grip_r) * 3.0, 0.0, 1.0) if fx_r > 0.0 else 0.0
	if ask > grip_r:
		var keep: float = grip_r * lerpf(1.0, float(R.spin_grip), spin) / ask
		fx_r *= keep
		fy_r *= keep
	# braking on the front tyres takes from their cornering the same way
	var fx_f: float = -f_brk * bias
	var grip_f: float = mu * fz_f
	var ask_f: float = sqrt(fx_f * fx_f + fy_f * fy_f)
	if ask_f > grip_f:
		fx_f *= grip_f / ask_f
		fy_f *= grip_f / ask_f
	if (kicking or rekick) and float(R.kick_side) < 1.0 and u > 8.0:
		# the handbrake: a pull locks the rear wheels and their side grip goes, so the tail swings
		# out at once (and the locked wheels scrub a little speed)
		fy_r *= float(R.kick_side)
		fx_r = minf(fx_r, -float(R.kick_drag) * grip_r)
		spin = 1.0
	c.wheelspin = spin
	# resistance: air, rolling, the grass
	var res: float = float(R.drag) * u * absf(u) + (float(R.roll) + (float(R.grass_drag) if c.surface == "grass" else 0.0)) * m * G * signf(u)
	if c.surface == "grass":
		res += float(R.drag) * 2.0 * u * absf(u) * maxf(0.0, (absf(u) - tun.grass_top) / 5.0)

	# Newton, in the body's axes
	var fx: float = fx_r + fx_f * cos(d) - fy_f * sin(d) - res
	var fy: float = fy_r + fy_f * cos(d) + fx_f * sin(d)
	var du: float = fx / m + v * r
	var dv: float = fy / m - u * r
	var dr: float = (a * (fy_f * cos(d) + fx_f * sin(d)) - b * fy_r) / float(R.inertia)
	# Swing (Guillaume, 2026-12-20: "if I haven't gone out of it completely, just started to... I
	# cannot go back until I actually am completely out of it"): the tail swung back out at the pace the
	# tyres allowed, near a second from straight to 25 degrees, where the arcade handling takes a fifth
	# of one. Borrowed from arcade racers (Kenney's Starter Kit Racing turns the car at the rate the
	# stick asks): when the wheel asks for more angle than the car has (a drift being re-entered, or a
	# kick from grip), the car is helped to rotate toward it at up to swing_rate rad/s, by at most
	# swing_max rad/s^2. It only ever adds angle toward what the wheel asks; it never holds or catches.
	# (The player's car only: the rivals plan their drifts on the car turning at the tyres' own pace,
	# and with the swing they overshot and went off three times as often.)
	if float(R.swing_max) > 0.0 and u > 8.0 and c.is_player:
		var s_dir := 0.0
		var s_gap := 0.0
		if sliding:
			s_dir = sd
			s_gap = want_a - bs * sd
		elif kicking:
			s_dir = signf(steer)
			var a0k: float = R.foot_angle_from
			s_gap = a0k + (float(R.foot_angle_full) - a0k) * clampf((absf(steer) - float(R.foot_wheel_from)) / (1.0 - float(R.foot_wheel_from)), 0.0, 1.0) - bs * s_dir
		if s_dir != 0.0 and s_gap > 0.0 and steer * s_dir > float(R.swing_from):
			var rate_t: float = float(R.swing_rate) * clampf(s_gap / float(R.swing_soft), 0.0, 1.0)
			var short: float = rate_t - c.slip_rate * s_dir
			if short > 0.0:
				dr += s_dir * minf(float(R.swing_k) * short, float(R.swing_max))
	c.ax += (fx / m - c.ax) * minf(1.0, dt * 8.0)  # the body settles on its springs
	u += du * dt
	v += dv * dt
	r += dr * dt
	r -= r * clampf((5.0 - absf(u)) / 5.0, 0.0, 1.0) * 2.0 * dt  # scrub of the tyres at a crawl
	# stopped: no creeping backwards on the grid
	if absf(u) < 0.3 and fx_dem <= 0.0:
		u = 0.0
	c.r = r
	c.h = wrap_angle(c.h + r * dt)
	ch = cos(c.h)
	sh = sin(c.h)
	c.vx = u * ch - v * sh
	c.vy = u * sh + v * ch
	c.s = sqrt(c.vx * c.vx + c.vy * c.vy)
	if c.s > 0.05:
		c.va = atan2(c.vy, c.vx)
	c.x += c.vx * dt
	c.y += c.vy * dt

	# what the game reads: the slide, the drift meter, the wheels drawn
	c.body_slip = wrap_angle(c.h - c.va) if c.s > 1.0 else 0.0
	var slide: float = absf(c.body_slip)
	c.understeer = clampf((absf(slip_f) - 2.1 / B) / 0.2, 0.0, 1.0)
	c.drifting = (int(signf(-c.body_slip)) if c.body_slip != 0.0 else 1) if slide > 0.2 and c.s > 12.0 else 0
	c.steer = d
	if c.drifting != 0 and c.surface != "grass":
		c.drift_time += dt
		c.drift = minf(1.2, c.drift + dt * 0.8)
	elif slide < 0.1 or c.surface == "grass":
		c.drift = 0.0
		c.drift_time = 0.0
	_after_move(c, dt, tun, t, ao, tangent, slide)
	# stuck nose first in a wall or spun to a stop on the grass: put back on the road like a car
	# facing the wrong way (Sim.step_race)
	# (or turning circles at a crawl, spun round: at walking pace the tyre model can't settle a spin)
	c.stuck_t = c.stuck_t + dt if c.s < 1.5 or (c.s < 6.0 and absf(c.body_slip) > 1.0) else 0.0
	if c.stuck_t > 1.2:
		c.wrong_t = 2.0
		c.stuck_t = 0.0
	c.wheelspin = maxf(c.wheelspin, spin)
	if c.surface != "grass":
		c.skid = maxf(c.skid, spin * minf(1.0, c.s / 6.0))  # spinning rear tyres smoke too


## The fastest the car can go here and still slow, braking at decel_g, to the grip speed of every
## bend within its braking distance.
static func _real_speed_ahead(t: Track, idx: int, u: float, mu: float, decel_g: float) -> float:
	var dec := decel_g * G
	var reach := 15.0 + u * u / (2.0 * dec)
	var best := INF
	var steps := roundi(reach / t.ds)
	for j in range(1, steps, 2):
		var k: float = absf(t.line_curv[(idx + j) % t.n])
		if k < 0.004:
			continue
		var vk := sqrt(mu * G / k)
		best = minf(best, sqrt(vk * vk + 2.0 * dec * j * t.ds))
	return best


static func _pacejka(alpha: float, B: float, C: float, E: float) -> float:
	var x := B * alpha
	return sin(C * atan(x - E * (x - atan(x))))

static func forward_speed(c: Car) -> float:
	return c.vx * cos(c.h) + c.vy * sin(c.h)


# ---------------------------------------------------------------------------------------
# AI driver: steers at a point ahead on the racing line with the same left / right / nothing
# input as a player, deciding a few times a second (so it is beatable, and drives like us).

static func make_ai(skill: float) -> AI:
	var a := AI.new()
	a.skill = skill
	a.bias = (randf() - 0.5) * 3.0
	a.wobble = randf() * 10.0
	return a


static func drive_ai(c: Car, ai: AI, t: Track, cars: Array[Car], dt: float, time: float, grip_g: float = TUNING.grip_g) -> void:
	var N := t.n
	var look := 6.0 + c.s * 0.38
	var k := (c.idx + roundi(look / t.ds)) % N
	var want := ai.bias + sin(time * 0.35 + ai.wobble) * 1.0
	for o in cars:
		if o == c:
			continue
		var di := (o.idx - c.idx + N) % N
		if di > N / 2:
			continue
		var ahead := di * t.ds
		if ahead < 20.0 and absf(o.off - c.off) < 3.2:
			want += (-1.0 if o.off > t.line_d[o.idx] else 1.0) * 4.0 * (1.0 - ahead / 20.0)
	ai.dodge += (want - ai.dodge) * minf(1.0, dt * 2.0)
	var lim := t.half - 1.6
	var off := clampf(t.line_d[k] + ai.dodge, -lim, lim)
	var tx := t.x[k] + t.nx[k] * off
	var ty := t.y[k] + t.ny[k] * off
	var ang := wrap_angle(atan2(ty - c.y, tx - c.x) - c.h)
	if time < ai.next:
		return
	ai.next = time + 0.12 + (1.0 - ai.skill) * 0.6
	c.in_steer = signf(ang) if absf(ang) > 0.06 else 0.0
	c.in_analog = false
	# too fast for the corner ahead: throw the car sideways into it to scrub speed
	var corner := corner_ahead(t, c.idx, c.s, 1.0 - (1.0 - ai.skill) * 2.0, grip_g)
	if corner[0] > 0.0 and c.s > corner[1] + 2.0:
		c.in_steer = corner[0]


## The corner coming up: [direction (+1 right, -1 left, 0 none), the speed it can be taken at].
## Looks as far ahead as the car needs to scrub its speed by sliding. `care` < 1 = later braking.
static func corner_ahead(t: Track, idx: int, speed: float, care := 1.0, grip_g: float = TUNING.grip_g) -> Array:
	var reach := 10.0 + speed * 1.1 * care  # metres
	var kmax := 0.0
	var kdir := 0.0
	var vmin := INF
	var steps := roundi(reach / t.ds)
	for j in range(2, steps):
		var k := t.line_curv[(idx + j) % t.n]
		var v := corner_speed(k, grip_g)
		# speed you can still lose before getting there, by sliding (about 6 m/s per second)
		var dist := j * t.ds
		var allow := sqrt(v * v + 2.0 * 6.0 * dist * 0.5)
		if allow < vmin:
			vmin = allow
			kdir = signf(k)
			kmax = absf(k)
	if vmin == INF or kmax < 0.004:
		return [0.0, INF]
	return [kdir, vmin]


# ---------------------------------------------------------------------------------------
# Car to car contact: each car is two circles (front and back).

static func collide_cars(cars: Array[Car]) -> void:
	var R := 1.05
	var off := 1.05
	for i in cars.size():
		for j in range(i + 1, cars.size()):
			var A := cars[i]
			var B := cars[j]
			if absf(A.x - B.x) > 6.0 or absf(A.y - B.y) > 6.0 or A.level != B.level:
				continue
			for sa in [-1.0, 1.0]:
				for sb in [-1.0, 1.0]:
					var ax: float = A.x + cos(A.h) * off * sa
					var ay: float = A.y + sin(A.h) * off * sa
					var bx: float = B.x + cos(B.h) * off * sb
					var by: float = B.y + sin(B.h) * off * sb
					var dx := bx - ax
					var dy := by - ay
					var d := sqrt(dx * dx + dy * dy)
					if d >= 2.0 * R or d < 1e-6:
						continue
					dx /= d
					dy /= d
					var pen := 2.0 * R - d
					A.x -= dx * pen / 2.0
					A.y -= dy * pen / 2.0
					B.x += dx * pen / 2.0
					B.y += dy * pen / 2.0
					var vn := (B.vx - A.vx) * dx + (B.vy - A.vy) * dy
					if vn < 0.0:
						var jimp := -(1.0 + 0.35) * vn / 2.0
						A.vx -= jimp * dx
						A.vy -= jimp * dy
						B.vx += jimp * dx
						B.vy += jimp * dy
						var hit := minf(1.0, -vn / 14.0)
						A.hit = maxf(A.hit, hit)
						B.hit = maxf(B.hit, hit)


# ---------------------------------------------------------------------------------------
# A race: grid, countdown, laps, standings.

## opts: rivals (5), laps (track's), mode ("drift" / "drift_race"), skill (0.9), player_slot,
## no_player, tuning (overrides).
static func make_race(t: Track, opts := {}) -> Race:
	var race := Race.new()
	race.track = t
	race.tun = TUNING.duplicate()
	race.tun.merge(opts.get("tuning", {}), true)
	race.laps = opts.get("laps", t.def.get("laps", 3))
	race.mode = opts.get("mode", "drift")
	var rivals: int = opts.get("rivals", 5)
	var no_player: bool = opts.get("no_player", false)
	var total := rivals + (0 if no_player else 1)
	var player_slot: int = -1 if no_player else mini(total - 1, opts.get("player_slot", total / 2 + 1))
	var ri := 0
	var rc := race_class(t.def, opts)
	for s in total:
		var car := Car.new()
		if s == player_slot:
			car.name = "You"
			car.color = opts.get("player_color", PLAYER_COLOR)
			car.model = opts.get("player_model", CLASS_MODELS[rc][0])
			car.is_player = true
		else:
			# rivals: the roster in order, skipping any paint too close to the player's
			var pc: Color = opts.get("player_color", PLAYER_COLOR)
			var r: Dictionary = ROSTER[ri % ROSTER.size()]
			for k in ROSTER.size():
				r = ROSTER[ri % ROSTER.size()]
				ri += 1
				if far_from(r.color, pc):
					break
			car.name = r.name
			car.color = r.color
			# rivals all drive the race's class of car: no mixing (Guillaume, 2026-12-07)
			var pool: Array = CLASS_MODELS[rc]
			car.model = pool[(s * 3 + 1) % pool.size()]
			var skill: float = opts.get("skill", 0.9) - (float(s) / total) * 0.04 + randf() * 0.02
			car.skill = clampf(skill, 0.8, 1.0)
			car.ai = make_ai(car.skill)
		var ct: Dictionary = CLASSES[class_of(car.model)]
		if not ct.is_empty():
			car.tun = race.tun.duplicate()
			car.tun.merge(ct, true)
			car.tun.grip_g = race.tun.grip_g * ct.get("grip_k", 1.0)
		if car.is_player and opts.has("player_rating"):
			if car.tun.is_empty():
				car.tun = race.tun.duplicate()
			rating_tuning(car.tun, opts.player_rating, class_of(car.model))
		var pt: Dictionary = opts.get("player_tuning", {})
		if not pt.is_empty():
			# the handling model picked in Settings > Physics: everyone drives it (Guillaume,
			# 2026-12-19, asked whether the rivals should too: "Yes"). The countersteer help
			# setting is yours: rivals always countersteer (Drift.real_wheel)
			if car.tun.is_empty():
				car.tun = race.tun.duplicate()
			car.tun.merge(pt if car.is_player else {"physics": pt.get("physics", "")}, true)
		if car.is_player and opts.has("player_secret"):
			# a hidden strength no rating shows (Guillaume, 2026-12-07: "There should be some Easter eggs")
			if car.tun.is_empty():
				car.tun = race.tun.duplicate()
			car.tun.merge(opts.player_secret, true)
		place_on_grid(t, car, s)
		race.cars.append(car)
	return race


static func grid_index(t: Track, slot: int) -> int:
	var back := 8.0 + slot * 7.5  # metres behind the line
	return (t.n - roundi(back / t.ds)) % t.n


static func grid_side(slot: int) -> float:
	return -3.2 if slot % 2 == 0 else 3.2


static func place_on_grid(t: Track, car: Car, slot: int) -> void:
	var i := grid_index(t, slot)
	var p := t.pos(i, grid_side(slot))
	car.x = p.x
	car.y = p.y
	car.h = t.heading(i)
	car.vx = 0.0; car.vy = 0.0; car.r = 0.0
	car.va = car.h
	car.s = 0.0
	car.idx = i
	car.lap = 0
	car.halfway = false


## Puts a car back on the racing line, facing the right way.
static func reset_car(t: Track, car: Car) -> void:
	var i := car.idx
	car.x = t.lx[i]
	car.y = t.ly[i]
	car.h = t.heading(i)
	car.vx = 0.0; car.vy = 0.0; car.r = 0.0
	car.steer = 0.0
	car.delta = 0.0
	car.ax = 0.0
	car.va = car.h
	car.s = 0.0
	car.drifting = 0
	car.drift = 0.0
	car.hold_t = 0.0
	car.wrong_t = 0.0


## Advances the race by dt seconds, in physics substeps. Returns events:
## {"type": "lap", "car", "time"} and {"type": "finish", "car", "place"}.
static func step_race(race: Race, dt: float) -> Array:
	var steps := maxi(1, roundi(dt / PHYS_DT))
	var h := dt / steps
	var events := []
	for s in steps:
		race.time += h
		var go := race.time >= 0.0
		_drafts(race)
		for c in race.cars:
			var tun: Dictionary = race.tun if c.tun.is_empty() else c.tun
			if c.ai != null:
				drive_ai(c, c.ai, race.track, race.cars, h, race.time, tun.grip_g)
			if not go:
				c.vx = 0.0; c.vy = 0.0; c.r = 0.0
				continue  # held on the grid
			var prev := c.idx
			step_car(c, h, tun, race.track)
			if c.wrong_t > 1.2:
				reset_car(race.track, c)
				c.s = 8.0
				c.vx = cos(c.h) * 8.0
				c.vy = sin(c.h) * 8.0
			_lap_logic(race, c, prev, events)
		collide_cars(race.cars)
	return events


## Slipstream: right behind another car (up to 30 m, within its wake's width) the air is
## already moving, so you reach a higher top speed and catch up on the straights.
static func _drafts(race: Race) -> void:
	for c in race.cars:
		var best := 0.0
		if c.s > 15.0:
			var dir := Vector2(cos(c.va), sin(c.va))
			for o in race.cars:
				if o == c or o.level != c.level:
					continue
				var rel := Vector2(o.x - c.x, o.y - c.y)
				var ahead := rel.dot(dir)
				if ahead < 3.0 or ahead > 30.0:
					continue
				var side := absf(rel.cross(dir))
				var width := 1.6 + ahead * 0.05
				if side > width:
					continue
				best = maxf(best, (1.0 - ahead / 30.0) * (1.0 - side / width * 0.5))
		c.draft += (best - c.draft) * 0.08  # builds up and fades over about a second at 120 Hz


static func _lap_logic(race: Race, c: Car, prev: int, events: Array) -> void:
	var N := race.track.n
	if race.time < 0.0:
		return
	if c.idx > N * 0.4 and c.idx < N * 0.6:
		c.halfway = true
	if prev > N * 0.85 and c.idx < N * 0.15:  # crossing the line forwards
		if c.halfway or c.lap == 0:
			var now := race.time
			if c.lap > 0:
				var lt := now - c.lap_start
				c.last_lap = lt
				c.lap_times.append(lt)
				if c.best_lap == 0.0 or lt < c.best_lap:
					c.best_lap = lt
				events.append({"type": "lap", "car": c, "time": lt})
			c.lap += 1
			c.lap_start = now
			c.halfway = false
			if c.lap > race.laps and not c.finished:
				c.finished = true
				c.finish_time = now
				race.finish_order.append(c)
				events.append({"type": "finish", "car": c, "place": race.finish_order.size()})
	elif prev < N * 0.15 and c.idx > N * 0.85:  # backwards over the line: undo
		if c.lap > 0:
			c.lap -= 1
			c.halfway = true


## Cars in race order; also sets each car's `place`.
static func standings(race: Race) -> Array[Car]:
	var N := race.track.n
	var order: Array[Car] = race.cars.duplicate()
	var score := func(c: Car) -> float:
		if c.finished:
			return 1e9 - race.finish_order.find(c)
		return float(c.lap * N + (c.idx if c.lap > 0 else c.idx - N))
	order.sort_custom(func(a, b): return score.call(a) > score.call(b))
	for k in order.size():
		order[k].place = k + 1
	return order
