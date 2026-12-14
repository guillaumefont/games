extends SceneTree
## One rival alone on a track, traced 5 times a second: where it is, its wheel, slide and line.
## Run: godot --headless --path . --script tools/probe/rival_trace.gd -- <track id> <style> <seconds>
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var id: String = a[0] if a.size() > 0 else "driftpark"
	var style := int(a[1]) if a.size() > 1 else 0
	var secs := float(a[2]) if a.size() > 2 else 40.0
	var def := Tracks.by_id(id)
	var t := Sim.build_track(def)
	var cls := "rally" if id.contains("-dirt") else "gt"
	var race := Sim.make_race(t, {"rivals": 1, "no_player": true, "mode": "drift_race", "laps": 2, "car_class": cls})
	var b := Drift.battle(race)
	var c: Sim.Car = race.cars[0]
	b.rivals[c] = Drift.make_rival(style)
	var r: Drift.Rival = b.rivals[c]
	var line := Drift.drift_line(t)
	Drift.probing = "vals" in a
	var dt := 1.0 / 60.0
	var nxt := 0.0
	while race.time < secs:
		Drift.drive_rivals(b, race)
		for pair in b.step(race, dt, Sim.step_race(race, dt)):
			if pair[1].type == "judge":
				var e: Dictionary = pair[1]
				print("   JUDGE %d (angle %.0f style %.2f line %.2f)%s" % [e.score, e.angle, e.style, e.line, " L" if e.linked else ""])
			elif pair[1].type == "lost":
				print("   OFF")
		if race.time >= nxt and race.time > 0.0:
			nxt = race.time + 0.2
			var d: Drift = b.scores[c]
			if Drift.probing:
				print("      ", " ".join(r.vals))
			print("t %5.1f idx %4d zone %2d rdir %2d wheel %5.2f slip %5.1f off %5.1f line %5.1f s %4.1f knocks %d" % [race.time, c.idx, d.zone, r.dir, c.in_steer, rad_to_deg(c.body_slip), c.off, Drift.drift_line(t)[c.idx], c.s, c.knocks])
	quit()
