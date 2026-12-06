extends SceneTree
## Renders the car-only logo (Guillaume, 2026-12-06: "How about just the car?"): the garage's Dart,
## drawn by Garage.draw_car, on a few backgrounds, as app icon previews.
##   godot --path . --rendering-driver opengl3 -s tools/logo_car.gd -- --out=/tmp/logo.png

class Tile:
	extends Control
	var bg := Color.BLACK
	var bg2 := Color.BLACK
	var angle := -0.6

	func _draw() -> void:
		var s := size.x
		var m := World.round_rect_points(Rect2(Vector2.ZERO, size), s * 0.22)
		var cols := PackedColorArray()
		for p in m:
			cols.append(bg.lerp(bg2, p.y / s))
		draw_polygon(m, cols)
		Garage._base = Transform2D(angle - PI / 2.0, Vector2.ONE * s * 0.185, 0.0, Vector2(s * 0.5, s * 0.52))
		draw_set_transform_matrix(Garage._base)
		Garage.draw_car(self, 0, Color("#ff7a1a"), 0.25, false, Vector2(-0.35, 0.3))
		Garage._base = Transform2D.IDENTITY
		draw_set_transform_matrix(Garage._base)

var _f := 0

func _initialize() -> void:
	root.size = Vector2i(1000, 360)
	var host := ColorRect.new()
	host.color = Color("#24272e")
	host.size = Vector2(1000, 360)
	root.add_child(host)
	var bgs := [[Color("#3b404a"), Color("#1c1f25"), 0.6], [Color("#3b404a"), Color("#1c1f25"), 0.0], [Color("#f4f5f7"), Color("#d9dce1"), 0.6]]
	for i in bgs.size():
		var t := Tile.new()
		t.bg = bgs[i][0]
		t.bg2 = bgs[i][1]
		t.angle = bgs[i][2]
		t.position = Vector2(40 + i * 320, 40)
		t.size = Vector2(280, 280)
		host.add_child(t)

func _process(_d: float) -> bool:
	_f += 1
	if _f < 5:
		return false
	var out := "/tmp/logo.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	root.get_texture().get_image().save_png(out)
	return true
