class_name Cups
extends RefCounted
## The championship: cups of races, points per place, and what each cup opens.

## skill: how quick the rivals are (their top speed share and reaction time).
const ALL := [
	{"id": "club", "name": "Club Cup", "skill": 0.86, "tracks": ["pines", "harbour", "mile"],
		"blurb": "Three circuits to learn the car"},
	{"id": "national", "name": "National Cup", "skill": 0.92, "tracks": ["snow", "docks", "canyon"],
		"blurb": "Tighter tracks, quicker rivals"},
	{"id": "masters", "name": "Masters Cup", "skill": 0.97, "tracks": ["pines-r", "harbour-r", "snow-r", "canyon-r"],
		"blurb": "Every corner the other way round"},
]

## Points for 1st to 6th.
const POINTS := [10, 8, 6, 4, 2, 1]


static func points_for(place: int) -> int:
	return POINTS[place - 1] if place >= 1 and place <= POINTS.size() else 0


## A cup is open once the one before it was finished on the podium.
static func unlocked(index: int) -> bool:
	if index == 0:
		return true
	return Save.trophy(ALL[index - 1].id) >= 1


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
