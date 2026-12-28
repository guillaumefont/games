extends SceneTree
## Writes the triangles of everything built (group "built") to the file given: tools/mountain/buildings.py bakes their shadows.

func _initialize() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	var out := PackedFloat32Array()
	for n: GeometryInstance3D in get_nodes_in_group("built"):
		var mesh: Mesh = n.multimesh.mesh if n is MultiMeshInstance3D else n.mesh
		var f := mesh.get_faces()
		for i in (n.multimesh.instance_count if n is MultiMeshInstance3D else 1):
			var t := n.global_transform
			if n is MultiMeshInstance3D:
				t *= n.multimesh.get_instance_transform(i)
			for v in f:
				var p := t * v
				out.append_array([p.x, p.y, p.z])
	FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE).store_buffer(out.to_byte_array())
	print("triangles ", out.size() / 9)
	quit()
