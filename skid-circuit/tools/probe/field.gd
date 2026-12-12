extends SceneTree
# The touch wheel held still on open ground: where the slide settles, with and without "hold_angle".
#   godot --headless --path . --script tools/probe/field.gd
func tun_for(cls: String, hold: bool) -> Dictionary:
	var t: Dictionary = Sim.TUNING.duplicate()
	t.merge(Sim.HANDLING[Drift.LEVEL], true)
	t.merge(Drift.TUNING, true)
	t.hold_angle = hold
	var ct: Dictionary = Sim.CLASSES[cls]
	var g: float = t.grip_g
	t.merge(ct, true)
	t.grip_g = g * ct.get("grip_k", 1.0)
	return t

func field(gravel: bool) -> Sim.Track:
	var pts := []
	for i in 48:
		var a := TAU * i / 48.0
		pts.append([900.0 * sin(a), -900.0 * cos(a) + 900.0])
	var def := {"id": "field", "width": 300.0, "runoff": 50.0, "points": pts}
	if gravel: def.surface = "gravel"
	return Sim.build_track(def, 4.0)

func _init() -> void:
	for cfg in [["gt", false], ["rally", true]]:
		var t := field(cfg[1])
		for hold in [false, true]:
			var tun := tun_for(cfg[0], hold)
			print("\n== %s on %s, %s: wheel held still from 28 m/s ==" % [cfg[0], "dirt" if cfg[1] else "tarmac", "NEW" if hold else "now"])
			print("wheel  angle@0.3s @0.6s  @1s  @2s  @3s   speed@3s  radius@3s")
			for w in [0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0]:
				var c := Sim.Car.new()
				c.x = t.x[0]; c.y = t.y[0]; c.h = t.heading(0); c.va = c.h
				c.s = 28.0; c.vx = cos(c.h) * c.s; c.vy = sin(c.h) * c.s
				var marks := {36: 0.0, 72: 0.0, 120: 0.0, 240: 0.0, 360: 0.0}
				var rate := 0.0
				for i in 361:
					c.in_steer = -w; c.in_analog = true
					var va0 := c.va
					Sim.step_car(c, Sim.PHYS_DT, tun, t)
					rate = Sim.wrap_angle(c.va - va0) / Sim.PHYS_DT
					if marks.has(i): marks[i] = -rad_to_deg(c.body_slip)
				print("%4.2f   %5.1f  %5.1f  %5.1f  %5.1f  %5.1f    %5.1f   %6.1f" % [w, marks[36], marks[72], marks[120], marks[240], marks[360], c.s, c.s / maxf(0.01, absf(rate))])
	quit()
