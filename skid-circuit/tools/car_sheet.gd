extends SceneTree
## Draws every garage car (the rendered 3D models, painted) side by side and saves a PNG:
##   godot --path . --rendering-driver opengl3 -s tools/car_sheet.gd -- --out=/tmp/cars.png

class One:
	extends Control
	var model := 0
	var paint := Color.WHITE

	func _draw() -> void:
		Garage.draw_preview(self, size / 2.0, size.y / 5.2, model, paint, -PI / 2.0)

var _f := 0

func _initialize() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#3d434d")
	bg.size = Vector2(960, 600)
	root.add_child(bg)
	for i in Garage.MODELS.size():
		var o := One.new()
		o.model = i
		o.paint = Garage.PAINTS[i % Garage.PAINTS.size()].color
		o.position = Vector2((i % 4) * 240, (i / 4) * 300)
		o.size = Vector2(240, 300)
		bg.add_child(o)

func _process(_d: float) -> bool:
	_f += 1
	if _f < 5:
		return false
	var out := "/tmp/cars.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	root.get_texture().get_image().save_png(out)
	return true
