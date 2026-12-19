extends SceneTree
# Realistic physics: how well a thumb holds a drift (Sim REAL numbers to try over the current ones).
# Thumb driver (tests/thumb_drift.gd) on the 5 tarmac drift tracks, one lap each, plus held-wheel
# slide angles at 20 and 28 m/s.
#   godot --headless --path . --script tools/probe/real_sustain.gd
func sets() -> Array:
	return [
		{},
	]

func held(tun: Dictionary, sp: float, w: float) -> float:
	var pts := []
	for k in 12:
		var ang := TAU * k / 12.0
		pts.append([cos(ang) * 2000.0, sin(ang) * 2000.0])
	var t := Sim.build_track({"id": "_scratch", "points": pts, "width": 300.0, "runoff": 5.0}, 12.0)
	var c := Sim.Car.new()
	var p0 := t.pos(0)
	c.x = p0.x; c.y = p0.y; c.h = t.heading(0); c.va = c.h
	c.vx = cos(c.h) * sp; c.vy = sin(c.h) * sp; c.s = sp
	c.in_analog = true
	var acc := 0.0
	for k in 360:
		c.in_steer = w
		Sim.step_car(c, 1.0 / 120.0, tun, t)
		if k >= 240:
			acc += absf(c.body_slip) / 120.0
	return rad_to_deg(acc)

func _init() -> void:
	var ids := ["driftpark", "harbourhook", "snowsnake", "pinering", "mesabends"]
	var pol := {"line": 2.0, "mid": 1.0, "base": 0.6, "angle_k": 2.5, "look_s": 0.9}
	for rs in sets():
		var tun := {"physics": "real", "real": rs}
		var acc := {}
		for id in ids:
			var r := ThumbDrift.drive(Tracks.by_id(id), tun.duplicate(true), pol, 1, 1)
			for k in r:
				if typeof(r[k]) in [TYPE_INT, TYPE_FLOAT]:
					acc[k] = acc.get(k, 0.0) + float(r[k]) / ids.size()
		var hs := ""
		for sp in [20.0, 28.0]:
			for w in [0.3, 0.5, 0.7, 0.9]:
				var tt: Dictionary = Sim.TUNING.duplicate()
				tt.merge(tun.duplicate(true), true)
				hs += " %2.0f" % held(tt, sp, w)
		print("%-60s score %5.0f avg %3.0f sliding %3.0f%% lap %3.0f s edge %4.1f s off %3.1f spins %3.1f | held 20m/s .3-.9:%s" % [str(rs), acc.score, acc.get("avg", 0.0), 100.0 * acc.slide_s / acc.time, acc.time, acc.get("edge_s", 0.0), acc.get("lost_off", 0.0), acc.spins, hs])
	quit()
