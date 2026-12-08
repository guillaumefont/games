extends SceneTree
## Night circuits (Guillaume, 2026-12-08): the Settings choice decides, and on every circuit the
## lamps leave no long dark stretch of road (bridges aside, where no lamp may stand below the deck).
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
	var worst := 0.0
	var run := 0.0
	for i in t.n * 2:
		var j := i % t.n
		var p := t.pos(j)
		var lit := t.over[j] == 1 or w.night.lamps.any(func(l): return p.distance_to(l[3]) < l[2] * 0.75)
		run = 0.0 if lit else run + t.ds
		worst = maxf(worst, run)
	check(w.night.lamps.size() > 8, "%s: %d lamps" % [t.def.id, w.night.lamps.size()])
	check(worst < 40.0, "%s: longest unlit stretch %.0f m" % [t.def.id, worst])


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
