extends SceneTree
## A picture of the factory after some rushes:
##   xvfb-run -a godot --rendering-driver opengl3 --path . --resolution 1080x1300 --script tools/factory_shot.gd -- /tmp/a.png 9


func _initialize() -> void:
	seed(4)
	var a := OS.get_cmdline_user_args()
	var stage := Stage.new()
	root.add_child(stage)
	await process_frame
	stage.factory.build(Rules.open_shops(int(a[1])), Rules.shop_labels())
	stage.show_floor(true)
	stage.factory.animate(0, "", false)
	var people := [[Factory.ME, Vector3(-1.6, 0, -2.6), -.6], [Stage.FOLK[0], Vector3(4.1, 0, 10), PI], [Stage.FOLK[1], Shop.SPOTS[0], PI],
		[Stage.FOLK[3], Shop.SPOTS[1], PI], [Stage.FOLK[2], Vector3(.7, 0, 11), PI]]
	for p in people:
		var w := Walker.new(p[0])
		w.position = p[1]
		w.rotation.y = p[2]
		stage.floor_set.add_child(w)
	for i in 5:
		var s := root.get_visible_rect().size
		stage.frame("floor", s, 0, s.y, .1)
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[0])
	quit()
