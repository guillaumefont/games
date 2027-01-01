class_name Daily
extends RefCounted
## The daily challenge (2027-01-01): one circuit and one car a day, the same for everyone, with one
## score to beat, as many tries as you like. Nothing comes from a server: the day's number, from the
## phone's own calendar, picks both. The car is lent, so a day can hand you one you don't own yet.
## Runs are scored as Score Attack but kept apart from it (save section `daily`): a lent car must not
## set a circuit's best or win its medals.

const PRIZE := 1500  # credits for the day's first win: as much as winning a race
## The score to beat, as a share of the circuit's par. Just under a silver medal. One share does for
## every car and circuit: the autopilot earns 0.53 to 0.86 of par in all of them, slow cars included
## (tools/probe/daily_par.gd).
const SHARE := 0.45

static var day_override := -1  # tests and screenshots (--day=<n>)
static var _targets := {}


## Today's number: days since 1970 on the phone's calendar, so a new challenge comes at midnight.
static func today() -> int:
	if day_override >= 0:
		return day_override
	return int(Time.get_unix_time_from_datetime_string(Time.get_date_string_from_system())) / 86400


## "5 h 20 min" until the next one.
static func left() -> String:
	var t := Time.get_time_dict_from_system()
	var m: int = 24 * 60 - int(t.hour) * 60 - int(t.minute)
	return "%d h %02d min" % [m / 60, m % 60] if m >= 60 else "%d min" % m


## A day's challenge: {day, id (circuit), model (car)}. The worlds take turns; in each, the circuits
## (both ways round) and the cars are walked in strides, so neither comes back before all the others
## have been and the pairs keep changing. It depends on the lists of circuits and cars: adding one
## changes the days to come.
static func pick(day: int) -> Dictionary:
	var worlds: Array = Sim.WORLDS.keys()
	var world: String = worlds[day % worlds.size()]
	var n := day / worlds.size()
	var ids := []
	for rev in [false, true]:
		for id in Tracks.in_world(world):
			ids.append(Tracks.way(id, rev))
	var cars := []
	for cls in Sim.WORLDS[world]:
		cars.append_array(Sim.CLASS_MODELS[cls])
	return {"day": day, "id": ids[n * _stride(ids.size(), 7) % ids.size()],
		"model": cars[(n * _stride(cars.size(), 3) + n / cars.size()) % cars.size()]}


## The first step from `from` up that visits all of `n` things before repeating one.
static func _stride(n: int, from: int) -> int:
	var s := from
	while _gcd(s, n) != 1:
		s += 1
	return s


static func _gcd(a: int, b: int) -> int:
	return a if b == 0 else _gcd(b, a % b)


## The score to beat on a day's circuit.
static func target(c: Dictionary) -> int:
	if not _targets.has(c.id):
		_targets[c.id] = roundi(Drift.par(Tracks.by_id(c.id)) * SHARE / 100.0) * 100
	return _targets[c.id]


## Your best score in a day's challenge (only the latest day played is kept).
static func best(day: int) -> int:
	return int(Save.get_v("daily", "best", 0)) if int(Save.get_v("daily", "day", -1)) == day else 0


static func beaten(day: int) -> bool:
	return int(Save.get_v("daily", "won", -1)) == day


## Days won in a row, up to yesterday or today.
static func streak(day: int) -> int:
	var won := int(Save.get_v("daily", "won", -1))
	return int(Save.get_v("daily", "streak", 0)) if won == day or won == day - 1 else 0


## Keeps a run's score. True if it is the day's first win, which pays PRIZE. A day before the last
## one won never counts again, so turning the clock back earns nothing.
static func offer(c: Dictionary, score: int) -> bool:
	var day: int = c.day
	if day >= int(Save.get_v("daily", "day", -1)) and score > best(day):
		Save.set_v("daily", "best", score)
		Save.set_v("daily", "day", day)
	if score < target(c) or day <= int(Save.get_v("daily", "won", -1)):
		return false
	var row := streak(day) + 1
	Save.set_v("daily", "streak", row)
	Save.set_v("daily", "won", day)
	return true
