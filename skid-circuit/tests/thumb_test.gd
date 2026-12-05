extends SceneTree
## How does a real player fare? A clumsy thumb on the touch wheel (late, misjudging the bends,
## wobbly: tests/thumb.gd) races two laps of every track at race pace on each handling mode.
## It reports how often the car stays on the tarmac the whole lap (kerbs count as off).
## Guillaume had the edge pull-back that kept it on the road removed (2026-12-05), so staying on
## the road is now up to the driver: the check is only that every lap gets finished, and that
## easy is no harder than pro.

const Thumb = preload("res://tests/thumb.gd")
var failed := false


func _initialize() -> void:
	var off := {}
	for h in Sim.HANDLING_NAMES:
		var laps := 0
		var road := 0
		off[h] = 0.0
		for d in Tracks.ALL:
			var t: Sim.Track = Sim.build_track(d)
			var r: Dictionary = Thumb.drive(t, Sim.HANDLING[h], 2, 1, 280.0, 0.3)
			laps += r.laps
			road += r.road
			off[h] += r.off_road_s
			if r.laps < 2:
				print("FAIL  %s on %s: only %d of 2 laps finished" % [h, d.name, r.laps])
				failed = true
		print("      %s: %d/%d laps on the tarmac all the way, %.0f s off it" % [h, road, laps, off[h]])
	if off.easy > off.pro * 1.05:
		print("FAIL  easy keeps the thumb off the road longer than pro")
		failed = true
	print("FAILED" if failed else "all checks passed")
	quit(1 if failed else 0)
