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
	# The first car class (Guillaume, 2026-12-07): rally cars only, on gravel. Open from the start
	# while it is a trial.
	{"id": "rally", "name": "Rally Cup", "skill": 0.86, "tracks": ["timber", "quarry", "timber-r", "quarry-r"],
		"blurb": "Rally cars only, on gravel", "class": "rally", "open": true},
	# Formula cars race the GT circuits, never against GT cars (Guillaume, 2026-12-07: "GT and F1 share
	# the circuits but do not compete against each other"). The fast, flowing ones; opens after the Club Cup.
	{"id": "formula", "name": "Formula Cup", "skill": 0.88, "tracks": ["harbour", "docks", "mile"],
		"blurb": "Formula cars only, on the fast circuits", "class": "formula", "after": "club"},
	# Muscle cars race only each other, on the wide circuits (Guillaume, 2026-12-07). Opens after the Club Cup.
	{"id": "muscle", "name": "Muscle Cup", "skill": 0.88, "tracks": ["mile", "canyon", "harbour"],
		"blurb": "Muscle cars only, big power, little grip", "class": "muscle", "after": "club"},
]

## Points for 1st to 6th.
const POINTS := [10, 8, 6, 4, 2, 1]


static func points_for(place: int) -> int:
	return POINTS[place - 1] if place >= 1 and place <= POINTS.size() else 0


## A cup is open at a level once the one before it was finished on the podium at that level
## (Guillaume, 2026-12-06). With no level: open at any level.
static func unlocked(index: int, level := "") -> bool:
	var g := gate(index)
	if g < 0:
		return true
	if level == "":
		for l in ["easy", "normal", "pro"]:
			if unlocked(index, l):
				return true
		return false
	return Save.cup_trophy(ALL[g].id, level) >= 1


## The cup to finish on the podium to open this one: the one named by "after", else the one before
## it in the list; -1 if it is open from the start.
static func gate(index: int) -> int:
	if index == 0 or ALL[index].get("open", false):
		return -1
	var after: String = ALL[index].get("after", "")
	if after != "":
		for i in ALL.size():
			if ALL[i].id == after:
				return i
	return index - 1


## Every track id you can pick for a single race or time trial: the tracks of open cups.
static func open_tracks() -> Array:
	var out := []
	for i in ALL.size():
		if unlocked(i):
			for id in ALL[i].tracks:
				if not out.has(id):
					out.append(id)
	return out


## The class of car a cup is raced with (GT unless it says: Club, National and Masters are the GT series).
static func car_class(index: int) -> String:
	return ALL[index].get("class", "gt")


## Whether finishing this cup opens another.
static func opens_next(index: int) -> bool:
	for i in ALL.size():
		if i != index and gate(i) == index:
			return true
	return false


## 3 gold, 2 silver, 1 bronze from a final championship place.
static func trophy_for(place: int) -> int:
	return 4 - place if place <= 3 else 0
