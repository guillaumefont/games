extends SceneTree
# Rope length counts in the release grade: a short rope (tower right beside the car, on the
# inside of the road) scores tightness 1, the middle of the road 0, the outer edge -1, and a
# perfect release angle on a middling rope is only Good, on a long one no grade.
const TrackData = preload("res://scripts/track.gd")
const Race = preload("res://scripts/race.gd")
const Defs = preload("res://scripts/track_defs.gd")

func _init() -> void:
	var bad := 0
	var edge := Race.HW - TrackData.CR
	for d in Defs.TRACKS:
		var tr := TrackData.new(d, "standard")
		var race := Race.new(tr, "trial", 1)
		for k in tr.anchors.size():
			var a: TrackData.Anchor = tr.anchors[k]
			if a.rail != Vector2.ZERO:
				continue
			var t_in: float = race.rope_tightness(a, a.r - edge)
			var t_mid: float = race.rope_tightness(a, a.r)
			var t_out: float = race.rope_tightness(a, a.r + edge)
			if t_in < 0.9 or absf(t_mid) > 0.15 or t_out > -0.85:
				bad += 1
				printerr("%s bend %d: tightness in %.2f mid %.2f out %.2f" % [d["name"], k, t_in, t_mid, t_out])
	# the grade: a perfect angle on a long rope is no Perfect
	var tr2 := TrackData.new(Defs.TRACKS[0], "standard")
	var race2 := Race.new(tr2, "trial", 1)
	var c = race2.cars[0]
	var a: TrackData.Anchor = tr2.anchors[0]
	var j := a.exit
	c.seg = j; c.pos = tr2.P[j]; c.s = tr2.seg_s0[j]
	c.vel = a.exit_dir.rotated(-a.sign * deg_to_rad(3.0)) * 900.0
	c.turn_sign = a.sign
	var got := []
	for t in [0.8, 0.0, -0.8]:
		c.tight = t
		got.append(race2.release_grade(c, 0))
	if got != ["perfect", "good", ""]:
		bad += 1
		printerr("grades by rope tight/middle/long at a perfect angle: %s" % [got])
	printerr("ROPE BAD: %d  (grades %s)" % [bad, got])
	quit(1 if bad > 0 else 0)
