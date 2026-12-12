# Release feel: letting go of the tether is graded (Perfect / Good / none) by how far the
# car's heading is from the bend's exit, and the grade sets how strong the wind and the
# camera widening are. Perfect must be the fastest way out (see tools/release_grade_sweep.gd),
# early and late releases get no grade, and the word shows over the car in a race. The rope's
# share of the grade is in tests/rope_test.gd: here only short-rope releases are counted.
#   godot --headless --path . --script tests/release_grade_test.gd
extends SceneTree

const TrackData = preload("res://scripts/track.gd")
const Race = preload("res://scripts/race.gd")
const Defs = preload("res://scripts/track_defs.gd")
const WorldView = preload("res://scripts/world_view.gd")

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

# a lone AI that lets go when its heading is `deg` degrees short of the bend's exit
class AngleRace extends Race:
	var deg := 3.0
	var got := { "perfect": 0, "good": 0, "": 0 }
	func _init(tr, m, n):
		super(tr, m, n)
	func ai_think(c, dt: float = 1.0 / 60.0) -> void:
		if c.hook >= 0:
			var a = track.anchors[c.hook]
			var left: float = rad_to_deg(Vector2.from_angle(c.vel.angle()).angle_to(a.exit_dir) * c.turn_sign)
			var past_mid := _ahead(a.mid, c.seg) < track.n / 2
			if c.swung > a.total + 0.8 or c.vel.length() < 150.0 or (past_mid and left < deg):
				if c.tight >= ROPE_PERFECT:   # the angle's part of the grade (rope_test.gd has the rope's)
					got[release_grade(c, c.hook)] += 1
				detach(c, true)
			return
		super.ai_think(c, dt)

func drive(deg: float) -> Dictionary:
	var got := { "perfect": 0, "good": 0, "": 0, "time": 0.0 }
	for k in Defs.TRACKS.size():   # every track: on a few alone, another angle can win by a line into the next bend
		var race := AngleRace.new(TrackData.new(Defs.TRACKS[k], "standard"), "race", 0)
		race.deg = deg
		race.cars = [race.cars[0]]
		var c = race.cars[0]
		c.skill = 1.0; c.jitter = 0.0; c.aim = 0.0; c.blunder = 0.0
		while race.clock < 200.0 and not c.finished:
			race.update(1.0 / 60.0)
			race.events.clear()
		got["time"] += c.finish_time
		for g in ["perfect", "good", ""]:
			got[g] += race.got[g]
	return got

func share(d: Dictionary, g: String) -> float:
	return float(d[g]) / maxf(1.0, d["perfect"] + d["good"] + d[""])

func _init() -> void:
	# grades follow the line
	var best := drive(3.0)
	var wide := drive(14.0)
	var late := drive(-8.0)
	var early := drive(28.0)
	print("perfect line %s\nturned early %s\nlate %s\nmid-bend %s" % [best, wide, late, early])
	check(share(best, "perfect") > 0.7, "letting go just before the exit lines up is mostly Perfect")
	check(share(wide, "good") > 0.6 and share(wide, "perfect") < 0.1, "a little early is mostly Good")
	check(share(late, "") > 0.9, "too late (aiming at the inner edge) gets no grade")
	check(share(early, "") > 0.9, "far too early (mid-bend) gets no grade")
	check(best["time"] < wide["time"] and best["time"] < late["time"] and best["time"] < early["time"],
		"the Perfect line is the fastest of them (%.1f s)" % best["time"])

	# a human release carries its grade, and the run counts them
	var race := Race.new(TrackData.new(Defs.TRACKS[0], "standard"), "trial", 1)
	var me = race.cars[0]
	var seen := 0
	var with_g := 0
	while race.clock < 30.0:
		race.ai_think(me)    # the autopilot drives the player's car (as main._autopilot)
		race.inputs[0]["held"] = me.hook >= 0
		race.update(1.0 / 60.0)
		for e in race.events:
			if e["t"] == "release":
				seen += 1
				with_g += 1 if e.has("g") and e["g"] in ["perfect", "good", ""] else 0
		race.events.clear()
	check(seen > 3 and with_g == seen, "every player release says its grade (%d releases)" % seen)
	check(me.grades["perfect"] + me.grades["good"] > 0, "the run counts graded releases %s" % me.grades)

	# stronger feedback for a better line; the widening opens fast and settles
	var wb: Dictionary = WorldView.WIND_BY_GRADE
	var cb: Dictionary = WorldView.WIDEN_BY_GRADE
	check(wb["perfect"] > wb["good"] and wb["good"] > wb[""], "wind grows with the grade")
	check(cb["perfect"] > cb["good"] and cb["good"] > cb[""], "camera widening grows with the grade")
	# letting go adds no speed, so a release with no grade gets no speed effect at all
	# (Guillaume, 2026-12-12: wind and widening only on GOOD and PERFECT, softer)
	check(wb[""] == 0.0 and cb[""] == 0.0, "no wind or widening without a grade")
	check(WorldView.WIDEN_DEG <= 5.0, "a soft widening (%.1f deg)" % WorldView.WIDEN_DEG)
	var peak := 0.0
	for i in 60:
		peak = maxf(peak, WorldView.widen_deg(1.0, i / 60.0))
	check(WorldView.widen_deg(1.0, 0.0) == 0.0 and WorldView.widen_deg(1.0, 0.1) > 0.6 * WorldView.WIDEN_DEG,
		"the view opens within a tenth of a second")
	check(peak <= WorldView.WIDEN_DEG and WorldView.widen_deg(1.0, 2.5) < 0.1, "then settles back (peak %.1f deg)" % peak)

	# in the game: the word shows over the car, the view widens, both go away
	root.size = Vector2i(1280, 720)
	preload("res://scripts/settings.gd")._load().set_value("options", "tutorial_done", true)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 5: await process_frame
	main.new_race()
	while main.phase != "race":
		await process_frame
	main.race.events.append({ "t": "release", "h": 0, "g": "perfect" })
	main._handle_events()
	await create_timer(0.15).timeout
	var ui = main.ui
	check(ui.grade.text == "PERFECT" and ui.grade.modulate.a > 0.5, "PERFECT shows after a perfect release")
	var car_px: Vector2 = main.view.camera.unproject_position(main.view.car_node(0).global_position)
	var mid: Vector2 = ui.grade.position + ui.grade.size * 0.5
	check(mid.distance_to(car_px) < 140.0 and mid.y < car_px.y, "the word is just over the car")
	check(main.view.camera.fov > WorldView.FOV + 1.0, "the view widens (fov %.1f)" % main.view.camera.fov)
	await create_timer(2.5).timeout
	check(ui.grade.modulate.a < 0.05, "the word fades")
	check(absf(main.view.camera.fov - WorldView.FOV) < 0.3, "the view is back to normal (fov %.1f)" % main.view.camera.fov)
	print("FAILS: ", fails)
	quit(1 if fails else 0)
