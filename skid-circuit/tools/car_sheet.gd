extends SceneTree
## Draws every garage car model side by side and saves a PNG (for previews):
##   godot --path . --rendering-driver opengl3 -s tools/car_sheet.gd -- --out=/tmp/cars.png

class Sheet:
	extends Control
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#3d434d"))
		var n := Garage.MODELS.size()
		for i in n:
			var col: Color = Garage.PAINTS[i % Garage.PAINTS.size()].color
			var at := Vector2((i % 4 + 0.5) * size.x / 4.0, (i / 4 + 0.5) * size.y / 2.0)
			Garage.draw_preview(self, at, 34.0, i, col, 0.3)
			draw_string(ThemeDB.fallback_font, at + Vector2(-40, 105), Garage.MODELS[i].name, HORIZONTAL_ALIGNMENT_CENTER, 80, 20)

var _f := 0

func _initialize() -> void:
	root.size = Vector2i(960, 600)
	var s := Sheet.new()
	s.size = Vector2(960, 600)
	root.add_child(s)

func _process(_d: float) -> bool:
	_f += 1
	if _f == 5:
		var out := "/tmp/cars.png"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--out="):
				out = a.substr(6)
		root.get_texture().get_image().save_png(out)
		return true
	return false
