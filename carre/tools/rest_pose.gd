extends SceneTree
## Writes the riders' stance the mesh is made in, for tools/rider_mesh.py: godot ... tools/rest_pose.gd -- out.json


func _initialize() -> void:
	var out := {}
	var j := RiderBody.joints(0.55, 0.0, 0.0)
	for b in RiderBody.BONES:
		var t: Transform3D = j[b]
		var a := []
		for v: Vector3 in [t.basis.x, t.basis.y, t.basis.z, t.origin]:
			a.append_array([v.x, v.y, v.z])
		out[b] = a
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	quit()
