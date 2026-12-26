# The "finish line stutter" case (Guillaume, 2026-12-26: "fix the lag when passing the finish
# line"). In Time Trial the ghost first shows when the car crosses the line after lap 1; its
# see-through material had never been drawn, so that frame stopped to compile its shaders
# (a 4 s frame on the software renderer, a visible hitch on a phone). The rope, the sparks
# and the release wind had the same first-draw stall mid-race. The loading screen now draws
# one of each in front of the camera, behind the loading art, and hides them again before
# the countdown.
#   godot --headless --path . --script tests/finish_stutter_test.gd
extends SceneTree

const Settings = preload("res://scripts/settings.gd")
var fails := 0

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func frames(n := 2) -> void:
	for i in n:
		await process_frame

func in_view(cam: Camera3D, n: Node3D) -> bool:
	return cam.is_position_in_frustum(n.global_position)

func _init() -> void:
	root.size = Vector2i(1280, 720)
	var cfg := Settings._load()
	cfg.set_value("options", "tutorial_done", true)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	var ui = main.ui
	var view = main.view

	main.track_idx = 0
	main.variant = "standard"
	main.mode = "trial"
	main.humans = 1
	main._load_race()
	# wait for the race to exist under the loading screen, then look at what it draws
	var warm_seen := false
	var warm_ok := false
	var what := ""
	var t0 := Time.get_ticks_msec()
	while (main.building or main.race == null) and Time.get_ticks_msec() - t0 < 60000:
		await frames(1)
		if not main.building or view.ghost_node == null or not view.ghost_node.visible:
			continue
		warm_seen = true
		var cam: Camera3D = view.camera
		var t: MeshInstance3D = view.car_nodes[0]["tether"]
		var spark: MeshInstance3D = view.spark_pool[0]
		var wind: MeshInstance3D = view._wind_pool[0]
		warm_ok = t.visible and spark.visible and wind.visible and in_view(cam, view.ghost_node) \
			and in_view(cam, t) and in_view(cam, spark) and in_view(cam, wind)
		what = "rope %s, spark %s, wind %s, ghost in view %s" % [t.visible, spark.visible, wind.visible, in_view(cam, view.ghost_node)]
	check(warm_seen, "the loading screen draws the Time Trial ghost before the race shows")
	check(warm_ok, "and the rope, a spark and a wind streak with it, all in the camera's view (%s)" % what)
	t0 = Time.get_ticks_msec()
	while ui.loading.visible and Time.get_ticks_msec() - t0 < 10000:
		await frames(1)
	check(not ui.loading.visible, "the loading screen goes away")
	check(main.phase == "count", "the countdown starts (phase %s)" % main.phase)
	# from here the ghost shows only where a saved lap puts it
	check(view.ghost_node.visible == (main._ghost_sample() != null), "the ghost is put away again unless a saved lap shows it")
	check(not view.car_nodes[0]["tether"].visible, "so is the rope")
	check(not view.spark_pool[0].visible and not view._wind_pool[0].visible, "and the spark and the wind streak")

	if fails > 0:
		printerr("finish_stutter_test: %d failure(s)" % fails)
		quit(1)
	else:
		print("finish_stutter_test: ok")
		quit(0)
