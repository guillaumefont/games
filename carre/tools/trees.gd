extends SceneTree
## Writes the trees for the tools in tools/mountain:
##	godot --headless --path . --script tools/trees.gd -- /tmp/trees.bin /tmp/stands.bin
## Their shapes (each with its number of corners, the corners and which way they face), and how each one stands: the three
## columns of its turn and its place, 12 floats.


func _initialize() -> void:
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	for t in Woods.TREES:
		var a := Woods._tree(t[0], t[1], t[2]).surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		f.store_32(v.size())
		f.store_buffer(v.to_byte_array())
		f.store_buffer(n.to_byte_array())
	var m := Mountain.new()
	var out := PackedVector3Array()
	for i in range(0, m.firs.size(), 3):
		var x := m.firs[i]
		var z := m.firs[i + 1]
		var at := Woods.place(m, x, z, m.firs[i + 2], Woods.kind(m, x, z))
		out.append_array([at.basis.x, at.basis.y, at.basis.z, at.origin])
	FileAccess.open(OS.get_cmdline_user_args()[1], FileAccess.WRITE).store_buffer(out.to_byte_array())
	quit()
