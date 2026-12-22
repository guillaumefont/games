extends SceneTree
## Bakes the track into assets/course.bin. Run after any change to Course:
##   godot --headless --path . --script tools/bake.gd


func _initialize() -> void:
	var c := Course.new(false)
	c.bake()
	c.write()
	print("course: %d m, finish at %d m, grid %d x %d, drop %d m" % [c.length, c.finish, c.nx, c.nz, -c.cy[-1]])
	quit()
