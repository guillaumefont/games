extends SceneTree
## Draws the app icons from the logo (Ui.draw_logo with the word "S"): icon.png (512),
## icons/icon-192.png and the Android adaptive layers (432). Run from the skid-circuit folder:
##   godot --path . --rendering-driver opengl3 -s tools/icon.gd
## (replaces tools/icon.py, the older car-and-kerb icon)

class Icon:
	extends Control
	var mode := "full"  # full, fg, bg, mono

	func _draw() -> void:
		var s := size.x
		if mode == "full" or mode == "bg":
			# asphalt, darker at the bottom, with a soft accent glow
			for k in 32:
				var t := k / 31.0
				draw_rect(Rect2(0, s * t, s, s / 31.0 + 1), Color("#30353e").lerp(Color("#16181d"), t))
			if mode == "bg":
				return
		var inset := s * 0.04 if mode == "full" else s * 0.19  # adaptive icons: keep to the safe zone
		var w := s - 2 * inset
		# the logo's S, big: Ui.draw_logo sizes its letters at 0.62 of the box height
		Ui.draw_logo(self, Rect2(inset - w * 0.08, inset - w * 0.02, w, w * 1.15), "", "S", mode == "mono")

var _f := 0
var _jobs := [["full", 512, "res://icon.png"], ["full", 192, "res://icons/icon-192.png"],
	["fg", 432, "res://icons/adaptive-foreground-432.png"], ["bg", 432, "res://icons/adaptive-background-432.png"],
	["mono", 432, "res://icons/adaptive-monochrome-432.png"]]
var _vp: SubViewport
var _icon: Icon

func _initialize() -> void:
	_next()

func _next() -> void:
	if _vp:
		_vp.queue_free()
	var j: Array = _jobs[0]
	_vp = SubViewport.new()
	_vp.size = Vector2i(j[1], j[1])
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_icon = Icon.new()
	_icon.mode = j[0]
	_icon.size = Vector2(j[1], j[1])
	_vp.add_child(_icon)
	root.add_child(_vp)
	_f = 0

func _process(_d: float) -> bool:
	_f += 1
	if _f < 4:
		return false
	var j: Array = _jobs.pop_front()
	var img := _vp.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(j[2]))
	print("saved ", j[2], " ", img.get_size())
	if _jobs.is_empty():
		return true
	_next()
	return false
