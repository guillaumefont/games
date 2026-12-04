extends SceneTree
# Rope length is part of the reward: a short rope (tower right beside the car, on the inside of
# the road) scores tightness 1, the middle of the road 0, the outer edge -1, and a tighter
# rope picks up more speed on the swing. Only an apex hook says "APEX".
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
	# the same swing, short rope vs long rope: the short one ends faster
	var tr2 := TrackData.new(Defs.TRACKS[0], "standard")
	var sp := []
	for tight in [1.0, 0.0, -1.0]:
		var race := Race.new(tr2, "trial", 1)
		var c = race.cars[0]
		var a: TrackData.Anchor = tr2.anchors[0]
		c.pos = tr2.P[a.entry]
		c.vel = tr2.seg_dir[a.entry] * 900.0
		c.seg = a.entry
		c.hook = 0
		c.rope = c.pos.distance_to(a.pos)
		c.tight = tight
		for i in 40:
			race.step_car(c, 1.0 / 60.0)
		sp.append(c.vel.length())
	if not (sp[0] > sp[1] + 30.0 and sp[1] > sp[2] + 30.0):
		bad += 1
		printerr("swing speeds by tightness 1/0/-1: %s" % [sp])
	printerr("ROPE BAD: %d  (swing speeds %s)" % [bad, sp])
	quit(1 if bad > 0 else 0)
