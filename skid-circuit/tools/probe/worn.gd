extends SceneTree
# A close look at one track's worn tyre marks (World._worn_marks) round a judged bend, with no cars:
#   xvfb-run godot --rendering-driver opengl3 --path . --resolution 900x900 --script tools/probe/worn.gd -- --track=driftpark --zone=2 --out=/tmp/worn.png [--span=90]
var _w: World
var _out := ""
var _frames := 0
var _zoom := 8.0


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var t := Sim.build_track(Tracks.by_id(args.get("track", "driftpark")))
	_w = World.new()
	root.add_child(_w)
	_w.setup(t)
	var zl := Drift.zones(t)
	var zd: Dictionary = zl[clampi(int(args.get("zone", "0")), 0, zl.size() - 1)]
	var span := float(args.get("span", "90"))
	_w.cam.position = t.pos(zd.apex, 0.0)
	_w.cam.rotation = 0.0
	_zoom = 720.0 / span
	_out = args.get("out", "/tmp/worn.png")


func _process(_dt: float) -> bool:
	_frames += 1
	_w.cam.zoom = Vector2.ONE * _zoom
	_w.cam.make_current()
	if _frames == 6:
		root.get_texture().get_image().save_png(_out)
		print("saved ", _out)
		quit()
	return false
