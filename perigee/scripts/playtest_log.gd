class_name PlaytestLog
extends RefCounted
## A play diary for tuning the guessed numbers (Voyage pars, medal marks, the Drift lap par) from real
## play, and for the "do playtesters come back on their own" check.
##
## Every launch adds a session, and every finished, cleared or abandoned run adds a short record:
## mode, sector, outcome, time, score, moons, perigees, leaps, best combo, sparks, lap times, the aim
## guide and the play area size (sim.W/H change the game, so tuning reads them apart). It lives in its
## own file next to the save (user://save.playtest.json), never in the save, and never leaves the device by itself: the
## player copies it from Settings ("Copy play data") and sends it to whoever asked. Nothing is sent
## automatically, so the privacy policy's "nothing is collected" stays true.
##
## tools/playtest_report.py reads the copied files and suggests pars and medal marks.

const VERSION := 1
const MAX_RUNS := 3000 ## oldest dropped first (a record is ~150 bytes)
const MAX_SESSIONS := 1000

var path := "user://save.playtest.json"
var data: Dictionary = {}


func _init(path_in := "user://save.playtest.json") -> void:
	path = path_in
	data = _fresh()


static func _fresh() -> Dictionary:
	return {"v": VERSION, "player": _new_id(), "sessions": [], "runs": []}


## A random id, so a tester's files can be told apart without a name.
static func _new_id() -> String:
	var r := RandomNumberGenerator.new()
	r.randomize()
	return "%08x" % (r.randi() & 0x7fffffff)


func load_file() -> void:
	data = _fresh()
	if not FileAccess.file_exists(path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or json.data is not Dictionary:
		push_warning("Playtest log %s is unreadable; starting fresh" % path)
		return
	var d: Dictionary = json.data
	for key in ["player", "sessions", "runs"]:
		if d.has(key) and typeof(d[key]) == typeof(data[key]):
			data[key] = d[key]


func save_file() -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return DirAccess.rename_absolute(tmp, path) == OK


## Notes an app launch. `when` is a Unix time (0: now).
func add_session(build: int, when := 0) -> void:
	data.sessions.append({"t": _now(when), "build": build})
	_trim(data.sessions, MAX_SESSIONS)


## Notes a run. `outcome` is "over" (game over), "clear" (Voyage sector cleared) or "quit" (left
## from pause). `lap_times` are the run's finished Drift laps in seconds.
func add_run(sim: Sim, mode: String, sector_id: String, outcome: String, lap_times: Array,
		aim_guide: bool, when := 0) -> Dictionary:
	var laps: Array = []
	for t in lap_times:
		laps.append(snappedf(float(t), 0.01))
	var rec := {
		"t": _now(when),
		"mode": mode, ## "endless" (Drift), "voyage", "tutorial" or a lab kind
		"sector": sector_id,
		"out": outcome,
		"why": sim.death_why if outcome == "over" else "",
		"time": snappedf(sim.run_t, 0.01),
		"score": sim.score,
		"moons": sim.hops,
		"perigees": sim.perigees,
		"leaps": sim.leaps,
		"combo": sim.best_combo,
		"sparks": sim.sparks_got,
		"laps": laps,
		"aim": aim_guide,
		"w": int(roundf(sim.W)),
		"h": int(roundf(sim.H)),
		"seed": sim.seed_value,
	}
	data.runs.append(rec)
	_trim(data.runs, MAX_RUNS)
	return rec


## The whole log as one line of JSON, for the clipboard.
func export_text(build: int) -> String:
	var out := data.duplicate(true)
	out["build"] = build
	out["exported"] = _now(0)
	return JSON.stringify(out)


func run_count() -> int:
	return data.runs.size()


static func _now(when: int) -> int:
	return when if when > 0 else int(Time.get_unix_time_from_system())


static func _trim(a: Array, n: int) -> void:
	while a.size() > n:
		a.pop_front()
