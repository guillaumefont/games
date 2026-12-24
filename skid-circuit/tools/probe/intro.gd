extends SceneTree
## Pictures of the way into a race (Intro), from the real game: the car pick, its Race button, then a frame
## every so often until the countdown.
## xvfb-run godot --path . --fixed-fps 30 --script tools/probe/intro.gd -- <out dir> <id> <day|night> <drift|drift_race> [step, frames]
var g: Game
var a: PackedStringArray
var f := 0
var go := -1


func _init() -> void:
	a = OS.get_cmdline_user_args()
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child.call_deferred(g)


func _process(_dt: float) -> bool:
	f += 1
	var def := Tracks.by_id(a[1])
	if f == 3:
		Save.set_setting("tutorial_offered", true)
		Save.set_setting("theme", "dark" if a[2] == "night" else "light")
		Save.set_setting("night", "auto")
		Save.set_setting("car_model", Sim.CLASS_MODELS[Sim.track_class(def)][0])
		g.touch_seen = true
		g._on_action("choose", [a[3], a[1]])
	if f == 40:
		g._press("car", [a[3], a[1], g.garage_view])
	if f >= 40 and go < 0 and g.state == "intro" and g.intro.t > 0.0:
		go = f
	var step := int(a[4]) if a.size() > 4 else 10
	if f == 39 or (go > 0 and (f - go) % step == 0):
		var at := -1 if go < 0 else f - go
		root.get_texture().get_image().save_png("%s/%s_%s_%03d.png" % [a[0], a[1], a[2], at + 1])
	return go > 0 and f - go > 160
