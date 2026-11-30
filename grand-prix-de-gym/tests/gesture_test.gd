extends SceneTree
## The drawn gestures: every shape drawn the way a child would (bigger or smaller, wobbly, a bit
## slanted, from either side for the U) is recognised, and shapes and swipes are not mixed up.
##   godot --headless --path . --script tests/gesture_test.gd

var fails := 0
var rng := RandomNumberGenerator.new()


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		fails += 1


## A model drawn by hand: scaled, stretched, slanted, wobbly, with many points.
func hand(model: PackedVector2Array, size: float, stretch: float, slant: float, wobble: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(1, model.size()):
		var a := model[i - 1]
		var b := model[i]
		var steps := maxi(2, int(a.distance_to(b) * 20.0))
		for k in steps:
			var p := a.lerp(b, float(k) / steps)
			p = Vector2(p.x * stretch, p.y)
			p.x += slant * (p.y - 0.5)
			out.append(Vector2(200, 100) + p * size + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * wobble * size)
	out.append(Vector2(200, 100) + Vector2(model[-1].x * stretch + slant * (model[-1].y - 0.5), model[-1].y) * size)
	return out


func loop(cw: bool, start: float, turns: float, squash: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 60:
		var a := start + (-1.0 if cw else 1.0) * TAU * turns * i / 59.0
		p.append(Vector2(300 + 60 * cos(a), 200 + 60 * squash * sin(a)) + Vector2(rng.randf_range(-2, 2), rng.randf_range(-2, 2)))
	return p


func line(dir: Vector2) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 20:
		p.append(Vector2(300, 200) + dir * 120.0 * i / 19.0 + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3)))
	return p


func _init() -> void:
	rng.seed = 7
	print("each shape, drawn by hand")
	for s: String in ["shape_u", "shape_l", "shape_j", "shape_z"]:
		for model: PackedVector2Array in Gestures.MODELS[s]:
			var ok := 0
			var live := 0
			var total := 0
			for size: float in [60.0, 150.0, 300.0]:
				for stretch: float in [0.7, 1.0, 1.4]:
					for slant: float in [-0.2, 0.0, 0.2]:
						var pts := hand(model, size, stretch, slant, 0.03)
						total += 1
						if Gestures.matches(pts, s, true):
							ok += 1
						if Gestures.matches(pts, s, false):
							live += 1
			check(ok == total, "%s recognised when the finger lifts (%d/%d)" % [s, ok, total])
			check(live >= total * 0.8, "%s mostly recognised while drawing (%d/%d)" % [s, live, total])

	var loops := 0
	for cw: bool in [true, false]:
		for start: float in [0.0, 1.5, 3.0, 4.5]:
			for squash: float in [0.6, 1.0, 1.4]:
				if Gestures.matches(loop(cw, start, 1.0, squash), "shape_o", false):
					loops += 1
	check(loops == 24, "a loop, either way round, from any point (%d/24)" % loops)
	check(Gestures.matches(loop(false, 0.0, 0.75, 1.0), "shape_o", true), "three quarters of a loop is fine when the finger lifts")
	check(not Gestures.matches(loop(false, 0.0, 0.5, 1.0), "shape_o", true), "half a loop is not a loop")

	print("not mixed up")
	var mixed := PackedStringArray()
	for s: String in ["shape_u", "shape_l", "shape_j", "shape_z"]:
		for model: PackedVector2Array in Gestures.MODELS[s]:
			var pts := hand(model, 150.0, 1.0, 0.0, 0.02)
			check(Gestures.classify(pts) == s, "%s looks like itself (%s)" % [s, Gestures.classify(pts)])
			for other: String in Gestures.SHAPES:
				if other != s and Gestures.matches(pts, other, true):
					mixed.append("%s taken for %s" % [s, other])
	check(mixed.is_empty(), "no shape is taken for another " + ", ".join(mixed))
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var pts := line(d)
		var taken := false
		for s: String in Gestures.SHAPES:
			taken = taken or Gestures.matches(pts, s, true)
		check(not taken, "a straight swipe %s is no shape" % Gestures.swipe_of(pts))
	check(Gestures.swipe_of(line(Vector2.UP)) == "U" and Gestures.swipe_of(line(Vector2.RIGHT)) == "R", "swipes are read the right way")
	check(Gestures.classify(hand(Gestures.MODELS.shape_z[0], 10.0, 1.0, 0.0, 0.0)) == "", "a tiny scribble is nothing")
	check(Gestures.classify(loop(true, 0.0, 1.0, 1.0)) == "shape_o", "a loop is a loop")

	print("fails: ", fails)
	quit(1 if fails > 0 else 0)
