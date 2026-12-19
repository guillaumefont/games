extends SceneTree
# One rival alone on realistic physics, traced (Drift.real_wheel).
#   godot --headless --path . --script tools/probe/real_rival_trace.gd -- [track id] [secs]
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var id: String = args[0] if args.size() > 0 else "driftpark"
	var secs: float = float(args[1]) if args.size() > 1 else 40.0
	var t := Sim.build_track(Tracks.by_id(id))
	var race := Sim.make_race(t, {"rivals": 1, "no_player": true, "mode": "drift_race", "laps": 1, "car_class": Sim.track_class(t.def), "tuning": {"physics": "real"}})
	var b := Drift.battle(race, 7)
	var c: Sim.Car = race.cars[0]
	var zm := Drift.zone_map(t)
	var zl := Drift.zones(t)
	var dt := 1.0 / 60.0
	var n := 0
	while race.time < secs and not b.over:
		Drift.drive_rivals(b, race)
		for pair in b.step(race, dt, Sim.step_race(race, dt)):
			if pair[1].type == "judge":
				print("   JUDGED %d off=%s" % [pair[1].score, str(pair[1].off)])
		n += 1
		if race.time > 0.0 and n % 12 == 0:
			var z := zm[c.idx]
			print("t %5.1f s %4.1f off %5.1f/%4.1f zone %2d%s slide %6.1f wheel %5.2f thr %.2f spin %.2f r %5.2f delta %5.2f" % [race.time, c.s, c.off, t.half, z, ("R" if z >= 0 and zl[z].dir > 0 else "L") if z >= 0 else " ", rad_to_deg(c.body_slip), c.in_steer, c.throttle, c.wheelspin, c.r, c.delta]); print("   d %.2f" % c.steer)
	quit()
