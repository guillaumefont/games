class_name Tracks
extends RefCounted
## The circuits: control points of a closed centreline (metres), driven in point order.
## Only drift tracks since 2026-12-12 (Guillaume, asked whether to drop the old racing circuits from the
## whole game: "Yes remove"; git history keeps them). Every mode races them; the car picks the ground
## (Guillaume: the road/dirt choice "is now implied by the car choice"): rally cars drive the dirt
## version, every other car the tarmac one.
## width: road width (widened ~25% on 2026-12-07, Guillaume: "Make the road larger"). runoff: grass between the kerb and the tyre wall. theme: the look.
## surface: "tarmac" (default), "gravel" (dirt: looser, no kerbs) or "ice" (frozen lakes). The
## ground decides who races there: its world's two classes (Sim.WORLDS).
## A track that sets its own surface is dedicated to it (Tracks.dedicated): raced only by its class,
## listed as it is, with no dirt version.

const ALL := [
	# A drift track (Guillaume, 2026-12-11, after playing drift mode: "Sliding feels good but the track
	# is not appropriate. Design a special track to chain good drifts"). Raced in Drift mode only.
	# Redrawn 2026-12-12 after "make various bend radius and length" and three reference drift mats he
	# sent ("Here is an example of a good drift track layouts"): an original layout in their spirit.
	# A long main straight into a big sweeper, a fold back into the infield with a tight pocket, a
	# long sweeping top, a hairpin, an S that drops through the middle, a second pocket, and a wide
	# sweeper home. Roads packed close (narrow infields, low run-off) like a drift mat, bends from a
	# 13 m pocket to 60 m+ sweepers.
	{
		"id": "driftpark", "name": "Drift Park", "blurb": "Built to slide: pockets, sweepers, an S through the middle", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "desert",
		"points": [[0, 0], [68, 0], [136, 0], [183, -10], [211, -42], [212, -85], [194, -119], [162, -128], [136, -109], [128, -81], [102, -64], [76, -76], [72, -110], [89, -140], [128, -157], [170, -166], [204, -183], [208, -212], [178, -225], [128, -223], [76, -217], [34, -200], [17, -170], [26, -136], [21, -102], [-8, -81], [-34, -100], [-44, -136], [-76, -144], [-106, -128], [-110, -85], [-94, -42], [-60, -8]],
	},
	# More drift tracks (Guillaume, 2026-12-12: yes to more tracks in Drift Park's style, "drop the ones
	# that are not fit"). Original layouts, packed like a drift mat, each with its own character.
	{
		"id": "harbourhook", "name": "Harbour Hook", "blurb": "A long carousel, a hooked pocket, a fast top", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "harbour",
		"points": [[0, 0], [100, 0], [190, 0], [228, -20], [240, -60], [220, -100], [180, -112], [140, -100], [105, -78], [70, -90], [55, -125], [70, -160], [110, -175], [160, -180], [205, -195], [220, -230], [195, -258], [140, -262], [70, -255], [10, -235], [-25, -200], [-30, -150], [-55, -115], [-95, -100], [-115, -65], [-100, -25], [-60, -4]],
	},
	{
		"id": "snowsnake", "name": "Snow Snake", "blurb": "Flick through the snake, then two hairpins", "laps": 2,
		"width": 17.5, "runoff": 6.0, "theme": "snow",
		"points": [[0, 0], [80, 0], [150, 0], [180, -10], [188, -28], [176, -44], [150, -50], [110, -50], [70, -55], [42, -84], [58, -120], [40, -156], [70, -186], [125, -192], [160, -170], [190, -150], [215, -165], [218, -200], [195, -235], [150, -250], [90, -260], [20, -250], [-35, -225], [-70, -185], [-84, -140], [-80, -90], [-64, -38], [-38, -3]],
	},
	{
		"id": "pinering", "name": "Pine Ring", "blurb": "Fast sweepers round a keyhole infield", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "pines", "medal_k": 1.7,
		"points": [[0, 0], [120, 0], [220, 5], [275, 35], [290, 90], [265, 140], [215, 155], [175, 140], [140, 120], [100, 125], [70, 160], [80, 205], [120, 225], [170, 230], [230, 245], [250, 285], [220, 315], [150, 320], [60, 310], [-10, 290], [-55, 250], [-70, 190], [-45, 140], [-70, 90], [-60, 35], [-35, 8]],
	},
	{
		"id": "mesa", "name": "Mesa Bends", "blurb": "Long linked bends round a twisty middle", "laps": 2,
		"width": 17.0, "runoff": 5.0, "theme": "desert",
		"points": [[0, 0], [110, 0], [190, -15], [240, -60], [245, -120], [210, -160], [150, -165], [110, -140], [95, -100], [60, -80], [20, -95], [0, -135], [20, -180], [70, -210], [140, -225], [200, -240], [215, -275], [180, -295], [100, -290], [20, -280], [-60, -250], [-100, -200], [-100, -130], [-120, -80], [-100, -30], [-55, -4]],
	},
	# Dirt-only drift tracks (Guillaume, 2026-12-15: "Did you create dedicated circuits for dirt?" ...
	# "Yes, do it"). Drawn for dirt's feel rather than shared with tarmac: dirt lets go progressively
	# and runs slower (top_gravel), so these trade tight pockets for long sweepers and chains of
	# alternating bends to swing the car from one slide into the next (the pendulum flick), on wider
	# gravel. Rally cars only; no tarmac version.
	{
		"id": "timberflick", "name": "Timber Flick", "blurb": "Dirt only: a pendulum of flicks, then a long carousel", "laps": 2,
		"width": 18.0, "runoff": 6.0, "theme": "forest", "surface": "gravel",
		"points": [[0, 0], [80, 0], [150, 0], [195, -22], [240, -4], [285, -26], [330, -6], [375, -28], [398, -72], [380, -118], [335, -142], [280, -142], [240, -125], [215, -92], [180, -76], [148, -96], [140, -138], [115, -175], [65, -188], [20, -165], [-5, -120], [-35, -85], [-72, -72], [-95, -40], [-80, -10], [-45, 0]],
	},
	{
		"id": "quarrysweep", "name": "Quarry Sweep", "blurb": "Dirt only: huge open sweepers round the pit", "laps": 2,
		"width": 18.0, "runoff": 6.0, "theme": "quarry", "surface": "gravel",
		"points": [[0, 0], [100, 0], [170, -15], [215, -55], [220, -105], [190, -140], [150, -150], [115, -172], [108, -212], [135, -245], [185, -255], [245, -245], [292, -218], [318, -172], [318, -120], [300, -80], [318, -35], [318, 15], [282, 48], [228, 72], [170, 58], [118, 78], [60, 98], [0, 88], [-45, 58], [-55, 22], [-35, 2]],
	},
	{
		"id": "moorsnake", "name": "Moor Snake", "blurb": "Dirt only: switchbacks over the heather", "laps": 2,
		"width": 18.0, "runoff": 6.0, "theme": "heath", "surface": "gravel",
		"points": [[0, 0], [90, 0], [150, -5], [185, -30], [190, -65], [165, -90], [125, -95], [85, -105], [65, -135], [80, -170], [120, -185], [165, -195], [200, -220], [205, -255], [175, -280], [120, -285], [60, -275], [10, -255], [-20, -220], [-15, -180], [-35, -150], [-70, -135], [-90, -100], [-80, -60], [-60, -30], [-35, -5]],
	},
	# Ice tracks (Guillaume, 2026-12-15: "Did you create dedicated circuits for dirt and ice?", then
	# "Yes, do it. And develop dedicated cars as well"). Ploughed out of frozen lakes, raced by the ice
	# cars only. Wider than the tarmac tracks and built from long, open bends: on ice the slide starts
	# early and floats, so the bends give it room to be set up and carried.
	{
		"id": "frozenlake", "name": "Frozen Lake", "blurb": "Ice only: long sweepers round the lake, one tight pocket", "laps": 2,
		"width": 20.0, "runoff": 7.0, "theme": "lake", "surface": "ice",
		"points": [[0, 0], [120, 0], [210, 0], [250, -18], [264, -58], [255, -105], [222, -140], [175, -150], [135, -140], [112, -112], [80, -92], [42, -100], [22, -135], [38, -178], [90, -205], [170, -218], [228, -235], [255, -272], [245, -315], [200, -338], [120, -342], [35, -338], [-45, -320], [-92, -282], [-105, -228], [-85, -180], [-112, -130], [-108, -62], [-72, -12]],
	},
	{
		"id": "glacier", "name": "Glacier Run", "blurb": "Ice only: an ice slalom and two hairpins", "laps": 2,
		"width": 20.0, "runoff": 7.0, "theme": "glacier", "surface": "ice",
		"points": [[0, 0], [100, 0], [180, 0], [228, -22], [240, -70], [205, -105], [160, -105], [120, -125], [110, -170], [140, -210], [200, -225], [250, -258], [252, -310], [205, -340], [130, -335], [70, -305], [20, -330], [-40, -345], [-100, -320], [-125, -265], [-95, -215], [-120, -160], [-95, -105], [-120, -50], [-80, -8]],
	},
	{
		"id": "polarring", "name": "Polar Ring", "blurb": "Ice only: a fast ring with a folded infield", "laps": 2,
		"width": 20.0, "runoff": 7.0, "theme": "lake", "surface": "ice",
		"points": [[0, 0], [130, 0], [240, 10], [300, 55], [305, 125], [265, 175], [205, 180], [160, 150], [115, 160], [100, 210], [135, 255], [200, 265], [255, 290], [255, 340], [205, 365], [120, 362], [30, 350], [-40, 320], [-80, 265], [-60, 205], [-95, 150], [-90, 80], [-60, 22]],
	},
]



