extends SceneTree
## Can a real player do a clean lap? A clumsy thumb on the touch wheel (late, imprecise, doesn't
## know the tracks: tests/thumb.gd) drives two laps of every track on the default, easy handling,
## and must not touch the grass or the walls (Guillaume, 2026-12-05: "can you do a full lap
## without going off track?").

const Thumb = preload("res://tests/thumb.gd")
var failed := false


func _initialize() -> void:
	for d in Tracks.ALL:
		var t: Sim.Track = Sim.build_track(d)
		var r: Dictionary = Thumb.drive(t, Sim.HANDLING.easy, 2, 1, 0.3, 2.0)
		var ok: bool = r.laps == 2 and r.clean == 2
		print("%s  %s: clumsy thumb, %d/%d clean laps, %.1f s on grass, %d wall hits" % ["ok  " if ok else "FAIL", d.name, r.clean, r.laps, r.grass, r.hits])
		failed = failed or not ok
	print("FAILED" if failed else "all checks passed")
	quit(1 if failed else 0)
