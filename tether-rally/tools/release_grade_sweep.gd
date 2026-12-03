extends SceneTree
# Checks the release grade (Race.release_grade) against lap times. A lone skill-1 AI drives
# every track (Standard and Reverse) letting go when its heading is a fixed angle short of
# the bend's exit; for each angle it prints the total time and how its releases were graded.
# "Perfect" should cover the fastest angles. TH=<deg> runs one angle.
# Usage: godot --headless --path . --script tools/release_grade_sweep.gd   (~2 min)
const TrackData = preload("res://scripts/track.gd")
const Race = preload("res://scripts/race.gd")
const Defs = preload("res://scripts/track_defs.gd")
class CalRace extends Race:
	var th := 0.2
	var cnt := { "perfect": 0, "good": 0, "": 0 }
	var worsts: Array = []
	func _init(tr, m, n):
		super(tr, m, n)
	func ai_think(c, dt: float = 1.0 / 60.0) -> void:
		if c.hook >= 0 and c.air <= 0.0 and c.fall <= 0.0:
			var a = track.anchors[c.hook]
			var sp: float = maxf(1.0, c.vel.length())
			var rem: float = Vector2.from_angle(c.vel.angle()).angle_to(a.exit_dir) * c.turn_sign
			var past_mid := _ahead(a.mid, c.seg) < track.n / 2
			if c.swung > a.total + 0.8 or sp < 150.0 or (past_mid and rem < th):
				cnt[release_grade(c, c.hook)] += 1
				detach(c, true)
			return
		super.ai_think(c, dt)
func _init() -> void:
	var ths := [-10.0, -6.0, -3.0, 0.0, 3.0, 6.0, 9.0, 12.0, 16.0, 20.0, 25.0, 30.0]
	if OS.get_environment("TH") != "": ths = [float(OS.get_environment("TH"))]
	for thd in ths:
		var tot := { "perfect": 0, "good": 0, "": 0 }
		var time := 0.0
		for d in Defs.TRACKS:
			for v in ["standard", "reverse"]:
				var tr := TrackData.new(d, v)
				var race := CalRace.new(tr, "race", 0)
				race.th = deg_to_rad(thd)
				race.cars = [race.cars[0]]
				race.cars[0].skill = 1.0; race.cars[0].jitter = 0.0; race.cars[0].aim = 0.0; race.cars[0].blunder = 0.0
				while race.clock < 200.0 and not race.cars[0].finished:
					race.update(1.0/60.0)
					race.events.clear()
				time += race.cars[0].finish_time
				for g in tot: tot[g] += race.cnt[g]
		var n: int = tot["perfect"] + tot["good"] + tot[""]
		printerr("th=%5.1f time=%.0f perfect=%d%% good=%d%% none=%d%%" % [thd, time, 100*tot["perfect"]/n, 100*tot["good"]/n, 100*tot[""]/n])
	quit()
