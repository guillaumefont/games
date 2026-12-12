extends SceneTree
# Simulation, not arcade (Guillaume, 2026-12-04): holding the rope never takes the car past
# cruise speed, letting go adds no speed, and a rope that snaps taut (hooked late, the car
# already moving away from the tower) costs speed that a hook beside the tower keeps.
const TrackData = preload("res://scripts/track.gd")
const Race = preload("res://scripts/race.gd")
const Defs = preload("res://scripts/track_defs.gd")

var fails := 0
func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func _swing(tr: TrackData, start_sp: float, late: float) -> Array:
	var race := Race.new(tr, "trial", 1)
	var c = race.cars[0]
	var a: TrackData.Anchor = tr.anchors[0]
	var j := (a.entry + int(late)) % tr.n
	c.seg = j; c.pos = tr.P[j]
	c.vel = tr.seg_dir[a.entry] * start_sp   # heading straight on, as on the approach
	c.h = c.vel.angle()
	race.attach(c, 0)
	var top := 0.0
	var first := -1.0
	for i in 50:
		race.step_car(c, 1.0 / 60.0)
		if first < 0.0:
			first = c.vel.length()
		top = maxf(top, c.vel.length())
	var before: float = c.vel.length()
	race.detach(c, true)
	return [top, before, c.vel.length(), first]

func _init() -> void:
	var tr := TrackData.new(Defs.TRACKS[0], "standard")
	var cap := Race.MAX
	var r := _swing(tr, cap, 0)
	check(r[0] <= cap + 1.0, "holding the rope never goes past cruise (top %.0f, cruise %.0f)" % [r[0], cap])
	check(absf(r[2] - r[1]) < 0.5, "letting go adds no speed (%.0f -> %.0f)" % [r[1], r[2]])
	var smooth := _swing(tr, cap * 0.8, 0)
	var jerk := _swing(tr, cap * 0.8, 6)
	check(jerk[3] < smooth[3] - 20.0, "a rope that snaps taut costs speed (%.0f vs %.0f beside the tower)" % [jerk[3], smooth[3]])
	# speed above cruise (a boost strip) fades while hooked, as on a straight, instead of lasting
	# the whole bend (Guillaume, 2026-12-12)
	var fast := _swing(tr, cap * 1.2, 0)
	check(fast[1] < cap * 1.2 - 60.0, "a boost's extra speed fades round the bend (%.0f after starting at %.0f)" % [fast[1], cap * 1.2])
	# boost strips throw the car to the top speed they were tuned for (1.38 x the old 860 cruise),
	# not 38% past cruise as they did once cruise went to 980
	check(absf(Race.MAX * Race.BOOST_K - 1187.0) < 30.0, "a boost strip tops out at its designed speed (%.0f)" % (Race.MAX * Race.BOOST_K))
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
