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
		"id": "driftpark", "name": "Drift Park", "blurb": "Built to slide: long linked bends between two hairpins", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "desert",
		"points": [[0, 0], [12, 0], [24, 0], [36, 0], [48, 0], [60, 0], [72, 0], [84, 0], [96, 0], [108, 0], [121, 0], [133, 0], [145, 0], [157, 0], [169, -1], [180, -3], [191, -8], [201, -15], [210, -23], [216, -33], [221, -44], [224, -56], [225, -69], [225, -81], [225, -93], [225, -105], [225, -117], [225, -129], [225, -141], [225, -153], [225, -165], [225, -177], [222, -189], [217, -200], [208, -208], [196, -209], [188, -201], [184, -190], [181, -178], [178, -166], [172, -156], [164, -147], [154, -140], [142, -136], [130, -136], [118, -138], [107, -141], [95, -141], [83, -138], [73, -133], [64, -125], [57, -115], [53, -103], [52, -91], [50, -80], [43, -68], [34, -61], [22, -56], [10, -55], [-1, -58], [-11, -65], [-19, -74], [-25, -85], [-31, -95], [-37, -105], [-43, -116], [-50, -126], [-58, -134], [-69, -140], [-81, -143], [-91, -137], [-94, -125], [-90, -114], [-86, -102], [-82, -91], [-78, -80], [-74, -69], [-70, -57], [-66, -46], [-61, -35], [-54, -25], [-45, -17], [-35, -10], [-25, -4], [-13, -1]],
	},
	# Redrawn 2026-12-18 with the four below (Guillaume: "I want tighter bends and hairpins"), then
	# again 2026-12-19 after he played them ("too many small curves, that you can't really drift
	# around ... long curves, hairpins, continuous curves, not small sections"): a few long arcs
	# linked straight into each other, and hairpins fed by a long bend winding tighter into them.
	# Drawn as straights and arcs in tools/tracks/draw.py, which writes these points: edit the
	# walk there, not the points here.
	# More drift tracks (Guillaume, 2026-12-12: yes to more tracks in Drift Park's style, "drop the ones
	# that are not fit"). Original layouts, packed like a drift mat, each with its own character.
	{
		"id": "harbourhook", "name": "Harbour Hook", "blurb": "A long carousel, a hairpin hook, a long right-left home", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "harbour",
		"points": [[0, 0], [12, 0], [24, 0], [36, 0], [48, 0], [60, 0], [72, 0], [84, 0], [96, 0], [109, 0], [121, 0], [133, 0], [145, 0], [157, 0], [169, 0], [181, -1], [193, -4], [204, -9], [213, -16], [221, -25], [228, -36], [232, -47], [235, -59], [235, -71], [232, -82], [227, -94], [219, -103], [209, -110], [198, -115], [186, -116], [174, -116], [162, -116], [150, -118], [139, -123], [129, -130], [121, -139], [115, -149], [111, -160], [110, -172], [112, -184], [116, -197], [120, -208], [124, -219], [128, -231], [132, -242], [134, -254], [133, -266], [128, -277], [118, -281], [107, -277], [100, -267], [94, -256], [88, -246], [82, -235], [75, -225], [68, -215], [58, -208], [47, -203], [35, -200], [23, -200], [11, -203], [0, -206], [-12, -207], [-24, -205], [-35, -201], [-46, -195], [-55, -187], [-62, -177], [-67, -166], [-69, -155], [-70, -143], [-70, -131], [-70, -119], [-70, -106], [-70, -94], [-70, -82], [-70, -70], [-69, -58], [-66, -46], [-61, -35], [-54, -25], [-45, -17], [-36, -10], [-25, -4], [-13, -1]],
	},
	{
		"id": "snowsnake", "name": "Snow Snake", "blurb": "Flick through the snake, then two hairpins", "laps": 2,
		"width": 17.5, "runoff": 6.0, "theme": "snow",
		"points": [[0, 0], [12, 0], [24, 0], [36, 0], [48, 0], [60, 0], [72, 0], [84, 0], [96, 0], [108, 0], [120, 0], [132, 0], [144, 0], [156, 0], [168, 0], [180, 0], [193, 0], [205, -1], [217, -4], [227, -10], [236, -18], [242, -29], [246, -40], [247, -52], [247, -64], [247, -76], [247, -88], [247, -100], [247, -112], [247, -124], [247, -136], [247, -148], [247, -160], [247, -172], [246, -184], [241, -196], [233, -203], [221, -203], [211, -196], [208, -184], [206, -172], [203, -161], [197, -150], [188, -142], [178, -136], [166, -133], [154, -133], [142, -134], [130, -132], [119, -128], [109, -121], [100, -113], [94, -102], [89, -91], [82, -81], [73, -73], [64, -67], [53, -63], [41, -61], [29, -63], [17, -67], [8, -75], [1, -85], [-2, -97], [-2, -109], [-2, -121], [-2, -133], [-2, -145], [-3, -157], [-6, -169], [-12, -179], [-24, -183], [-34, -180], [-41, -170], [-44, -158], [-46, -147], [-48, -135], [-50, -123], [-52, -111], [-54, -99], [-56, -87], [-58, -75], [-60, -63], [-59, -51], [-56, -40], [-51, -29], [-44, -19], [-35, -11], [-24, -5], [-13, -1]],
	},
	{
		"id": "pinering", "name": "Pine Ring", "blurb": "Fast sweepers, a hairpin, a long keyhole bend", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "pines", "medal_k": 1.7,
		"points": [[0, 0], [11, 0], [23, 0], [35, 0], [47, 0], [59, 0], [71, 0], [83, 0], [95, 0], [107, 0], [119, 0], [132, 0], [144, 0], [156, 0], [168, 0], [180, 0], [192, 0], [204, 0], [216, -1], [228, -4], [239, -8], [249, -14], [259, -22], [266, -30], [273, -40], [278, -51], [282, -62], [284, -74], [284, -86], [284, -98], [284, -110], [284, -122], [284, -135], [284, -147], [284, -158], [284, -170], [283, -182], [281, -194], [277, -205], [271, -216], [263, -225], [254, -232], [243, -238], [232, -243], [221, -245], [209, -245], [197, -245], [185, -245], [173, -245], [161, -245], [149, -245], [137, -245], [125, -244], [113, -240], [102, -234], [96, -225], [97, -213], [104, -204], [116, -201], [128, -201], [140, -201], [152, -201], [164, -201], [176, -201], [188, -201], [200, -198], [210, -192], [218, -184], [223, -173], [225, -161], [224, -149], [219, -138], [212, -129], [202, -122], [190, -118], [178, -117], [166, -117], [154, -117], [142, -117], [130, -117], [118, -118], [106, -119], [95, -122], [84, -127], [73, -133], [63, -139], [52, -144], [41, -147], [29, -150], [17, -150], [5, -150], [-7, -150], [-19, -148], [-30, -144], [-41, -138], [-50, -131], [-59, -122], [-65, -112], [-70, -101], [-74, -89], [-75, -78], [-74, -66], [-72, -54], [-68, -43], [-62, -32], [-54, -23], [-45, -15], [-35, -9], [-24, -4], [-12, -1]],
	},
	{
		"id": "mesa", "name": "Mesa Bends", "blurb": "Long linked bends between two hairpins", "laps": 2,
		"width": 17.0, "runoff": 5.0, "theme": "desert",
		"points": [[0, 0], [11, 0], [23, 0], [35, 0], [47, 0], [59, 0], [71, 0], [83, 0], [95, 0], [107, 0], [119, 0], [131, 0], [143, 0], [155, 0], [167, 0], [179, 0], [191, 0], [203, 0], [215, 0], [227, 0], [239, -1], [251, -3], [262, -8], [272, -16], [280, -25], [286, -35], [290, -47], [291, -59], [289, -70], [285, -81], [277, -90], [270, -99], [262, -109], [254, -118], [247, -127], [239, -136], [230, -146], [222, -153], [210, -153], [200, -146], [197, -134], [192, -123], [184, -114], [175, -108], [164, -103], [152, -102], [140, -104], [129, -109], [120, -117], [113, -127], [108, -138], [101, -148], [91, -155], [80, -160], [68, -161], [57, -160], [46, -155], [37, -148], [29, -138], [24, -127], [17, -117], [8, -110], [-4, -106], [-16, -106], [-27, -109], [-38, -115], [-45, -123], [-53, -133], [-60, -142], [-68, -151], [-77, -159], [-88, -165], [-100, -168], [-111, -164], [-118, -154], [-117, -142], [-111, -132], [-105, -121], [-99, -111], [-93, -101], [-87, -90], [-81, -80], [-75, -70], [-69, -60], [-63, -49], [-57, -39], [-51, -28], [-43, -19], [-34, -11], [-24, -5], [-12, -1]],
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
