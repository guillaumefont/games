extends SceneTree
## Scores packed boards with every metric the generator measures, the Markov chain included:
##   godot --headless --path . --script tools/board_score.gd -- [board id...]
func _initialize() -> void:
	var ids := OS.get_cmdline_user_args()
	if ids.is_empty():
		for b in Boards.GENERATED:
			ids.append(b.id)
	for id in ids:
		var spec: Dictionary = Boards.spec(id)
		var t0 := Time.get_ticks_msec()
		var sw := BoardGen.sweep(spec)
		var mk := BoardGen.markov(spec, sw)
		var m := BoardGen.metrics(spec, sw, mk)
		print("%s  F=%.2f  (%d ms)" % [id, m.fitness, Time.get_ticks_msec() - t0])
		for who in BoardGen.SIGMA:
			print("  %-12s ball %.0f s  outlanes %.0f%%  left %.0f%%  cups %.0f%%" % [who, mk[who].t_ball, mk[who].outlane_share * 100, mk[who].left_share * 100, mk[who].chaos_share * 100])
		for k in m.metrics:
			var v: Array = m.metrics[k]
			print("  %-16s %8.2f  target %s-%s  sat %.2f" % [k, v[0], v[1], v[2], v[4]])
	quit()
