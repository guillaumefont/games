extends SceneTree
## Writes the trees' shapes as triangles, for tools/mountain/trees.py to bake the light on them:
##	godot --headless --path . --script tools/trees.gd -- /tmp/trees.bin


func _initialize() -> void:
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	for t in Woods.TREES:
		var a := Woods._tree(t[0], t[1], t[2]).surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		f.store_32(v.size())
		f.store_buffer(v.to_byte_array())
		f.store_buffer(n.to_byte_array())
	quit()
