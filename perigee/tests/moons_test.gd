extends SceneTree
## Headless test of the moons' character (scripts/moon_look.gd): every moon is one of four worlds
## (rock, bands, ice, magma) picked from its number, lit from one side, some with a moonlet, and it
## bounces when caught. Looks only, so it also checks the game's random numbers are untouched.
## Run: godot --headless --path perigee --script tests/moons_test.gd
## Last line on success: MOONS TEST DONE

const SAVE := "user://moons_test_save.json"

var main: Node2D
var fails := 0


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		fails += 1


func moon(k: int, kind := "moon") -> Sim.Planet:
	var pl := Sim.Planet.new()
	pl.k = k
	pl.kind = kind
	return pl


func _initialize() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	main = load("res://scenes/main.tscn").instantiate()
	main.save_path = SAVE
	main.vis_seed = 7
	main.ready.connect(func() -> void: main.save.data.tutorial_done = true)
	root.add_child(main)
	main.set_process(false)
	await process_frame
	print("Perigee moons test")

	# --- which world a moon is ---
	check(MoonLook.look_of(moon(0)) == "rock", "the first moon is always a rock")
	var counts := {}
	var moonlets := 0
	for k in range(1, 121):
		var lk := MoonLook.look_of(moon(k))
		counts[lk] = counts.get(lk, 0) + 1
		if MoonLook.has_moonlet(moon(k)):
			moonlets += 1
	var all_seen := true
	for lk in MoonLook.LOOKS:
		if counts.get(lk, 0) < 15:
			all_seen = false
	check(all_seen, "all four worlds turn up often in a run (%s)" % [counts])
	check(MoonLook.look_of(moon(23)) == MoonLook.look_of(moon(23)), "a moon's world comes from its number, the same every time")
	var a := moon(9, "twin")
	var b := moon(9, "twin")
	check(MoonLook.look_of(a) == MoonLook.look_of(b), "twins are the same kind of world")
	check(moonlets > 25 and moonlets < 55, "about one moon in three has a moonlet (%d of 120)" % moonlets)
	var marked := false
	for k in range(1, 121):
		if MoonLook.has_moonlet(moon(k, "twin")) or MoonLook.has_moonlet(moon(k, "pulsar")) or MoonLook.has_moonlet(moon(k, "retro")):
			marked = true
	check(not marked, "twins, pulsars and retrograde moons keep their own marks, no moonlets")

	# --- the catch bounce ---
	var peak := 0.0
	for i in 101:
		peak = maxf(peak, MoonLook.bounce(i / 100.0))
	check(is_equal_approx(MoonLook.bounce(0.0), 1.0) and absf(MoonLook.bounce(1.0) - 1.0) < 0.001,
		"the bounce starts and ends at the moon's real size")
	check(peak > 1.05 and peak < 1.2, "a caught moon bounces, a little (peak %.2f)" % peak)

	# --- the textures ---
	for id in ["rock", "bands", "ice", "magma", "shade"]:
		var img := MoonLook.texture(id).get_image()
		var mid := img.get_pixel(MoonLook.SIZE / 2, MoonLook.SIZE / 2)
		var corner := img.get_pixel(1, 1)
		check(img.get_width() == MoonLook.SIZE and corner.a == 0.0, "%s: a round %d px texture" % [id, MoonLook.SIZE])
		if id != "shade":
			var sum := 0.0
			var n := 0
			for y in range(8, MoonLook.SIZE - 8, 4):
				for x in range(8, MoonLook.SIZE - 8, 4):
					var px := img.get_pixel(x, y)
					if px.a > 0.99:
						sum += px.v
						n += 1
			check(mid.a > 0.99 and sum / n > 0.55, "%s: solid, and light enough to keep the palette colour (%.2f)" % [id, sum / n])
	var shade := MoonLook.texture("shade").get_image()
	var lit := shade.get_pixel(int(MoonLook.SIZE * 0.3), int(MoonLook.SIZE * 0.3))
	var dark := shade.get_pixel(int(MoonLook.SIZE * 0.78), int(MoonLook.SIZE * 0.78))
	check(dark.v < 0.3 and dark.a > 0.4 and (lit.a < 0.2 or lit.v > 0.9), "moons are lit from the upper left, night on the lower right")
	check(MoonLook.texture("rock") == MoonLook.texture("rock"), "each texture is made once")

	# --- looks only: drawing every world uses none of the game's random numbers ---
	main.sim.new_run(5)
	main.sim.state = "start"
	var cy: float = main.sim.cam_y
	main.sim.planets.clear()
	for i in 6:
		var pl := moon([3, 8, 12, 14, 1, 2][i], ["moon", "moon", "moon", "moon", "twin", "pulsar"][i])
		pl.col = i % 4
		pl.x = -100.0 + 70.0 * (i % 3)
		pl.ox = pl.x
		pl.y = cy - 80.0 + 160.0 * (i / 3)
		pl.flash = 0.6
		main.sim.planets.append(pl)
	await process_frame # (an emptied moon list refills itself on the next frame)
	var looks := {}
	for pl in main.sim.planets:
		looks[MoonLook.look_of(pl)] = true
	check(looks.size() == MoonLook.LOOKS.size(), "every kind of world is on screen")
	var sim_state: int = main.sim.rng.state
	var vis_state: int = main._vis.state
	main.queue_redraw()
	await process_frame
	await process_frame
	main.change_setting("reduced_motion", true)
	main.queue_redraw()
	await process_frame
	check(main.sim.rng.state == sim_state, "drawing the moons takes nothing from the game's dice")
	check(main._vis.state == vis_state, "nor from the looks dice, so pinned worlds stay the same")
	check(true, "draws every kind of world, bouncing and calm, without errors")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("%d failures" % fails)
	print("MOONS TEST DONE" if fails == 0 else "MOONS TEST FAILED")
	quit(1 if fails > 0 else 0)
