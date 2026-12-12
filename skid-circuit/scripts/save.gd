class_name Save
extends RefCounted
## Everything kept between sessions, in user://save.cfg: settings, lap records, ghosts and
## cup trophies.

const PATH := "user://save.cfg"
static var _cfg: ConfigFile


static func cfg() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)
	return _cfg


static func flush() -> void:
	cfg().save(PATH)


static func get_v(section: String, key: String, default: Variant) -> Variant:
	return cfg().get_value(section, key, default)


static func set_v(section: String, key: String, value: Variant) -> void:
	cfg().set_value(section, key, value)
	flush()


static func setting(key: String, default: Variant) -> Variant:
	return get_v("settings", key, default)


static func set_setting(key: String, value: Variant) -> void:
	set_v("settings", key, value)


static func best_lap(track_id: String) -> float:
	return get_v("records", track_id, 0.0)


## Saves a lap if it beats the record; returns true if it did.
static func offer_lap(track_id: String, t: float) -> bool:
	var b := best_lap(track_id)
	if b == 0.0 or t < b:
		set_v("records", track_id, t)
		return true
	return false


## Drift mode: the best score on a circuit.
static func drift_best(track_id: String) -> int:
	return get_v("drift", track_id, 0)


## Saves a drift score if it beats the best; returns true if it did.
static func offer_drift(track_id: String, score: int) -> bool:
	if score > drift_best(track_id):
		set_v("drift", track_id, score)
		return true
	return false


## Drift races won on a circuit.
static func drift_wins(track_id: String) -> int:
	return get_v("drift_wins", track_id, 0)


static func offer_drift_win(track_id: String) -> void:
	set_v("drift_wins", track_id, drift_wins(track_id) + 1)


static func ghost(track_id: String) -> PackedVector3Array:
	return get_v("ghosts", track_id, PackedVector3Array())


static func set_ghost(track_id: String, pts: PackedVector3Array) -> void:
	set_v("ghosts", track_id, pts)


## 0 none, 1 bronze, 2 silver, 3 gold.
static func trophy(cup_id: String) -> int:
	return get_v("cups", cup_id, 0)


static func offer_trophy(cup_id: String, t: int) -> void:
	if t > trophy(cup_id):
		set_v("cups", cup_id, t)


## A cup finished on the podium at a level (Guillaume, 2026-12-06: a cup's level opens only once
## the cup before it was completed at that same level). 0 none, else the podium trophy 1-3.
## Cups finished before levels existed count as Easy, so earlier progress is kept.
static func cup_trophy(cup_id: String, level: String) -> int:
	var t: int = get_v("cup_levels", "%s/%s" % [cup_id, level], 0)
	if level == "easy":
		t = maxi(t, trophy(cup_id))
	return t


static func offer_cup_trophy(cup_id: String, level: String, t: int) -> void:
	if t > cup_trophy(cup_id, level):
		set_v("cup_levels", "%s/%s" % [cup_id, level], t)


## For tests: forget everything.
static func reset() -> void:
	_cfg = ConfigFile.new()
	flush()


## Medals per circuit, one per level (Guillaume, 2026-12-06: "make the easy/medium/hard a medal
## of each circuit"): win a race on Easy for bronze, Medium for silver, Hard for gold.
static func medal(track_id: String, level: String) -> bool:
	return get_v("medals", "%s/%s" % [track_id, level], false)


## Gives the medal; returns true if it is new.
static func award_medal(track_id: String, level: String) -> bool:
	if medal(track_id, level):
		return false
	set_v("medals", "%s/%s" % [track_id, level], true)
	return true
