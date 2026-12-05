class_name Tracks
extends RefCounted
## The circuits: control points of a closed centreline (metres), driven in point order.
## width: road width. runoff: grass between the kerb and the tyre wall. theme: the look.

const ALL := [
	{
		"id": "pines", "name": "Pine Hairpins", "blurb": "Tight and technical, drift heaven", "laps": 3,
		"width": 14.0, "runoff": 9.0, "theme": "pines",
		"points": [[0, 0], [96, 0], [150, 22], [166, 76], [132, 116], [76, 122], [56, 164], [92, 210], [168, 212], [222, 180], [262, 214], [256, 286], [190, 318], [80, 322], [-10, 300], [-60, 250], [-36, 196], [-82, 150], [-112, 96], [-96, 34], [-54, 6]],
	},
	{
		"id": "harbour", "name": "Harbour Loop", "blurb": "Flowing, fast sweepers", "laps": 3,
		"width": 15.0, "runoff": 10.0, "theme": "harbour",
		"points": [[0, 0], [120, -6], [210, 8], [262, 58], [268, 132], [226, 190], [150, 205], [96, 248], [50, 318], [-30, 336], [-104, 300], [-130, 226], [-106, 160], [-136, 96], [-120, 30], [-70, 4]],
	},
	{
		"id": "mile", "name": "Desert Mile", "blurb": "A long straight, then the twisty bit", "laps": 3,
		"width": 16.0, "runoff": 12.0, "theme": "desert",
		"points": [[0, 0], [200, 0], [380, 0], [450, 30], [470, 100], [430, 160], [360, 166], [316, 204], [300, 268], [236, 300], [170, 270], [150, 210], [96, 186], [30, 214], [-40, 250], [-110, 226], [-140, 150], [-120, 70], [-70, 14]],
	},
	{
		"id": "snow", "name": "Snow Ridge", "blurb": "Switchbacks down the mountain", "laps": 3,
		"width": 14.0, "runoff": 9.0, "theme": "snow",
		"points": [[0, 0], [110, 0], [170, 30], [180, 90], [140, 130], [150, 190], [210, 220], [230, 290], [180, 340], [100, 330], [60, 280], [0, 300], [-70, 280], [-100, 220], [-60, 170], [-90, 110], [-70, 40]],
	},
	{
		"id": "docks", "name": "Dockside", "blurb": "Fast, with a chicane to thread", "laps": 3,
		"width": 15.0, "runoff": 10.0, "theme": "harbour",
		"points": [[0, 0], [160, 0], [240, 20], [280, 80], [250, 140], [300, 200], [290, 270], [220, 300], [150, 270], [100, 300], [30, 310], [-40, 280], [-60, 210], [-20, 160], [-70, 110], [-80, 40]],
	},
	{
		"id": "canyon", "name": "Canyon Run", "blurb": "Blind kinks between the rocks", "laps": 3,
		"width": 15.0, "runoff": 10.0, "theme": "desert",
		"points": [[0, 0], [140, -10], [220, 30], [230, 100], [170, 140], [200, 210], [160, 270], [80, 260], [40, 200], [-30, 230], [-100, 200], [-110, 120], [-75, 75], [-80, 25]],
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


static func by_id(id: String) -> Dictionary:
	var base := id.trim_suffix("-r")
	for d in ALL:
		if d.id == base:
			return reversed(d) if id.ends_with("-r") else d
	return ALL[0]
