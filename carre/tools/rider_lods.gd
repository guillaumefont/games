extends SceneTree
## Lighter versions of the rider for further off: godot --headless --path . --script tools/rider_lods.gd
## After tools/rider_mesh.py. Writes assets/rider_lods.bin: for each, from how many metres off (its error in m), its corners.

func _initialize() -> void:
	RiderBody._read()
	var a := RiderBody._mesh.surface_get_arrays(0)
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	im.generate_lods(60.0, 60.0, [])
	var out := FileAccess.open("res://assets/rider_lods.bin", FileAccess.WRITE)
	var n := mini(im.get_surface_lod_count(0), 6)      # fewer corners than that are no body any more
	print("whole ", a[Mesh.ARRAY_INDEX].size() / 3, " verts ", a[Mesh.ARRAY_VERTEX].size())
	out.store_32(n)
	for i in n:
		var idx := im.get_surface_lod_indices(0, i)
		print(im.get_surface_lod_size(0, i), " m: ", idx.size() / 3)
		out.store_float(im.get_surface_lod_size(0, i))
		out.store_32(idx.size())
		out.store_buffer(idx.to_byte_array())
	quit()
