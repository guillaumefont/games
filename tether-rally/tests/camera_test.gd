extends SceneTree
# Headless check of the cinematic camera shots (WorldView.CINE_SHOTS):
# - racing keeps the top-down gameplay view (no shot, no fog)
# - "finish line stutter": the fog switch never flips (menu, countdown, race, finish, results),
#   only its density, since flipping it swaps every material's shader version mid-race
# - the countdown intro is back to the gameplay view by GO (3.0 s into the countdown)
# - the low orbits never put the lens inside the land, a road bank or a bridge, on any track
# - no shot frames the car closer than WorldView.CINE_MIN_DIST ("Closeup" case: the old 2.6 m
#   tutorial orbit and 3.1 m win chase filled the screen and showed the low-poly facets)
const TrackData = preload("res://scripts/track.gd")
const Race = preload("res://scripts/race.gd")
const Defs = preload("res://scripts/track_defs.gd")
const WorldView = preload("res://scripts/world_view.gd")

var bad := 0

func fail(msg: String) -> void:
	bad += 1
	printerr(msg)

func _initialize() -> void:
	_run()

func _run() -> void:
	var view := WorldView.new()
	root.add_child(view)
	await process_frame   # _ready: camera, environment
	var dt := 1.0 / 30.0
	for shot in WorldView.CINE_SHOTS:
		for d in WorldView.CINE_SHOTS[shot]["dist"]:
			if d < WorldView.CINE_MIN_DIST:
				fail("%s shot frames the car from %.1f m (min %.1f m)" % [shot, d, WorldView.CINE_MIN_DIST])
	for ti in Defs.TRACKS.size():
		var tr := TrackData.new(Defs.TRACKS[ti], "standard")
		view._clear(tr)
		view._build_relief()
		var race := Race.new(tr, "race", 1)
		var c = race.cars[0]
		if ti == 0:
			# intro: low at the start, gameplay view again by GO
			view.cine_reset()
			view.cine("intro", c)
			view.update_camera(race, "count", 0.0, true)
			# "too close to the ground" (Guillaume, 2026-12-04, of the start and after-finish cameras):
			# the intro starts well above the cars (it was under 3 m), still lower than the race view
			var up: float = view.camera.position.y - (tr.height_at(c.last_s) * WorldView.U)
			if up < 5.5 or up > 12.0:
				fail("too close to the ground: the intro starts %.2f m up (wanted 5.5 to 12)" % up)
			for shot in ["finish", "win"]:
				var sh: Dictionary = WorldView.CINE_SHOTS[shot]
				if float(sh["dist"][0]) * sin(deg_to_rad(float(sh["pitch"][0]))) < 4.5 or float(sh["dist"][0]) < 10.0:
					fail("too close to the ground: the %s shot sits too low or too near" % shot)
			var t := 0.0
			while t < 3.0:
				view.update_camera(race, "count", dt)
				t += dt
			if view.cine_active():
				fail("intro still on screen at GO (k %.2f)" % view.cine_k)
			# racing: plain gameplay view at the gameplay pitch, no fog
			view.cine("")
			view.update_camera(race, "race", dt)
			var look := view.camera.global_transform.basis.z
			var pitch := rad_to_deg(asin(look.y))
			if absf(pitch - rad_to_deg(WorldView.PITCH)) > 0.5 or view.env.fog_density > 0.0:
				fail("racing camera changed (pitch %.1f, fog %.3f)" % [pitch, view.env.fog_density])
			_finish_line_stutter(view, race)
		# every shot, all the way round the track: the eye stays clear of the land
		var worst := INF
		var sv := 0.0
		while sv < tr.L:
			var q := tr.point_at(sv)
			c.pos = q["pos"]
			c.h = (q["dir"] as Vector2).angle()
			c.last_s = sv
			for shot in ["finish", "win", "card", "freeze"]:
				view.cine_reset()
				view.cine(shot, c, tr.anchors[0].pos)
				for k in 8:
					view.cine_t = k * 4.0   # round the orbit
					var pose: Array = view._cine_pose()
					var eye: Vector3 = pose[0]
					if eye.distance_to(pose[1]) < WorldView.CINE_MIN_DIST - 0.01:
						fail("%s shot: lens %.2f m from the car" % [shot, eye.distance_to(pose[1])])
						break
					var gap: float = eye.y - view._cine_floor(Vector2(eye.x, eye.z) / WorldView.U)
					worst = minf(worst, gap)
			sv += 150.0
		if worst < 0.2:
			fail("%s: a shot puts the lens %.2f m from the ground" % [Defs.TRACKS[ti]["name"], worst])
	_landscape_outside_the_circuit()
	_wavy_camera()
	view.free()
	if bad > 0:
		printerr("camera_test: %d failure(s)" % bad)
		quit(1)
	else:
		print("camera_test: ok")
		quit(0)

# "finish line stutter": crossing the line started the low finish shot, which switched the
# fog on. Fog on/off picks other shader versions for every material, so the first finish
# compiled them all in one frame. The switch must stay as it is from the menu to the
# results; only the density shows the fog (the low tutorial shots; none on the start, the race or the finish).
func _finish_line_stutter(view, race) -> void:
	var c = race.cars[0]
	var on: bool = view.env.fog_enabled
	var flips := []
	var steps := [["menu", ""], ["count", "intro"], ["race", ""], ["done", "finish"], ["results", "win"], ["menu", ""]]
	var thick := 0.0
	for st in steps:
		if st[0] == "menu":
			view.cine_reset()
		else:
			view.cine(st[1], c)
		for k in 45:
			view.update_camera(race if st[0] != "menu" else null, st[0], 1.0 / 30.0)
			if view.env.fog_enabled != on:
				flips.append(st[0])
				on = view.env.fog_enabled
			if st[0] == "done":
				thick = maxf(thick, view.env.fog_density)
	if not flips.is_empty():
		fail("finish line stutter: the fog was switched on/off during %s" % [flips])
	# "mist at the start" (Guillaume, 2026-12-04, asked what it was for): the start and finish cameras
	# sit high enough to hide the world's edge, so they take no mist; the fog switch still never flips
	if thick > 0.0:
		fail("mist on the finish shot (density %.3f)" % thick)
	if view.env.fog_density > 0.0:
		fail("finish line stutter: fog left on the menu (%.3f)" % view.env.fog_density)
	view.cine_reset()

