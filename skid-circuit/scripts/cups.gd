class_name Cups
extends RefCounted
## The championship: cups of races, points per place, and what each cup opens.

## skill: how quick the rivals are (their top speed share and reaction time).
const ALL := [
	{"id": "club", "name": "Club Cup", "skill": 0.84, "tracks": ["pines", "eight", "harbour"],
		"blurb": "Learn the car, and your first bridge"},
	{"id": "national", "name": "National Cup", "skill": 0.90, "tracks": ["snow", "spiral", "mile", "docks"],
		"blurb": "Switchbacks, a loop over itself, quicker rivals"},
	{"id": "masters", "name": "Masters Cup", "skill": 0.95, "tracks": ["switch", "canyon", "eight-r", "spiral-r", "pines-r"],
		"blurb": "Hairpin Pass and the hardest corners the other way round"},
]

## Points for 1st to 6th.
const POINTS := [10, 8, 6, 4, 2, 1]


static func points_for(place: int) -> int:
	return POINTS[place - 1] if place >= 1 and place <= POINTS.size() else 0


## A cup is open at a level once the one before it was finished on the podium at that level
## (Guillaume, 2026-12-06). With no level: open at any level.
static func unlocked(index: int, level := "") -> bool:
	if index == 0:
		return true
	if level == "":
		for l in ["easy", "normal", "pro"]:
			if unlocked(index, l):
				return true
		return false
	return Save.cup_trophy(ALL[index - 1].id, level) >= 1


## Every track id you can pick for a single race or time trial: the tracks of open cups.
static func open_tracks() -> Array:
	var out := []
	for i in ALL.size():
		if unlocked(i):
			for id in ALL[i].tracks:
				if not out.has(id):
					out.append(id)
	return out


## 3 gold, 2 silver, 1 bronze from a final championship place.
static func trophy_for(place: int) -> int:
	return 4 - place if place <= 3 else 0
