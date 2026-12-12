class_name Tracks
extends RefCounted
## The circuits: control points of a closed centreline (metres), driven in point order.
## width: road width (widened ~25% on 2026-12-07, Guillaume: "Make the road larger"). runoff: grass between the kerb and the tyre wall. theme: the look.
## class: the kind of car it is raced with (Sim.CLASSES, "gt" by default); surface: "tarmac"
## (default) or "gravel" (rally stages: looser, no kerbs).

const ALL := [
	{
		"id": "pines", "name": "Pine Hairpins", "blurb": "Tight and technical, drift heaven", "laps": 3,
		"width": 13.0, "runoff": 5.0, "theme": "pines",
		"points": [[0, 0], [96, 0], [150, 22], [166, 76], [132, 116], [76, 122], [56, 164], [92, 210], [168, 212], [222, 180], [262, 214], [256, 286], [190, 318], [80, 322], [-10, 300], [-60, 250], [-36, 196], [-82, 150], [-112, 96], [-96, 34], [-54, 6]],
	},
	{
		"id": "harbour", "name": "Harbour Loop", "blurb": "Flowing, fast sweepers", "laps": 3,
		"width": 14.5, "runoff": 6.0, "theme": "harbour",
		"points": [[0, 0], [120, -6], [210, 8], [262, 58], [268, 132], [226, 190], [150, 205], [96, 248], [50, 318], [-30, 336], [-104, 300], [-130, 226], [-106, 160], [-136, 96], [-120, 30], [-70, 4]],
	},
	{
		"id": "mile", "name": "Desert Mile", "blurb": "A long straight, then the twisty bit", "laps": 3,
		"width": 15.5, "runoff": 8.0, "theme": "desert",
		"points": [[0, 0], [200, 0], [380, 0], [450, 30], [470, 100], [430, 160], [360, 166], [316, 204], [300, 268], [236, 300], [170, 270], [150, 210], [96, 186], [30, 214], [-40, 250], [-110, 226], [-140, 150], [-120, 70], [-70, 14]],
	},
	{
		"id": "snow", "name": "Snow Ridge", "blurb": "Switchbacks down the mountain", "laps": 3,
		"width": 13.0, "runoff": 5.0, "theme": "snow",
		"points": [[0, 0], [110, 0], [170, 30], [180, 90], [140, 130], [150, 190], [210, 220], [230, 290], [180, 340], [100, 330], [60, 280], [0, 300], [-70, 280], [-100, 220], [-60, 170], [-90, 110], [-70, 40]],
	},
	{
		"id": "docks", "name": "Dockside", "blurb": "Fast, with a chicane to thread", "laps": 3,
		"width": 14.5, "runoff": 6.0, "theme": "harbour",
		"points": [[0, 0], [160, 0], [240, 20], [280, 80], [250, 140], [300, 200], [290, 270], [220, 300], [150, 270], [100, 300], [30, 310], [-40, 280], [-60, 210], [-20, 160], [-70, 110], [-80, 40]],
	},
	{
		"id": "eight", "name": "Figure Eight", "blurb": "Over the bridge, under the bridge", "laps": 3,
		"width": 13.0, "runoff": 5.0, "theme": "harbour",
		"points": [[-40, -40], [80, 80], [150, 125], [215, 110], [240, 55], [225, -5], [175, -40], [110, -55], [70, -20], [0, 40], [-70, 100], [-140, 125], [-210, 105], [-240, 50], [-225, -10], [-170, -50], [-110, -80]],
	},
	{
		"id": "spiral", "name": "Loop Road", "blurb": "A tight loop that climbs over itself", "laps": 3,
		"width": 13.0, "runoff": 5.0, "theme": "pines",
		"points": [[-60, 0], [80, 0], [190, 0], [250, -30], [270, -90], [235, -145], [170, -150], [130, -105], [135, -40], [150, 40], [180, 110], [150, 170], [80, 170], [30, 120], [-30, 150], [-90, 190], [-160, 170], [-190, 100], [-170, 30], [-130, 2]],
	},
	{
		"id": "switch", "name": "Hairpin Pass", "blurb": "Four switchbacks, then the viaduct over them all", "laps": 2,
		"width": 17.0, "runoff": 9.0, "theme": "snow",
		"points": [[0, 0], [120, 0], [230, 0], [262, 30], [230, 60], [120, 60], [10, 60], [-22, 90], [10, 120], [120, 120], [230, 120], [262, 150], [230, 180], [120, 180], [10, 180], [-30, 210], [0, 260], [80, 270], [130, 240], [140, 180], [140, 90], [140, -10], [130, -70], [60, -100], [-40, -90], [-80, -50], [-60, -10]],
	},
	{
		"id": "canyon", "name": "Canyon Run", "blurb": "Blind kinks between the rocks", "laps": 3,
		"width": 14.5, "runoff": 6.0, "theme": "desert",
		"points": [[0, 0], [140, -10], [220, 30], [230, 100], [170, 140], [200, 210], [160, 270], [80, 260], [40, 200], [-30, 230], [-100, 200], [-110, 120], [-75, 75], [-80, 25]],
	},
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
		"width": 16.0, "runoff": 5.0, "theme": "desert", "drift": true,
		"points": [[0, 0], [68, 0], [136, 0], [183, -10], [211, -42], [212, -85], [194, -119], [162, -128], [136, -109], [128, -81], [102, -64], [76, -76], [72, -110], [89, -140], [128, -157], [170, -166], [204, -183], [208, -212], [178, -225], [128, -223], [76, -217], [34, -200], [17, -170], [26, -136], [21, -102], [-8, -81], [-34, -100], [-44, -136], [-76, -144], [-106, -128], [-110, -85], [-94, -42], [-60, -8]],
	},
	# More drift tracks (Guillaume, 2026-12-12: yes to more tracks in Drift Park's style, "drop the ones
	# that are not fit"). Original layouts, packed like a drift mat, each with its own character.
	{
		"id": "harbourhook", "name": "Harbour Hook", "blurb": "A long carousel, a hooked pocket, a fast top", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "harbour", "drift": true,
		"points": [[0, 0], [100, 0], [190, 0], [228, -20], [240, -60], [220, -100], [180, -112], [140, -100], [105, -78], [70, -90], [55, -125], [70, -160], [110, -175], [160, -180], [205, -195], [220, -230], [195, -258], [140, -262], [70, -255], [10, -235], [-25, -200], [-30, -150], [-55, -115], [-95, -100], [-115, -65], [-100, -25], [-60, -4]],
	},
	{
		"id": "snowsnake", "name": "Snow Snake", "blurb": "Flick through the snake, then two hairpins", "laps": 2,
		"width": 17.5, "runoff": 6.0, "theme": "snow", "drift": true,
		"points": [[0, 0], [80, 0], [150, 0], [180, -10], [188, -28], [176, -44], [150, -50], [110, -50], [70, -55], [42, -84], [58, -120], [40, -156], [70, -186], [125, -192], [160, -170], [190, -150], [215, -165], [218, -200], [195, -235], [150, -250], [90, -260], [20, -250], [-35, -225], [-70, -185], [-84, -140], [-80, -90], [-64, -38], [-38, -3]],
	},
	{
		"id": "pinering", "name": "Pine Ring", "blurb": "Fast sweepers round a keyhole infield", "laps": 2,
		"width": 16.0, "runoff": 5.0, "theme": "pines", "drift": true, "medal_k": 1.7,
		"points": [[0, 0], [120, 0], [220, 5], [275, 35], [290, 90], [265, 140], [215, 155], [175, 140], [140, 120], [100, 125], [70, 160], [80, 205], [120, 225], [170, 230], [230, 245], [250, 285], [220, 315], [150, 320], [60, 310], [-10, 290], [-55, 250], [-70, 190], [-45, 140], [-70, 90], [-60, 35], [-35, 8]],
	},
	{
		"id": "mesa", "name": "Mesa Bends", "blurb": "Long linked bends round a twisty middle", "laps": 2,
		"width": 17.0, "runoff": 5.0, "theme": "desert", "drift": true,
		"points": [[0, 0], [110, 0], [190, -15], [240, -60], [245, -120], [210, -160], [150, -165], [110, -140], [95, -100], [60, -80], [20, -95], [0, -135], [20, -180], [70, -210], [140, -225], [200, -240], [215, -275], [180, -295], [100, -290], [20, -280], [-60, -250], [-100, -200], [-100, -130], [-120, -80], [-100, -30], [-55, -4]],
	},
	# Rally stages (Guillaume, 2026-12-07: "Kind of feel like there's a rally"): gravel, raced by
	# rally cars only. A first trial of car classes.
	{
		"id": "timber", "name": "Timber Stage", "blurb": "Gravel through the pines, esses and a hairpin", "laps": 3,
		"width": 12.5, "runoff": 4.0, "theme": "forest", "class": "rally", "surface": "gravel",
		"points": [[0, 0], [90, 0], [150, -20], [200, 10], [230, 70], [200, 120], [140, 110], [100, 140], [110, 200], [170, 230], [240, 220], [290, 250], [300, 320], [240, 360], [150, 350], [60, 370], [-20, 340], [-50, 280], [-20, 220], [-60, 170], [-110, 140], [-120, 80], [-80, 30]],
	},
	{
		"id": "quarry", "name": "Red Quarry", "blurb": "Wide red dirt, long slides", "laps": 3,
		"width": 14.0, "runoff": 5.0, "theme": "quarry", "class": "rally", "surface": "gravel",
		"points": [[0, 0], [120, 0], [200, 30], [230, 90], [190, 140], [120, 150], [90, 200], [130, 250], [210, 260], [260, 300], [240, 370], [160, 390], [60, 360], [0, 300], [-60, 320], [-130, 290], [-150, 220], [-110, 170], [-140, 110], [-120, 40], [-60, 5]],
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


static func dirt(def: Dictionary) -> Dictionary:
	var d := def.duplicate(true)
	d.id = def.id + "-dirt"
	d.name = def.name + " Dirt"
	d.surface = "gravel"
	d["class"] = "rally"
	d.theme = DIRT_THEMES.get(def.theme, "forest")
	return d


## The ground a circuit is on: "tarmac" (road) or "gravel" (dirt).
static func surface(def: Dictionary) -> String:
	return def.get("surface", "tarmac")


## Tracks built for drift mode only (never in a cup, a quick race or a time trial): each both ways
## round, on tarmac and on dirt.
static func drift_only() -> Array:
	var out := []
	for d in ALL:
		if d.get("drift", false):
			out.append_array([d.id, d.id + "-r", d.id + "-dirt", d.id + "-dirt-r"])
	return out


static func by_id(id: String) -> Dictionary:
	var base := id.trim_suffix("-r")
	var on_dirt := base.ends_with("-dirt")
	base = base.trim_suffix("-dirt")
	for d in ALL:
		if d.id == base:
			var v: Dictionary = dirt(d) if on_dirt else d
			return reversed(v) if id.ends_with("-r") else v
	return ALL[0]
