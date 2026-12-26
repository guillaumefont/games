extends SceneTree
## Writes the cross course out for tools/mountain/bake.py, which sets it in the mountain.


func _initialize() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var c := Course.new()
	FileAccess.open(out + "/course.f32", FileAccess.WRITE).store_buffer(c.heights.to_byte_array())
	FileAccess.open(out + "/course.f16", FileAccess.WRITE).store_buffer(c.shade)
	FileAccess.open(out + "/course.json", FileAccess.WRITE).store_string(JSON.stringify({
		"x0": c.x0, "z0": c.z0, "nx": c.nx, "nz": c.nz, "cx": Array(c.cx), "cy": Array(c.cy), "cz": Array(c.cz)}))
	quit()
