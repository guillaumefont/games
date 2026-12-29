extends SceneTree
## Writes how every tree stands, as `Woods` hands it to the graphics card (last step of tools/mountain/light.sh):
##	godot --headless --path . --script tools/stands.gd


func _initialize() -> void:
	var w := Woods.new()
	w.anew = true
	w.setup(Mountain.new())
	var a := w.all_stood
	for i in a.size():                          # a millimetre, a thousandth: the rest is only noise that doesn't pack
		a[i] = snappedf(a[i], 1.0 / (128.0 if i % Woods.FLOATS % 4 == 3 and i % Woods.FLOATS < 12 else 1024.0))
	var f := FileAccess.open_compressed(Woods.STOOD, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_buffer(a.to_byte_array())
	f.close()
	print(a.size() / Woods.FLOATS, " trees, ", FileAccess.get_file_as_bytes(Woods.STOOD).size(), " bytes")
	w.free()
	quit()
