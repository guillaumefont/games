extends SceneTree
## Rides every run of the mountain with a Guide and prints times, falls and the steepest and fastest of it:
##   godot --headless --path . --script tools/roam_balance.gd


func _initialize() -> void:
	if OS.get_cmdline_user_args().size() > 0:
		_challenges()
		return
	var m := Mountain.new()
	for p: Dictionary in m.info.pistes:
		for swing: float in [1.0, 3.5]:
			var g := Guide.new(Guide.past(p))
			g.swing = swing
			var r := Rider.new(m)
			var a := g.line[0]
			var way := g.line[1] - a
			r.put(Vector3(a.x, 0, a.y), atan2(way.x, -way.y), 5.0)
			var falls := []
			var airs := 0
			var off := 0.0
			var t := Time.get_ticks_usec()
			while not g.done() and r.time < 400.0:
				r.step(1.0 / 60.0, g.steer(r))
				if r.hit != "":
					falls.append("%s@%d" % [r.hit, g.at])
				if r.landed_air > 0.4:
					airs += 1
				off = maxf(off, g.off(r.pos))
			var us := (Time.get_ticks_usec() - t) / (r.time * 60.0)
			print("%-14s swing %.0f  %6.1f s  %4d m down  top %3.0f km/h  mean %3.0f  airs %d  off %.0f  falls %s  %.0f us/step" % [p.name, swing, r.time,
				m.height(a.x, a.y) - r.pos.y, r.top_speed * 3.6, p.line.size() * 12.0 / r.time * 3.6, airs, off, falls, us])
	_challenges()


## Between their own flags, as `Challenges.MARKS` counts: straight down, linked turns, and wide ones.
func _challenges() -> void:
	var g: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.set_process(false)
	g.roam.progress.open_all()
	var ro := g.roam
	var only := OS.get_cmdline_user_args()          # names, to do just those: -- "Le Goulet"
	for c in ro.tasks.all:
		if only.size() > 0 and not c.name in only:
			continue
		var out := []
		for swing: float in [0.5, 2.0, 3.5]:
			for hop in ([false, true] if c.more() else [false]):
				var back := Vector2(c.start.x, c.start.z) - c.way * (11.0 if c.name == "Les Séracs" else 14.0)      # that one starts right under its rim
				ro.drop(back, atan2(c.way.x, -c.way.y), 3.0)
				var way := [[back.x, back.y]]
				if c.kind == Challenges.GATES:           # from gate to gate; swing does nothing much here
					for q in c.line:                        # down the run to the first one, then a little round the outside of each
						if q.distance_to(Vector2(c.gates[0][0], c.gates[0][1])) < 20.0:
							break
						way.append([q.x, q.y])
					for i in c.gates.size():
						var at := Vector2(c.gates[i][0], c.gates[i][1])
						if i > 0 and i < c.gates.size() - 1:
							at += (at - (Vector2(c.gates[i - 1][0], c.gates[i - 1][1]) + Vector2(c.gates[i + 1][0], c.gates[i + 1][1])) / 2.0).limit_length(6.0) * 0.3
						way.append([at.x, at.y])
						for p: Dictionary in g.mountain.info.pistes:      # and round a rock that stands before the next
							for s: float in (p.isles if p.name == c.name and i < c.gates.size() - 1 else []):
								var rock := Vector2(p.line[int(s / 12.0)][0], p.line[int(s / 12.0)][1])
								var next := Vector2(c.gates[i + 1][0], c.gates[i + 1][1])
								if (rock - at).dot(next - at) > 0.0 and (rock - next).dot(at - next) > 0.0 and rock.distance_to(at) < 90.0:
									var past := Guide.past(p)
									for k in range(int(s / 12.0) - 1, int(s / 12.0) + 3):
										var q := Vector2(past[k][0], past[k][1])
										if (q - at).dot(next - at) > 8.0 * next.distance_to(at) and (q - next).dot(at - next) > 8.0 * next.distance_to(at):
											way.append(past[k])
					way.append([c.line[-1].x, c.line[-1].y])
				else:
					var past := []                        # round the clumps in the middle of the run
					for p: Dictionary in g.mountain.info.pistes:
						if c.name.begins_with(p.name) and not p.clumps.is_empty():
							past = Guide.past(p)
							for i in p.line.size():
								if c.line.has(Vector2(p.line[i][0], p.line[i][1])):
									way.append(past[i])
					if past.is_empty():
						for q in c.line:
							way.append([q.x, q.y])
				var from := c.line[-1] if c.line.size() > 0 else Vector2(c.start.x, c.start.z)
				var on := c.out if c.out != Vector2.ZERO else c.way
				for k in range(1, 40):
					way.append([from.x + on.x * k * 12.0, from.y + on.y * k * 12.0])
				ro.autoplay = Guide.new(way)
				ro.autoplay.swing = swing if c.kind != Challenges.GATES else (swing - 1.0) * 0.2
				c.best = 0.0
				c.medal = -1
				var began := false
				var t := 0.0
				var on_lip := false
				while t < 260.0 and not (began and ro.tasks.on == null):
					var near := false
					for l: Array in g.mountain.info.lips:
						var d := Vector2(ro.rider.pos.x - l[0], ro.rider.pos.z - l[1]).dot(Vector2(l[2], l[3]))
						near = near or absf(d) < 0.5 and Vector2(ro.rider.pos.x - l[0], ro.rider.pos.z - l[1]).length() < 14.0
					ro.auto_pop = hop and near and not on_lip
					on_lip = near
					ro.step()
					t += Game.STEP
					began = began or ro.tasks.on == c
				out.append("%s%.0f: %s" % ["popped " if hop else "", swing, RoamHud.worth(c, c.best) + (" (%d missed)" % ro.tasks.missed if ro.tasks.missed else "") if c.best > 0.0 else "failed"])
		print("%-14s %s" % [c.name, "   ".join(out)])
	quit()
