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
	# Then (2026-12-12): "make various bend radius and length, this is too much of the same, unlike a
	# real track". Bends from a 20 m hairpin to a 96 m kink, 45 to 170 degrees, straights from 20 to
	# 125 m: a fast opening sweeper, a flick into the hairpin, a kink, an S, a long carousel, the back
	# straight, a closing esse. Paved run-off (`apron`) keeps a wide slide off the grass, but it is
	# off the track: leaving the road still costs the chain and a penalty.
	{
		"id": "driftpark", "name": "Drift Park", "blurb": "Built to slide: hairpin, sweepers, a carousel", "laps": 2,
		"width": 18.0, "runoff": 9.0, "apron": 7.0, "theme": "harbour", "drift": true,
		"points": [[0, 0], [14, 0], [28, 0], [41, 0], [55, 0], [69, 0], [83, 0], [96, 0], [110, 0], [124, 0], [138, 2], [151, 6], [164, 13], [174, 23], [182, 35], [187, 48], [190, 62], [189, 76], [185, 90], [177, 109], [175, 121], [179, 133], [187, 142], [196, 155], [193, 170], [180, 179], [167, 181], [154, 184], [141, 186], [129, 188], [116, 191], [102, 195], [88, 201], [76, 209], [64, 219], [55, 230], [45, 240], [33, 247], [19, 249], [6, 246], [-7, 240], [-16, 230], [-23, 219], [-30, 209], [-40, 200], [-52, 198], [-64, 201], [-73, 210], [-82, 221], [-94, 229], [-107, 234], [-122, 234], [-136, 230], [-148, 222], [-157, 211], [-163, 198], [-165, 184], [-162, 170], [-158, 157], [-154, 144], [-150, 131], [-145, 119], [-141, 106], [-137, 93], [-133, 80], [-127, 69], [-119, 58], [-109, 50], [-98, 45], [-85, 42], [-73, 38], [-63, 31], [-56, 20], [-50, 9], [-41, 2], [-29, 0], [-14, 0]],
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


## The ground a circuit is on: "tarmac" (road) or "gravel" (dirt).
static func surface(def: Dictionary) -> String:
	return def.get("surface", "tarmac")


## Tracks built for drift mode only (never in a cup, a quick race or a time trial).
static func drift_only() -> Array:
	var out := []
	for d in ALL:
		if d.get("drift", false):
			out.append_array([d.id, d.id + "-r"])
	return out


static func by_id(id: String) -> Dictionary:
	var base := id.trim_suffix("-r")
	for d in ALL:
		if d.id == base:
			return reversed(d) if id.ends_with("-r") else d
	return ALL[0]