# "wavy camera" (Guillaume, 2026-12-04: "the new in game camera can be too wavy"): the view was held on
# the circuit by a hard clamp and followed in one stiff step, so it stopped dead and set off again each
# time the car came near the circuit's edge. A car driven round every track at racing speed, on a
# portrait and a landscape screen: the view's acceleration stays low and it never jolts, and the car
# stays well inside the screen.
func _wavy_camera() -> void:
	var dt := 1.0 / 60.0
	for ti in Defs.TRACKS.size():
		var tr := TrackData.new(Defs.TRACKS[ti], "standard")
		for half: Vector2 in [Vector2(775, 1800), Vector2(1400, 780)]:
			var cam := Vector3.ZERO
			var aim := Vector3.ZERO
			var pv := Vector3.ZERO
			var pa := Vector3.ZERO
			var acc := 0.0
			var jerk := 0.0
			var n := 0
			var sv := 0.0
			while sv < tr.L * 2.0:
				var p: Vector2 = tr.point_at(fmod(sv, tr.L))["pos"]
				var p2: Vector2 = tr.point_at(fmod(sv + 6.0, tr.L))["pos"]
				var q := p + (p2 - p) / 6.0 * 620.0 * 0.35   # the view leads the car, as in update_camera
				var m := WorldView.frame_on_circuit(q, q, tr.bounds, half)
				var t3 := Vector3(m.x, 0, m.y)
				if sv == 0.0:
					cam = t3
					aim = t3
				var c0 := cam
				var st := WorldView.follow_step(aim, cam, t3, dt)
				aim = st[0]
				cam = st[1]
				var v := (cam - c0) / dt
				var a := (v - pv) / dt
				if sv > tr.L * 0.5:
					acc += a.length_squared()
					jerk = maxf(jerk, ((a - pa) / dt).length())
					n += 1
					if absf(cam.x - p.x) > half.x * 0.62 or absf(cam.z - p.y) > half.y * 0.62:
						fail("wavy camera: %s: the car drifts to the screen's edge" % Defs.TRACKS[ti]["name"])
						return
				pv = v
				pa = a
				sv += 620.0 * dt
			# the hard clamp and single stiff follow measured 1500-2600 and 470000-590000 here
			if sqrt(acc / n) > 1100.0:
				fail("wavy camera: %s: the view sways (rms acceleration %.0f)" % [Defs.TRACKS[ti]["name"], sqrt(acc / n)])
				return
			if jerk > 150000.0:
				fail("wavy camera: %s: the view jolts (jerk %.0f)" % [Defs.TRACKS[ti]["name"], jerk])
				return

# "landscape outside the circuit" (Guillaume, 2026-12-03, a portrait phone in the forest): with the
# car on the circuit's outer edge the view was centred on it, so half the screen was trees and huts.
# All the way round every track, on a portrait and a landscape screen: the view never shows more
# than a narrow strip past the circuit's bounds on a side where it could show circuit instead, and
# the car stays well inside the screen.
func _landscape_outside_the_circuit() -> void:
	for ti in Defs.TRACKS.size():
		var tr := TrackData.new(Defs.TRACKS[ti], "standard")
		var b := tr.bounds
		for half: Vector2 in [Vector2(775, 1800), Vector2(1400, 780)]:
			var prev := Vector2.INF
			var sv := 0.0
			while sv < tr.L:
				var p: Vector2 = tr.point_at(sv)["pos"]
				var c := WorldView.frame_on_circuit(p, p, b, half)
				for ax in 2:
					if absf(c[ax] - p[ax]) > half[ax] * WorldView.FRAME_SAFE + 0.01:
						fail("%s: the car is %.0f from the view's centre (half screen %.0f)" % [Defs.TRACKS[ti]["name"], absf(c[ax] - p[ax]), half[ax]])
						return
					if b.size[ax] + 2.0 * WorldView.FRAME_EDGE < 2.0 * half[ax]:
						continue   # the circuit is narrower than the screen on this axis
					# land past the circuit on each side: no more than what keeping the car on screen needs
					var need := half[ax] * (1.0 - WorldView.FRAME_SAFE)
					var past_lo := b.position[ax] - (c[ax] - half[ax])
					var past_hi := (c[ax] + half[ax]) - b.end[ax]
					var lim_lo := maxf(WorldView.FRAME_EDGE, need - (p[ax] - b.position[ax])) + WorldView.FRAME_KNEE * 0.25 + 0.01   # the eased corner
					var lim_hi := maxf(WorldView.FRAME_EDGE, need - (b.end[ax] - p[ax])) + WorldView.FRAME_KNEE * 0.25 + 0.01
					if past_lo > lim_lo or past_hi > lim_hi:
						fail("%s: %.0f units of land past the circuit on screen (limits %.0f, %.0f)" % [Defs.TRACKS[ti]["name"], maxf(past_lo, past_hi), lim_lo, lim_hi])
						return
				if prev != Vector2.INF and c.distance_to(prev) > 40.0:
					fail("%s: the view jumps %.0f units for a 20 unit move" % [Defs.TRACKS[ti]["name"], c.distance_to(prev)])
					return
				prev = c
				sv += 20.0
