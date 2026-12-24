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
## settles on it (`hold_*`). The model under these numbers is Skidit clean (`CLEAN`, `clean_rates`). No boost after a drift (Guillaume removed it, 2026-12-06). Walls never
## stop you: they turn you along the road.
const TUNING := {
	"top": 37.0,         # top speed on the road (m/s)
	"accel": 0.42,       # how fast it gets there (1/s)
	"launch": 3.0, "launch_s": 0.3,  # traction: the car gains at most launch + launch_s x speed m/s^2 (x accel / 0.42)
	"grip": 1.15,        # turn rate at speed, gripping (rad/s)
	"drift": 2.35,       # turn rate while drifting (rad/s)
	"drift_delay": 0.5,  # seconds of holding a turn to reach the tightest, sliding turn
	"slide": 2.6,        # how fast the direction of travel follows the nose in a drift
	"grip_g": 1.35,      # tyre grip on clean rubbered road, in g: caps how fast the car can change direction
	# (1.5 until 2026-12-16, Guillaume: "I want more drift": less grip, so the car slides wider and more)
	"draft": 0.09,       # top speed gained right behind another car
	"dirt": 0.18,        # grip lost on fully dirty road
	"rubber": 0.07,      # grip lost on road black with skid marks (slightly; dirt is worse)
	"offline": 0.05,     # grip lost off the rubbered racing line (dust)
	"loose": 0.7,        # grip on a gravel road, as a share of tarmac; rally cars keep more
	"loose_k": 0.85,     # and a little less again: dirt is "more progressive because you have less grip"
	"catch": 4.0,        # with no input, how fast the car straightens its own slide
	"grass_mu": 0.55,    # grip on the grass
	"grass_top": 17.0,   # top speed on the grass (m/s)
	"top_k": 1.0,        # the car class's share of the top speed
	"spin": 0.8,         # rad of slide where the nose stops swinging further (the Angle rating widens it)
	# how the tail lets go, per surface (Guillaume, 2026-12-12: "asphalt should stick, and when you
	# go into drift, should be quite sudden"; dirt "more progressive because you have less grip"):
	# onset = the curve of the key's hold-to-slide ramp
	"onset_tarmac": 3.2,
	"onset_gravel": 0.55,
	# dirt runs at this share of the top speed (Guillaume, 2026-12-13: "It's too hard to stay on track
	# on dirt"). Same grip and slide, so it stays loose and progressive, but the car reaches each bend
	# slower: a late, wobbly test thumb went off 17 times in two laps at full speed, 7 here (tarmac: 8.5).
	"top_gravel": 0.85,
	# a drift is thrown, then it holds (Guillaume, 2026-12-23: "to initiate the drift you need to
	# swing the car hard. Then it holds the drift until the car straightens out"). `wheel_from` = how
	# hard the wheel must be thrown to break the tail loose; under it the car turns on grip. Once
	# sideways any wheel the drift's way holds it, from `angle_from` (rad, a light wheel) up to the spin
	# guard at full lock, and the nose settles on that angle at `hold` per second. Wheel let go: the
	# slide runs out by itself at `let_go` per second.
	"wheel_from_tarmac": 0.6, "angle_from_tarmac": 0.4, "hold_tarmac": 6.0, "let_go_tarmac": 3.2,
	"slide_lo_tarmac": 0.5, "slide_lo": 0.4,  # keys: where the wheel starts, x half of wheel_from
	"wheel_from_gravel": 0.5, "angle_from_gravel": 0.4, "hold_gravel": 4.5, "let_go_gravel": 2.1,
	# ice (Guillaume, 2026-12-15: dedicated ice tracks and ice cars). Little grip, so the tail lets go
	# early and gently, the slide swings in slowly and floats long, and it scrubs little speed: you
	# set the car up early and carry the slide. Slower everywhere, so a thumb can place it.
	"ice": 0.42,         # grip on ice, as a share of tarmac; ice cars on studded tyres keep more
	"top_ice": 0.77,
	"onset_ice": 0.55,
	"wheel_from_ice": 0.45, "angle_from_ice": 0.4, "hold_ice": 3.6, "let_go_ice": 1.7,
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
		# "Same for dirt" (Guillaume, 2026-12-23, after "Pickups don't slide enough"): as the pickups
		"wheel_from_gravel": 0.44, "let_go_gravel": 1.3, "hold_gravel": 3.8, "spin": 0.9,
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
		# "Pickups don't slide enough on the ice" (Guillaume, 2026-12-23: they drove just like the ice
		# cars, the numbers above that made them slide were not read by the current model): the tail
		# goes from less of a swing, further out, and takes twice as long to come back
		"wheel_from_ice": 0.4, "let_go_ice": 1.0, "hold_ice": 3.0, "spin": 0.92,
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
	## 1 where the road above crosses an ice tunnel's clear roof (GLASS), per sample.
	var glass := PackedByteArray()
	## Kerbs only on the inside of bends (Guillaume, 2026-12-06): per sample, the side of the road
	## that has a kerb, +1 (offset > 0) or -1, or 0 on the straights. Elsewhere past the edge is grass.
	var kerb_side := PackedInt32Array()
	## Rubber laid down by sliding tyres, per lane and sample like the dirt: slightly slippery.
	var rubber := PackedFloat32Array()
	var crossings: Array = []  # [lower index, upper index] where the road crosses itself
	## The road's height (m, 0 = the ground) per sample: up the ramps and over each crossing.
	var hgt := PackedFloat32Array()
	## Dirt crosses itself by a jump: cars leave the lip of the ramp and fly (see _fly).
	var jumps := false
	## Ice crosses itself by a tunnel: the road below dips under a roof of clear ice.
	var dips := false
	## 1 at the lip a car going round the lap takes off from, per sample (the rivals plan with it).
	var lip := PackedByteArray()
	## The tyre wall's distance per sample: `wall`, closer in on a bridge and under one.
	var wall_at := PackedFloat64Array()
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

	## The road's height under a point near sample i.
	func height(i: int, px: float, py: float) -> float:
		if hgt.is_empty():
			return 0.0
		var a := ((px - x[i]) * tx[i] + (py - y[i]) * ty[i]) / ds
		var j := (i + (1 if a > 0.0 else -1) + n) % n
		if hgt[i] == 0.0 and hgt[j] == 0.0:
			return 0.0
		return lerpf(hgt[i], hgt[j], clampf(absf(a), 0.0, 1.0))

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
	var level := 0  # 1 on a bridge or a jump's ramps
	var z := 0.0       # height of the wheels (m, 0 = the ground)
	var vz := 0.0      # how fast it climbs (m/s)
	var air := false   # off the ground, over a jump
	var air_t := 0.0   # how long this flight has lasted (s)
	var land := 0.0    # how hard it just landed (m/s), read and cleared by the renderer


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


## Where the road crosses itself, one pass goes over the other (Guillaume, 2026-12-23: "I would like
## the tracks to come over one another, for the tracks, it's going to be a bridge. For the dirt, it's
## going to be a jump"): the pass further round the lap from the start line, whichever way the
## circuit is driven, so the start straight runs under it. Tarmac:
## a bridge with long easy ramps, the cars stay on it. Dirt: a take-off ramp that steepens to a lip
## (JUMP_SLOPE), a deck over the road below, and a landing ramp, the same both ways round. The deck is
## there so a slow car just drives over: nobody can fall short.
const BRIDGE_H := 4.6     # m, a bridge's deck over the road below
const BRIDGE_RAMP := 44.0 # m from the ground to the deck
const JUMP_H := 3.4       # m, a jump's lip and deck
const JUMP_SLOPE := 0.26  # climb at the lip: at 26 m/s a car leaves it at 6.8 m/s upward and clears the deck
const JUMP_G := 13.0      # m/s^2: flights a little snappier than real ones (9.8 floats)
const OVER_WALL := 2.5    # m from the road's edge to the railing on a bridge or jump
const UNDER_WALL := 3.0   # ...and to the wall where a road passes under one
const WALL_TAPER := 24.0  # m over which the tyre walls close in


## Ice (Guillaume, 2026-12-23: a frozen tunnel, "it dips below", and the see-through ice "very
## slippery. Just for the section that is transparent"): the road above stays level and the road
## below dips under it. The tunnel's roof is clear ice, and the road above runs across it (GLASS).
const DIP_H := 4.6        # m the road below goes down
const DIP_RAMP := 38.0    # m from the ground to the tunnel's floor
const DIP_ROOF := 8.0     # m of roof past the road above, either side
const GLASS := 0.4        # the grip the clear ice leaves, of what the ice around it gives


static func _find_bridges(t: Track) -> void:
	var N := t.n
	t.over.resize(N)
	t.over.fill(0)
	t.crossings = []
	t.hgt.resize(N)
	t.hgt.fill(0.0)
	t.lip.resize(N)
	t.lip.fill(0)
	t.wall_at.resize(N)
	t.wall_at.fill(t.wall)
	t.glass.resize(N)
	t.glass.fill(0)
	t.jumps = ground_of(t.def) == "gravel"
	t.dips = ground_of(t.def) == "ice"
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
			for m in range(-20, 21):
				hit[(bj + m + N) % N] = 1
			if mini(bi, N - bi) > mini(bj, N - bj):
				var swap := bi
				bi = bj
				bj = swap
			t.crossings.append([bi, bj])
			if t.dips:
				_dip_road(t, bi, bj)
			else:
				_raise_road(t, bi, bj)


## Lifts the road at sample `up` over the road at sample `lo`: heights, walls, lips.
static func _raise_road(t: Track, lo: int, up: int) -> void:
	var N := t.n
	var turn := t.heading(lo) - t.heading(up)
	var cross := maxf(absf(sin(turn)), 0.35)
	var top := JUMP_H if t.jumps else BRIDGE_H
	var ramp := 2.0 * JUMP_H / JUMP_SLOPE if t.jumps else BRIDGE_RAMP
	# the deck: across the road below, wall to wall, at the angle they meet
	var deck := deck_half(t, cross, absf(cos(turn)))
	var last_flat := floori(deck / t.ds)
	var reach := ceili((deck + ramp + WALL_TAPER) / t.ds)
	for m in range(-reach, reach + 1):
		var i := (up + m + N) % N
		var d := absf(m * t.ds) - last_flat * t.ds  # m past the end of the deck
		var f := clampf(1.0 - d / ramp, 0.0, 1.0)
		if f > 0.0:
			t.over[i] = 1
			t.hgt[i] = maxf(t.hgt[i], top * (f * f if t.jumps else f * f * (3.0 - 2.0 * f)))
		var c := smoothstep(0.0, 1.0, 1.0 - clampf((d - ramp) / WALL_TAPER, 0.0, 1.0))
		t.wall_at[i] = minf(t.wall_at[i], lerpf(t.wall, t.half + OVER_WALL, c))
	if t.jumps:
		t.lip[(up - last_flat + N) % N] = 1
	# the road below: its walls close in to pass under the deck
	var under := (t.half + OVER_WALL + 2.0) / cross + 4.0
	var reach2 := ceili((under + WALL_TAPER) / t.ds)
	for m in range(-reach2, reach2 + 1):
		var i := (lo + m + N) % N
		var c := smoothstep(0.0, 1.0, 1.0 - clampf((absf(m * t.ds) - under) / WALL_TAPER, 0.0, 1.0))
		t.wall_at[i] = minf(t.wall_at[i], lerpf(t.wall, t.half + UNDER_WALL, c))


## Sinks the road at sample `lo` under the road at sample `up`, which crosses its roof of clear ice.
static func _dip_road(t: Track, lo: int, up: int) -> void:
	var N := t.n
	var turn := t.heading(lo) - t.heading(up)
	var sine := maxf(absf(sin(turn)), 0.35)
	var deck := ceili(deck_half(t, sine, absf(cos(turn))) / t.ds)
	var reach := deck + ceili(WALL_TAPER / t.ds)
	for m in range(-reach, reach + 1):
		var i := (up + m + N) % N
		if absi(m) <= deck:
			t.over[i] = 1
			t.glass[i] = 1
		var c := smoothstep(0.0, 1.0, 1.0 - clampf((absi(m) - deck) * t.ds / WALL_TAPER, 0.0, 1.0))
		t.wall_at[i] = minf(t.wall_at[i], lerpf(t.wall, t.half + OVER_WALL, c))
	var flat := tunnel_half(t, lo, up) - 4.0  # it starts to climb just before it comes out
	var reach2 := ceili((flat + DIP_RAMP + WALL_TAPER) / t.ds)
	for m in range(-reach2, reach2 + 1):
		var i := (lo + m + N) % N
		var d := absf(m * t.ds) - flat
		var f := clampf(1.0 - d / DIP_RAMP, 0.0, 1.0)
		t.hgt[i] = minf(t.hgt[i], -DIP_H * f * f * (3.0 - 2.0 * f))
		var c := smoothstep(0.0, 1.0, 1.0 - clampf((d - DIP_RAMP) / WALL_TAPER, 0.0, 1.0))
		t.wall_at[i] = minf(t.wall_at[i], lerpf(t.wall, t.half + UNDER_WALL, c))


## Half the length of an ice tunnel, along the road below.
static func tunnel_half(t: Track, lo: int, up: int) -> float:
	var turn := t.heading(lo) - t.heading(up)
	return (t.half + OVER_WALL + (t.half + UNDER_WALL) * absf(cos(turn))) / maxf(absf(sin(turn)), 0.35) + DIP_ROOF


## Half the length of a deck over a road crossed at an angle (its sine and cosine).
static func deck_half(t: Track, sine: float, cosine: float) -> float:
	return (t.half + UNDER_WALL + 1.8 + (t.half + OVER_WALL) * cosine) / sine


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

static func step_car(c: Car, dt: float, tun: Dictionary, t: Track) -> void:
	_step_clean(c, dt, tun, t)


## Skidit, rebuilt clean (Guillaume, 2026-12-20, after a critique of the Skidit model as a pile of
## patches: "go for rebuild"; 2026-12-21, after playing it: "quality is good. So make it the default
## behavior, remove the old ones": the only model now, the old Skidit model and the realistic ones are
## in git history before PR "Skidit clean is the only physics"). The same idea as Skidit (the wheel asks
## for a slide angle) with one small model under it and no special cases:
##  - The wheel asks for a slide angle (`clean_want`) plus the little slip a grip turn needs. The tail
##    only breaks loose from a hard swing; once sideways the drift holds itself and the wheel sets how
##    far, until the car is straight again. Nothing knows where the road goes.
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
	# in by a hard swing, held while sideways, out once straight: as a tyre does, past its peak it
	# lets go, and once nearly straight it bites again
	"enter_lo": 0.88,   # the tail starts to go at this share of `wheel_from`
	"held_lo": 0.12, "held": 0.2,  # rad of slide: from held_lo the drift begins to hold itself, by `held` it does
	"in_k": 0.8,        # x hold while the angle grows
	"out_k": 1.8,       # x hold while the angle comes off
	"regrip": 0.14, "regrip_k": 2.5,  # under this slide (rad), easing off: the tyres bite, x this again
	"swing": 1.8,       # rad/s: the fastest the tail swings into a slide or across to the other side
	# turning without a drift (Guillaume, 2026-12-23: "either I don't drift and I cannot turn around
	# corners, or I drift and turn too much"): tyres that roll hold more than tyres that slide, and
	# leaning on them costs speed, so a hard grip turn slows into its arc. From the wheel only.
	"grip_peak": 1.4, "grip_drag": 0.36,
	"grip_curve": 1.0,  # grip turn = the most the tyres hold x (wheel / where the slide starts) ^ this
	"arc_lo": 0.2, "arc_from": 0.1, "arc_to": 1.0,  # in a drift the wheel draws the arc: a light one uses
	# arc_lo of the tyres' side force (a wide arc), full lock all of it (the tightest)
	"ease": 3.0,        # 1/s: how quickly a drift comes down to a shallower angle when the wheel is eased
	"slow_from": 6.0, "slow_to": 10.0,  # m/s: under slow_to the slide asked for fades out, gone at slow_from
	"scrub": 1.6,       # side force dragging along the path, x its share (1 = a flat tyre; more: the body's scrub too)
	"scrub_full": 20.0, # m/s: under this the scrub fades (as the speed squared), so a drift settles at a pace instead of bogging down
	"spin_loss": 0.45,  # share of the engine lost to wheelspin at 26 degrees of slide and over, none when straight
	"lift": 0.7,        # how much the automatic foot lifts at full lock (hardly any before 0.8 of the wheel)
	"yaw_tarmac": 14.0, "yaw_gravel": 8.0, "yaw_ice": 10.0,  # 1/s: how quickly the turning settles
	# (ice 8 until it became the only model, 2026-12-21: a clumsy test thumb left the ice road
	# ~9.7 times a run vs ~7.8 on tarmac; at 10, 8.0)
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
	var let_go := 2.6
	var held_lo := 0.12
	var grip_peak := 1.3
	var grip_drag := 0.3
	var held := 0.2
	var arc_lo := 0.3
	var arc_from := 0.1
	var arc_to := 0.7
	var ease_k := 3.0
	var scrub_full := 20.0
	var spin_loss := 0.45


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
	k.let_go = gk(tun, "let_go", ground)
	k.held_lo = _ck(tun, "held_lo")
	k.held = _ck(tun, "held")
	k.grip_peak = _ck(tun, "grip_peak")
	k.grip_drag = _ck(tun, "grip_drag")
	k.arc_lo = _ck(tun, "arc_lo")
	k.arc_from = _ck(tun, "arc_from")
	k.arc_to = _ck(tun, "arc_to")
	k.ease_k = _ck(tun, "ease", ground)
	k.scrub_full = _ck(tun, "scrub_full")
	k.spin_loss = _ck(tun, "spin_loss")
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


const HOLD_FROM := 0.05   # a drift's lightest wheel (a thumb resting near the middle has let go)
const HOLD_FULL := 0.15   # ...and the wheel that holds the shallowest drift, `angle_from`


## The angle a drift is held at by a wheel turned its way (0..1): none with the wheel let go,
## `angle_from` with a light one, on to the spin guard at full lock.
static func held_angle(k: CleanK, a: float) -> float:
	if a <= HOLD_FROM:
		return 0.0
	if a < HOLD_FULL:
		return k.b0 * (a - HOLD_FROM) / (HOLD_FULL - HOLD_FROM)
	return k.b0 + (k.spin - k.b0) * (a - HOLD_FULL) / (1.0 - HOLD_FULL)


## The wheel (0..1) that holds a drift at `angle` (rad): held_angle the other way round.
static func held_wheel(k: CleanK, angle: float) -> float:
	return clampf(HOLD_FULL + (1.0 - HOLD_FULL) * (angle - k.b0) / (k.spin - k.b0), HOLD_FULL, 1.0)


## The slide angle a wheel asks for (rad, signed) when the car is at slide angle `bs`. Gripping: none,
## until the wheel is thrown past `wheel_from`. Already sideways that way: the drift holds itself, and
## the wheel only sets how far. There is no drift switch: the slide itself is the memory.
static func clean_want(k: CleanK, wheel: float, bs: float) -> float:
	var a := absf(wheel)
	var thrown := smoothstep(k.lo, k.s0, a)
	var sideways := smoothstep(k.held_lo, k.held, bs * signf(wheel))
	return signf(wheel) * held_angle(k, a) * maxf(thrown, sideways)


## One step of Skidit clean: [path turn rate, new yaw rate, speed change per second, throttle,
## understeer]. s speed, bs slide angle, r yaw rate, mu grip share under the wheels, top speed.
static func clean_rates(k: CleanK, wheel: float, s: float, bs: float, r: float, mu: float, top: float, draft: float, grass: bool, dt: float) -> Array:
	var sp := maxf(s, 4.0)
	var A := k.A0 * mu  # the most the tyres can push sliding (m/s^2)
	# 0 gripping .. 1 in a drift, and the wheel the drift's way (< 0: countersteer)
	var sideways := smoothstep(k.held_lo, k.held, absf(bs))
	var into := wheel * signf(bs)
	var most := A * lerpf(k.grip_peak, 1.0, sideways)  # rolling, they hold more
	# what the wheel asks for: a grip turn (the slip it takes) and a slide angle on top
	var w_grip := minf(k.grip_turn * 1.6 / (1.0 + s / 28.0), most / sp * 0.95) * minf(1.0, s / 9.0)
	# a grip turn: gentle for small wheels (so holding a straight is easy), up to all the tyres can
	# hold by the time the tail starts to step out (Guillaume, 2026-12-20: "When I'm going forwards
	# and I want to turn, the car doesn't turn. Until suddenly it drifts. I should be able to turn
	# without drifting": the grip turn only reached its full strength at the slide point, past where
	# the slide had already begun, so the tightest grip turn was half what the tyres allow)
	var wf := clampf(absf(wheel) / k.lo, 0.0, 1.0)
	var w_cmd := signf(wheel) * w_grip * pow(wf, k.grip_curve)
	# a slow car can't hold a slide (sideways, the tyres drag as hard at any speed, so it would never
	# pick up speed again): under slow_to the angle asked for fades out
	var want := clean_want(k, wheel, bs) * clampf((s - k.slow_from) / (k.slow_to - k.slow_from), 0.0, 1.0) + w_cmd / k.stiff * (1.0 - sideways)
	want = clampf(want, -k.spin, k.spin)
	# the tyres: side force from the slip, capped by grip, across the nose
	var side := clampf(k.stiff * sp * bs, -most, most)  # m/s^2, + bends the path toward +
	var under := clampf((absf(k.stiff * sp * bs) - A) / A, 0.0, 1.0)
	# the automatic foot: full throttle, eased off as the wheel asks for more angle than the slide
	# point's (the one coordination a single input needs: lifting tightens the arc)
	var deep := clampf((absf(want) - k.b0) / maxf(0.05, k.spin - k.b0), 0.0, 1.0)
	var thr := 1.0 - k.lift * pow(deep, 4.0)  # (mostly near full lock: the brake for a hairpin)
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
	var turning := drive  # (lifting slows the car, it doesn't open the arc: full lock stays the tightest)
	if drive > 0.0 and want != 0.0 and signf(bs) == signf(want):
		var slid := clampf((absf(bs) - 0.12) / 0.25, 0.0, 1.0)
		turning = maxf(drive, k.push * A * slid)
	# in a drift the wheel draws the arc as well as the angle (Guillaume, 2026-12-23: "Drift is not yet
	# ok"): sideways tyres used to pull as hard as they could whatever the wheel did, so every drift cut
	# to the inside of its bend and had to be let go and thrown again, five to seven times a long bend
	var arc := lerpf(1.0, lerpf(k.arc_lo, 1.0, clampf((into - k.arc_from) / (k.arc_to - k.arc_from), 0.0, 1.0)), sideways)
	var lat := (side * cos(bs) + turning * sin(bs)) * arc
	# speed: sideways, what is left of the spinning wheels' push once the slide's scrub is paid, and never
	# more than the engine gives. It only depends on the angle, so the car pulls harder the more it
	# straightens, whether the wheel holds the drift, lets go or countersteers (Guillaume, 2026-12-24:
	# "the car does not accelerate back until perfectly straight ... The car should accelerate more the
	# more it straightens")
	var scrub := k.scrub * minf(1.0, pow(s / k.scrub_full, 2.0)) * absf(side * sin(bs))
	var lon := drive * cos(bs)
	if drive > 0.0:
		# (some of the engine goes into spinning the wheels, less and less as they line up)
		lon *= 1.0 - k.spin_loss * minf(1.0, absf(bs) / 0.45)
		lon = minf(lon, k.push * A * thr * cos(bs) - scrub)
	else:
		lon -= scrub
	# a grip turn costs speed for the turn the wheel asks for, not for what is left of a slide
	lon -= k.grip_drag * minf(absf(side), absf(w_cmd) * sp) * (1.0 - sideways)
	var path_rate := lat / sp
	# the nose: toward the angle asked for, through its turning momentum
	# into a slide at in_k of the hold rate. Out of it: the wheel let go, the slide runs out at `let_go`;
	# eased to less angle, it comes down at `ease`; countersteered, it answers at out_k. Once nearly
	# straight the tyres bite and pull it the rest of the way at regrip_k more
	var err := wrap_angle(want - bs)
	var kh := k.hold * k.in_k
	var easing := absf(want) < k.regrip or (signf(want) == signf(bs) and absf(want) < absf(bs))
	if absf(want) < absf(bs) or signf(want) != signf(bs):
		kh = k.ease_k if into > HOLD_FULL else lerpf(k.let_go, k.hold * k.out_k, clampf(-into / 0.3, 0.0, 1.0))
		if absf(bs) < k.regrip and absf(want) < k.regrip:
			kh = k.hold * k.out_k * k.regrip_k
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
	if c.air:
		_step_air(c, dt, tun, t, ao)
		return
	c.surface = "road" if ao <= t.half else ("kerb" if ao <= t.half + 1.4 and t.kerb_side[c.idx] == int(signf(c.off)) else ("apron" if ao <= t.half + t.apron else "grass"))
	if c.level == 1 and ao > t.half:
		c.surface = "kerb"  # a bridge's paved edge, up to its railing: no grass, and no trip off the track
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
		if dir != 0 and dir * wrap_angle(c.h - c.va) > _ck(tun, "held"):
			w0 = 0.35  # already sideways that way: the key holds the drift at once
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


## Over a jump: no tyres on the ground, so the path carries straight on and nothing slows the car.
## The wheel still swings the nose toward the slide it asks for (straight with the wheel let go), so
## a drift can be set up in the air and is on as soon as the car lands.
const AIR_TURN := 1.5  # rad/s, the fastest the nose swings in the air


static func _step_air(c: Car, dt: float, tun: Dictionary, t: Track, ao: float) -> void:
	c.surface = "road"
	c.understeer = 0.0
	c.throttle = 1.0
	var steer := clampf(c.in_steer, -1.0, 1.0)
	var want := clean_want(clean_k(tun, ground_of(t.def)), steer if absf(steer) >= 0.04 else 0.0, wrap_angle(c.h - c.va))
	var r := clampf(wrap_angle(want - (c.h - c.va)) * 4.0, -AIR_TURN, AIR_TURN)
	c.r += (r - c.r) * minf(1.0, 10.0 * dt)
	c.h = wrap_angle(c.h + c.r * dt)
	c.body_slip = wrap_angle(c.h - c.va)
	c.steer += (steer * 0.45 - c.steer) * minf(1.0, dt * 14.0)
	c.x += c.vx * dt
	c.y += c.vy * dt
	_after_move(c, dt, tun, t, ao, t.heading(c.idx), absf(c.body_slip))


## The car's height: on the road's, except off a jump's lip (or its far edge), where the ground
## drops away faster than the car falls and it flies until it meets the ground again.
static func _fly(c: Car, dt: float, t: Track) -> void:
	var g := t.height(c.idx, c.x, c.y)
	if not t.jumps:
		c.vz = (g - c.z) / dt
		c.z = g
		return
	if c.air:
		c.vz -= JUMP_G * dt
		c.z += c.vz * dt
		c.air_t += dt
		if c.z <= g:
			var climb := (g - t.height(c.idx, c.x - c.vx * dt, c.y - c.vy * dt)) / dt
			c.land = maxf(c.land, climb - c.vz)
			c.vz = climb
			c.z = g
			c.air = false
		return
	var climb := (g - c.z) / dt
	if c.vz - climb > 2.0:  # (less is the ramp's own bumps between samples)
		c.air = true
		c.air_t = 0.0
		c.z += c.vz * dt
	else:
		c.vz = climb
		c.z = g


## What every handling model shares once the car has moved: the tyre walls, dirt dragged off the
## grass, the wrong-way check, skid effects.
static func _after_move(c: Car, dt: float, tun: Dictionary, t: Track, ao: float, tangent: float, slide: float) -> void:
	# tyre walls: slide along them
	var wall := minf(t.wall, t.wall_at[c.idx]) if t.wall_at.size() > c.idx else t.wall
	if t.wall > 1e6:
		wall = t.wall  # (tests: open ground)
	if ao > wall:
		var i := c.idx
		var sg := signf(c.off)
		var wnx := t.nx[i] * sg
		var wny := t.ny[i] * sg
		c.x -= wnx * (ao - wall)
		c.y -= wny * (ao - wall)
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
	_fly(c, dt, t)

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
	c.skid = 0.0 if c.surface == "grass" or c.air else minf(1.0, maxf(0.0, (slide - 0.12) * 3.0) * minf(1.0, c.s / 10.0))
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
	if t.glass.size() > c.idx and t.glass[c.idx] == 1:
		mu = minf(mu, tun.ice) * GLASS
	c.grip = mu
	return mu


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
			if absf(A.x - B.x) > 6.0 or absf(A.y - B.y) > 6.0 or absf(A.z - B.z) > 1.8:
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
		if car.is_player and not pt.is_empty():
			if car.tun.is_empty():
				car.tun = race.tun.duplicate()
			car.tun.merge(pt, true)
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
	car.z = t.height(i, car.x, car.y)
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
	car.z = t.height(i, car.x, car.y)
	car.vz = 0.0
	car.air = false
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
				if o == c or absf(o.z - c.z) > 1.8:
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