## A track driven the other way round: same ground, new corners.
static func reversed(def: Dictionary) -> Dictionary:
	var d := def.duplicate(true)
	var p: Array = def.points
	var q := [p[0]]
	for i in range(p.size() - 1, 0, -1):
		q.append(p[i])
	d.points = q
	d.id = def.id + "-r"
	d.name = def.name + " Reverse"
	d.reverse = true
	return d


## A drift track's dirt version (Guillaume, 2026-12-12, asked whether to keep a dirt drift mode: "maybe
## even the same tracks, but as dirt or as asphalt"): the same layout on gravel, raced by rally cars,
## with a dirt look for its theme.
const DIRT_THEMES := {"desert": "quarry"}


## A track built for one ground (a dirt-only track): it sets its own surface, has no other version,
## and only its class drives it.
static func dedicated(def: Dictionary) -> bool:
	return def.has("surface")


static func dirt(def: Dictionary) -> Dictionary:
	var d := def.duplicate(true)
	d.id = def.id + "-dirt"
	d.name = def.name + " Dirt"
	d.surface = "gravel"
	d.theme = DIRT_THEMES.get(def.theme, "forest")
	return d


## The ground a circuit is on: "tarmac" (road), "gravel" (dirt) or "ice".
static func surface(def: Dictionary) -> String:
	return def.get("surface", "tarmac")


