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
		"id": "driftpark", "name": "Drift Park", "blurb": "Built to slide: three hairpins, a pocket, an S through the middle", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "desert",
		"points": [[0, 0], [37, 0], [74, 0], [110, 0], [147, 0], [162, -1], [176, -5], [190, -11], [211, -22], [223, -32], [232, -44], [249, -80], [251, -85], [252, -91], [254, -122], [256, -153], [255, -159], [252, -165], [247, -169], [240, -170], [231, -168], [225, -163], [222, -157], [218, -132], [214, -107], [212, -100], [207, -95], [200, -92], [179, -87], [158, -82], [150, -82], [143, -85], [126, -98], [114, -112], [110, -130], [110, -169], [108, -193], [106, -215], [103, -223], [97, -228], [90, -230], [83, -230], [77, -229], [71, -225], [68, -219], [56, -182], [55, -175], [57, -167], [61, -161], [65, -156], [70, -148], [71, -139], [68, -130], [62, -123], [45, -111], [36, -108], [26, -109], [18, -115], [5, -131], [-8, -148], [-11, -153], [-29, -187], [-31, -193], [-38, -223], [-41, -229], [-46, -233], [-53, -235], [-60, -235], [-67, -233], [-73, -228], [-76, -221], [-80, -192], [-85, -163], [-86, -157], [-96, -131], [-105, -104], [-108, -90], [-107, -76], [-102, -55], [-97, -34], [-90, -19], [-77, -8], [-60, -3], [-30, -2]],
	},
	# Redrawn 2026-12-18 with the four below (Guillaume: "I want tighter bends and hairpins"): the
	# curvature smoothing (PR 549) had opened every bend to 17-31 m. Now each has two or three 16 m
	# hairpins, pockets down to 18 m, and a sweeper winding tighter into each hairpin (that is where
	# a drift sheds the speed for it). Drawn as corners with a radius in tools/tracks/draw.py, which
	# prints these points: edit the corners there, not the points here.
	# More drift tracks (Guillaume, 2026-12-12: yes to more tracks in Drift Park's style, "drop the ones
	# that are not fit"). Original layouts, packed like a drift mat, each with its own character.
	{
		"id": "harbourhook", "name": "Harbour Hook", "blurb": "A carousel winding into a hairpin, a fast top, a hooked return", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "harbour",
		"points": [[0, 0], [34, 0], [68, 0], [103, 0], [137, 0], [150, -1], [162, -6], [185, -16], [207, -27], [222, -38], [230, -54], [237, -80], [244, -106], [245, -114], [245, -141], [245, -169], [244, -175], [241, -180], [236, -184], [229, -185], [219, -183], [213, -179], [210, -172], [206, -152], [202, -131], [200, -125], [195, -120], [189, -117], [156, -109], [147, -109], [138, -112], [131, -119], [112, -148], [108, -152], [88, -172], [68, -192], [59, -198], [48, -202], [21, -208], [-7, -214], [-13, -215], [-43, -215], [-74, -215], [-80, -214], [-85, -211], [-89, -206], [-90, -199], [-88, -189], [-84, -183], [-77, -180], [-43, -174], [-35, -171], [-29, -165], [-26, -157], [-27, -148], [-38, -116], [-41, -110], [-45, -106], [-75, -81], [-85, -67], [-87, -50], [-81, -34], [-71, -20], [-58, -8], [-42, -3], [-21, -2]],
	},
	{
		"id": "snowsnake", "name": "Snow Snake", "blurb": "Flick through the snake, then two hairpins", "laps": 2,
		"width": 17.5, "runoff": 6.0, "theme": "snow",
		"points": [[0, 0], [32, 0], [64, 0], [96, 0], [128, 0], [140, -1], [151, -5], [185, -22], [196, -32], [201, -47], [204, -78], [203, -84], [200, -90], [195, -94], [188, -95], [183, -95], [177, -94], [172, -91], [168, -86], [160, -68], [156, -62], [151, -59], [144, -57], [120, -56], [111, -57], [103, -63], [91, -77], [84, -82], [75, -83], [67, -80], [54, -71], [46, -67], [37, -69], [29, -74], [15, -94], [12, -100], [11, -108], [17, -143], [24, -157], [36, -166], [66, -177], [96, -188], [100, -190], [105, -191], [141, -195], [177, -200], [183, -200], [208, -200], [234, -200], [240, -201], [245, -204], [249, -209], [250, -216], [248, -226], [243, -232], [236, -235], [203, -240], [170, -245], [136, -250], [102, -254], [68, -259], [60, -259], [52, -258], [14, -251], [-23, -243], [-38, -237], [-49, -226], [-64, -203], [-79, -180], [-83, -170], [-85, -158], [-85, -130], [-85, -101], [-84, -90], [-80, -80], [-71, -60], [-62, -40], [-53, -27], [-40, -18], [-20, -9]],
	},
	{
		"id": "pinering", "name": "Pine Ring", "blurb": "Fast sweepers into two hairpins, a keyhole infield", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "pines", "medal_k": 1.7,
		"points": [[0, 0], [34, 0], [68, 0], [102, 0], [136, 0], [170, 0], [180, 1], [190, 2], [211, 8], [232, 13], [249, 20], [262, 31], [272, 46], [284, 72], [287, 85], [286, 99], [276, 137], [275, 143], [273, 164], [272, 185], [269, 193], [263, 198], [256, 200], [251, 200], [243, 198], [238, 194], [235, 187], [227, 151], [225, 145], [220, 140], [214, 137], [185, 129], [156, 122], [150, 121], [144, 122], [124, 129], [103, 136], [96, 140], [91, 146], [88, 153], [85, 174], [82, 195], [83, 209], [91, 221], [111, 241], [131, 261], [141, 268], [152, 272], [190, 279], [227, 285], [236, 289], [243, 297], [247, 307], [245, 317], [240, 331], [236, 339], [229, 344], [220, 346], [189, 347], [158, 348], [127, 350], [120, 350], [113, 349], [78, 342], [43, 336], [37, 335], [-2, 333], [-40, 331], [-47, 329], [-53, 323], [-55, 315], [-55, 309], [-54, 303], [-50, 297], [-44, 294], [-24, 288], [-5, 283], [2, 278], [7, 271], [8, 262], [4, 254], [-13, 233], [-29, 211], [-48, 183], [-65, 158], [-69, 150], [-70, 141], [-70, 114], [-70, 87], [-69, 80], [-68, 73], [-55, 40], [-48, 27], [-36, 18]],
	},
	{
		"id": "mesa", "name": "Mesa Bends", "blurb": "Long bends into two hairpins, a twisty middle", "laps": 2,
		"width": 17.0, "runoff": 5.0, "theme": "desert",
		"points": [[0, 0], [32, 0], [65, 0], [97, 0], [129, 0], [140, -1], [150, -3], [176, -11], [203, -20], [218, -28], [230, -40], [251, -73], [254, -80], [255, -88], [257, -111], [258, -133], [257, -140], [253, -145], [248, -149], [242, -150], [232, -148], [226, -144], [223, -137], [218, -109], [215, -101], [209, -96], [201, -94], [181, -92], [160, -91], [151, -92], [143, -97], [120, -120], [113, -124], [105, -125], [98, -123], [72, -107], [65, -105], [57, -106], [50, -110], [29, -131], [25, -137], [23, -144], [24, -152], [35, -184], [43, -197], [57, -204], [93, -212], [129, -220], [165, -230], [199, -240], [224, -246], [248, -252], [254, -255], [258, -260], [260, -267], [260, -274], [258, -281], [253, -287], [246, -290], [215, -295], [183, -300], [177, -300], [140, -300], [104, -300], [67, -300], [60, -300], [53, -298], [27, -292], [1, -285], [-25, -279], [-39, -273], [-50, -264], [-68, -244], [-86, -225], [-93, -214], [-95, -201], [-95, -179], [-95, -156], [-96, -150], [-98, -145], [-108, -123], [-119, -102], [-122, -90], [-120, -78], [-107, -44], [-97, -29], [-80, -20], [-53, -13], [-27, -7]],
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
