extends SceneTree
## Night circuits (Guillaume, 2026-12-08): the Settings choice decides, and on every circuit the
## lamps' cones reach the road but never its middle (bridges aside, where no lamp may stand below the deck).
## Also races a few frames at night on each track with real frames, so the light map runs.

var g: Game
var frame := 0
var ids: Array = []
var k := -1
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	Save.reset()
	Save.set_setting("tutorial_offered", true)
	Save.set_setting("night", "off")
	check(not Night.wanted(), "night off: day")
	Save.set_setting("night", "on")
	check(Night.wanted(), "night on: night")
	for cup in Cups.ALL:
		Save.offer_trophy(cup.id, 1)
	ids = Cups.open_tracks()
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)


func _lamp_gaps(w: World) -> void:
	var t := w.track
	var lamps: Array = w.night.lamps
	var mid_lit := 0
	for j in t.n:
		var m := t.pos(j)
		if lamps.any(func(l): return Geometry2D.is_point_in_polygon(m, l[2])):
			mid_lit += 1
	var on_road := lamps.filter(func(l): return Sim.locate(t, (l[2] as PackedVector2Array)[CONE_TIP].x, (l[2] as PackedVector2Array)[CONE_TIP].y)[2] < t.half)
	check(lamps.size() > 8, "%s: %d lamps" % [t.def.id, lamps.size()])
	check(on_road.size() == lamps.size(), "%s: every lamp's cone reaches onto the road" % t.def.id)
	# Guillaume, 2026-12-08: left and right lights must not reach the middle of the road
	check(mid_lit == 0, "%s: no lamp cone reaches the middle of any road (%d samples)" % [t.def.id, mid_lit])


const CONE_TIP := 7  # the middle of the far arc


func _process(_d: float) -> bool:
	frame += 1
	if frame % 4 != 0:
		return false
	if k >= 0:
		check(g.world.night != null and g.state == "race", "%s raced at night" % ids[k])
		if g.world.night:
			_lamp_gaps(g.world)
		g._on_action("quit", null)
	k += 1
	if k >= ids.size():
		Save.set_setting("night", "off")
		g._on_action("night", null)  # off -> auto; then auto -> on rebuilds the menu circuit at night
		Save.set_setting("night", "auto")
		g._on_action("night", null)
		check(g.world.night != null, "Settings: night on rebuilds the circuit behind the menu")
		print("all checks passed" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails else 0)
		return true
	g._on_action("quick", ids[k])
	return false