## The circuits as the menus list them: each one both ways round, the shared ones on tarmac (the car
## picked afterwards decides the ground, see on_ground), the dirt-only ones as they are.
static func listed() -> Array:
	var out := []
	for d in ALL:
		out.append_array([d.id, d.id + "-r"])
	return out


## Every circuit the game can run: each both ways round, on tarmac and on dirt.
static func variants() -> Array:
	var out := []
	for d in ALL:
		out.append_array([d.id, d.id + "-r"])
		if not dedicated(d):
			out.append_array([d.id + "-dirt", d.id + "-dirt-r"])
	return out


## A listed circuit on the ground a class of car drives: dirt for rally cars, tarmac for the rest.
static func on_ground(id: String, cls: String) -> String:
	var rev := id.ends_with("-r")
	var base := id.trim_suffix("-r").trim_suffix("-dirt")
	for d in ALL:
		if d.id == base and dedicated(d):
			return id  # a dirt-only track stays itself
	return base + ("-dirt" if Sim.world_of(cls) == "gravel" else "") + ("-r" if rev else "")


## The circuits of a world (Guillaume, 2026-12-16: "pick the world first"), as raced: tarmac = the
## shared tracks; dirt = the dirt-only tracks, then the shared ones' dirt versions; ice = the ice
## tracks. Driven forward: the way round is an option on the circuit, not a circuit of its own
## (Guillaume, 2026-12-17: "Make reverse an option instead of a completely separate track"), see way().
static func in_world(world: String) -> Array:
	var out := []
	for d in ALL:
		if dedicated(d) and surface(d) == world:
			out.append(d.id)
	if world == "tarmac" or world == "gravel":
		var sfx := "-dirt" if world == "gravel" else ""
		for d in ALL:
			if not dedicated(d):
				out.append(d.id + sfx)
	return out


## A circuit id driven forward or the other way round.
static func way(id: String, rev: bool) -> String:
	var base := id.trim_suffix("-r")
	return base + "-r" if rev else base


## The menu's id for any variant (its tarmac version).
static func menu_id(id: String) -> String:
	return on_ground(id, "")


static func by_id(id: String) -> Dictionary:
	var base := id.trim_suffix("-r")
	var on_dirt := base.ends_with("-dirt")
	base = base.trim_suffix("-dirt")
	for d in ALL:
		if d.id == base:
			var v: Dictionary = dirt(d) if on_dirt and not dedicated(d) else d
			return reversed(v) if id.ends_with("-r") else v
	return ALL[0]
