extends SceneTree
## Speed coming back out of a drift (Guillaume, 2026-12-24: "the car does not accelerate back until
## perfectly straight ... The car should accelerate more the more it straightens"). Thrown and held,
## then the wheel let go, eased, or turned against it: slide angle : acceleration (m/s^2) every 0.1 s.
##   godot --headless --path . --script tools/probe/drift_exit.gd [-- class ...]
func _init() -> void:
	var classes: Array = OS.get_cmdline_user_args()
	if classes.is_empty():
		classes = ["street", "muscle", "rally", "buggy", "ice", "pickup"]
	var pts := []
	for k in 16:
		pts.append([cos(TAU * k / 16.0) * 3000.0, sin(TAU * k / 16.0) * 3000.0])
	for cls: String in classes:
		var t := Sim.build_track({"id": "_open", "points": pts, "width": 900.0, "runoff": 5.0, "surface": Sim.world_of(cls)}, 12.0)
		var m: int = Sim.CLASS_MODELS[cls][0]
		for out: Array in [["let go", 0.0], ["countersteer", -0.2]]:
			var race := Sim.make_race(t, {"rivals": 0, "laps": 9, "player_slot": 0, "car_class": cls, "player_model": m, "player_rating": Garage.rating(m)})
			var c := race.cars[0]
			race.time = 5.0
			c.s = 24.0
			c.vx = cos(c.va) * c.s
			c.vy = sin(c.va) * c.s
			c.in_analog = true
			var line := "%-7s %-12s" % [cls, out[0]]
			var v0 := 0.0
			for i in 60 + 132:
				c.in_steer = 0.75 if i < 60 else out[1]
				if i >= 60 and (i - 60) % 6 == 0:
					v0 = c.s
				Sim.step_race(race, 1.0 / 60.0)
				c.wrong_t = 0.0
				if i >= 60 and (i - 60) % 6 == 5:
					line += " %.0f:%+.1f" % [rad_to_deg(absf(c.body_slip)), (c.s - v0) * 10.0]
			print(line)
	quit()
