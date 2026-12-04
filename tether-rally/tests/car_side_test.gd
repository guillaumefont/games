extends SceneTree
# The garage's side views (scripts/car_side.gd) are projected from the game's own vehicle
# models, so they always show the current shapes:
# - every vehicle gives a drawing of a sensible size, standing on the ground, nose to the right
# - most of it is paint, and it takes the paint it is asked for (softened as in the game)
# - closed vehicles show their glass, and no cabin wall shows through a pane (the "diagonal" case)
# - the garage tile draws without the old hand-made outlines
const CarSide = preload("res://scripts/car_side.gd")
const Cosmetics = preload("res://scripts/cosmetics.gd")
const WorldView = preload("res://scripts/world_view.gd")
const Garage = preload("res://scripts/garage.gd")

var bad := 0

func fail(m: String) -> void:
	bad += 1
	printerr(m)

func _initialize() -> void:
	var paint := Color("#3aa0e0")
	var soft := WorldView.soft_col(paint)
	for it in Cosmetics.BODIES:
		var id: String = it["id"]
		var pr: Dictionary = CarSide.profile(id)
		var pts: PackedVector2Array = pr["pts"]
		var lo: Vector2 = pr["lo"]
		var hi: Vector2 = pr["hi"]
		if pts.size() < 300 or pts.size() % 3 != 0:
			fail("%s: a drawing of %d points" % [id, pts.size()])
			continue
		if hi.x - lo.x < 100.0 or hi.x - lo.x > 190.0 or lo.y < -6.0 or lo.y > 4.0 or hi.y < 30.0:
			fail("%s: drawing spans %s to %s (want a car's length, standing on the ground)" % [id, lo, hi])
		var painted := 0
		var glass := 0
		for t in pts.size() / 3:
			if pr["paint"][t] == 1:
				painted += 1
			elif (pr["fixed"][t] as Color).is_equal_approx(WorldView.CC_GLASS):
				glass += 1
		if painted * 5 < pts.size() / 3:
			fail("%s: only %d of %d triangles wear the paint" % [id, painted, pts.size() / 3])
		if glass == 0 and not (id in ["buggy", "crawler", "jeep"]):
			fail("%s: no glass in the side view" % id)
		var m := CarSide.mesh(id, paint)
		var cols: PackedColorArray = m.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var hit := 0
		for c in cols:
			if absf(c.h - soft.h) < 0.03 and c.s > 0.2:
				hit += 1
		if hit < painted * 3 * 0.9:
			fail("%s: the drawing does not take its paint (%d of %d painted points)" % [id, hit, painted * 3])
		# "diagonal": a pane's triangles all come after (in front of) the nearest painted
		# triangles they overlap, so the last triangle drawn inside a near pane is glass
		if glass > 0:
			# (the near side window: the last drawn of the big panes; an edge-on screen is no test)
			var last_glass := -1
			var big := 0.0
			var area := func(t: int) -> float:
				return absf((pts[t * 3 + 1] - pts[t * 3]).cross(pts[t * 3 + 2] - pts[t * 3])) * 0.5
			for t in pts.size() / 3:
				if pr["paint"][t] == 0 and (pr["fixed"][t] as Color).is_equal_approx(WorldView.CC_GLASS):
					big = maxf(big, area.call(t))
			for t in pts.size() / 3:
				if pr["paint"][t] == 0 and (pr["fixed"][t] as Color).is_equal_approx(WorldView.CC_GLASS) and area.call(t) >= big * 0.8:
					last_glass = t
			var over := 0
			var g0 := (pts[last_glass * 3] + pts[last_glass * 3 + 1] + pts[last_glass * 3 + 2]) / 3.0
			for t in range(last_glass + 1, pts.size() / 3):
				if pr["paint"][t] == 1 and Geometry2D.point_is_inside_triangle(g0, pts[t * 3], pts[t * 3 + 1], pts[t * 3 + 2]):
					over += 1
			if over > 0 and big > 40.0:   # under that, the only glass is a screen seen edge-on
				fail("%s: %d painted triangles are drawn over the near window" % [id, over])
	if "SIDES" in Garage.Swatch.new():
		fail("the garage still carries hand-drawn vehicle outlines")
	print("car_side_test: ok" if bad == 0 else "car_side_test: %d failure(s)" % bad)
	quit(1 if bad > 0 else 0)
