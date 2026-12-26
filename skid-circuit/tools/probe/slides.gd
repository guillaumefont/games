extends SceneTree
## How much each class slides on its own ground (Guillaume, 2026-12-23: "Pickups don't slide enough on the ice", "Same for dirt"). On open
## ground from 95 km/h: the angle, speed and path radius after
## 2 s at a held wheel; then the wheel let go: how long and how far the car stays sideways (over 6
## degrees). Then, per class: thumbs on the circuits, and one drift race of rivals each.
##   godot --headless --path . --script tools/probe/slides.gd [-- '{"tuning key": value}' [feel|thumb|race] [class]]
const THUMBS := {
	"steady": {"line": 3.0, "mid": 1.0, "look_s": 0.9, "angle": 26.0},
	"average": {"line": 2.5, "mid": 1.0, "look_s": 0.8},
	"clumsy": {"line": 2.0, "mid": 1.0, "wobble": 0.18, "react": 0.3},
}
const IDS := {
	"tarmac": ["driftpark", "harbourhook", "mesa"],
	"ice": ["frozenlake", "glacier", "polarring"],
	"gravel": ["timberflick", "quarrysweep", "driftpark-dirt", "mesa-dirt"],
}


func _init() -> void:
	var extra: Dictionary = {}
	var part := ""
	var classes := ["street", "muscle", "ice", "pickup", "rally", "buggy"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("{"):
			extra = JSON.parse_string(a)
		elif a in classes:
			classes = [a]
		else:
			part = a
	for cls: String in classes:
		if part in ["", "feel"]:
			feel(cls, extra)
		if part in ["", "thumb"]:
			thumbs(cls, extra)
		if part in ["", "race"]:
			rivals(cls, extra)
	quit()


func feel(cls: String, extra: Dictionary) -> void:
	var pts := []
	for k in 16:
		pts.append([cos(TAU * k / 16.0) * 3000.0, sin(TAU * k / 16.0) * 3000.0])
	var t := Sim.build_track({"id": "_open", "points": pts, "width": 900.0, "runoff": 5.0, "surface": Sim.world_of(cls)}, 12.0)
	var line := "%-7s" % cls
	for w in [0.1, 0.2, 0.4, 0.7, 1.0]:
		var m: int = Sim.CLASS_MODELS[cls][0]
		var race := Sim.make_race(t, {"rivals": 0, "laps": 9, "player_slot": 0, "tuning": extra, "car_class": cls, "player_model": m, "player_rating": Garage.rating(m)})
		var c := race.cars[0]
		race.time = 5.0
		c.s = 26.5
		c.vx = cos(c.va) * c.s
		c.vy = sin(c.va) * c.s
		c.in_analog = true
		var va0 := 0.0
		for i in 120:
			c.in_steer = w
			va0 = c.va
			Sim.step_race(race, 1.0 / 60.0)
			c.wrong_t = 0.0
		var ang := rad_to_deg(absf(c.body_slip))
		var kmh := c.s * 3.6
		var radius := c.s / maxf(absf(Sim.wrap_angle(c.va - va0)) * 60.0, 1e-3)
		var out := 0.0
		var far := 0.0
		c.in_steer = 0.0
		while absf(c.body_slip) > deg_to_rad(6.0) and out < 8.0:
			Sim.step_race(race, 1.0 / 60.0)
			c.wrong_t = 0.0
			out += 1.0 / 60.0
			far += c.s / 60.0
		line += " | w%.1f %.0f deg %.0f km/h R%.0f, out %.2f s %.0f m" % [w, ang, kmh, radius, out, far]
	print(line)
	# thrown (0.8 of the wheel for 0.8 s), then eased to a light wheel: does the drift hold?
	line = "        thrown, then eased:"
	for w in [0.15, 0.25, 0.4]:
		var m: int = Sim.CLASS_MODELS[cls][0]
		var race := Sim.make_race(t, {"rivals": 0, "laps": 9, "player_slot": 0, "tuning": extra, "car_class": cls, "player_model": m, "player_rating": Garage.rating(m)})
		var c := race.cars[0]
		race.time = 5.0
		c.s = 26.5
		c.vx = cos(c.va) * c.s
		c.vy = sin(c.va) * c.s
		c.in_analog = true
		line += " | w%.2f" % w
		for i in 228:
			c.in_steer = 0.8 if i < 48 else w
			Sim.step_race(race, 1.0 / 60.0)
			c.wrong_t = 0.0
			if i in [47, 107, 167, 227]:
				line += " %.0f" % rad_to_deg(absf(c.body_slip))
	print(line + " deg (at the throw, 1, 2, 3 s on)")


func thumbs(cls: String, extra: Dictionary) -> void:
	var ms: Array = Sim.CLASS_MODELS[cls]
	var ids: Array = IDS[Sim.world_of(cls)]
	for mi: int in [ms[0], ms[ms.size() - 1]]:
		for th in THUMBS:
			var a := {}
			var n := ids.size() * 2.0
			for id: String in ids:
				for sd in 2:
					var r := ThumbDrift.drive(Tracks.by_id(id), extra, THUMBS[th], sd + 1, 2, mi)
					for k in ["lost_off", "walls", "spins", "mean", "slide_s", "avg", "links", "time"]:
						a[k] = a.get(k, 0.0) + float(r.get(k, 0.0)) / n
			print("  %-8s %-8s off %4.1f  walls %4.1f  spins %.1f  %2.0f deg  sideways %2.0f%%  judged %2.0f  links %.1f  lap %3.0f s" % [Garage.MODELS[mi].id, th, a.lost_off, a.walls, a.spins, a.mean, 100.0 * a.slide_s / a.time, a.avg, a.links, a.time / 2.0])


func rivals(cls: String, extra: Dictionary) -> void:
	for id: String in IDS[Sim.world_of(cls)]:
		var def := Tracks.by_id(id)
		var t := Sim.build_track(def)
		seed(id.hash())
		var race := Sim.make_race(t, {"rivals": Drift.RACE_RIVALS, "no_player": true, "mode": "drift_race", "laps": Drift.RACE_LAPS, "tuning": extra, "car_class": cls})
		var b := Drift.battle(race, id.hash())
		while not b.over and race.time < 400.0:
			Drift.drive_rivals(b, race)
			b.step(race, 1.0 / 60.0, Sim.step_race(race, 1.0 / 60.0))
		var line := "  race %-10s" % id
		for c in race.cars:
			var d: Drift = b.scores[c]
			line += "  | bend %2.0f off %d walls %d %.2f par" % [d.average(), d.lost, c.knocks, d.score / (Drift.par(def) * Drift.RACE_LAPS / Drift.LAPS)]
		print(line, "  %.0f s" % race.time)
