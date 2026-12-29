extends SceneTree
## Of the nets the bake has drawn outside the bends of the hard runs, keeps what stands before rock or a precipice
## (`Mountain.danger`), in assets/mountain/nets.json:
##	godot --headless --path . --script tools/nets.gd


func _initialize() -> void:
	var m := Mountain.new()
	var drawn: Array = JSON.parse_string(FileAccess.get_file_as_string(Mountain.DIR + "mountain.json")).nets
	var kept := []
	var was := 0.0
	var now := 0.0
	for l: Array in drawn:
		var net := PackedVector2Array(l.map(func(q: Array) -> Vector2: return Vector2(q[0], q[1])))
		# out: away from the run it belongs to
		var mid := net[net.size() / 2]
		var near := Vector2.INF
		for r: Dictionary in m.info.pistes:
			for q: Array in r.line:
				if mid.distance_to(Vector2(q[0], q[1])) < mid.distance_to(near):
					near = Vector2(q[0], q[1])
		var out := PackedVector2Array()
		for i in net.size():
			var o := (net[mini(i + 1, net.size() - 1)] - net[maxi(i - 1, 0)]).normalized().orthogonal()
			out.append(o if o.dot(mid - near) > 0.0 else -o)
		was += net.size() * 3.0
		for one in m.needed(net, out):
			now += one.size() * 3.0
			kept.append(Array(one).map(func(p: Vector2) -> Array: return [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]))
	FileAccess.open(Mountain.DIR + "nets.json", FileAccess.WRITE).store_string(JSON.stringify(kept, "", false))
	print("%d m of net outside the bends, %d of them needed, in %d pieces" % [was, now, kept.size()])
	quit()
