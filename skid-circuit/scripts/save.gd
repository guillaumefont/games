class_name Save
extends RefCounted
## Everything kept between sessions, in user://save.cfg: settings, the garage, drift bests and
## drift race wins. Saves from before Skidit was drift only also hold lap records, ghosts, medals
## and cup trophies (sections records, ghosts, medals, cups, cup_levels): nothing reads them now.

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


## For tests: forget everything.
static func reset() -> void:
	_cfg = ConfigFile.new()
	flush()
