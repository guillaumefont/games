extends SceneTree
## Can a real player do a clean lap? A clumsy thumb on the touch wheel (late, misjudging the
## bends, wobbly: tests/thumb.gd) races two laps of every track at race pace on the default,
## easy handling. Clean means the car stays on the tarmac the whole lap: kerbs, grass and walls
## all count as off (Guillaume, 2026-12-05: "are you able to run without going off track?
## Hitting the wall is too wide for a metric").

const Thumb = preload("res://tests/thumb.gd")
var failed := false


func _initialize() -> void:
	for d in Tracks.ALL:
		var t: Sim.Track = Sim.build_track(d)
		for sd in [1, 2]:
			var r: Dictionary = Thumb.drive(t, Sim.HANDLING.easy, 2, sd, 280.0, 0.3)
			var ok: bool = r.laps == 2 and r.road == 2
			print("%s  %s (thumb %d): %d/%d laps on the tarmac all the way, %.1f s off it, laps %s" % ["ok  " if ok else "FAIL", d.name, sd, r.road, r.laps, r.off_road_s, ", ".join(r.times.map(func(x): return "%.1f" % x))])
			failed = failed or not ok
	print("FAILED" if failed else "all checks passed")
	quit(1 if failed else 0)
