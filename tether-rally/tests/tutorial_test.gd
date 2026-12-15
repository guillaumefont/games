extends SceneTree
# The tutorial can be finished: a scripted thumb taps, holds and lets go when the guided
# bends freeze, then the AI drives; the run reaches the end panel, the AI beats the
# target on its first try, and the extras lap has posts and gems.
const TrackData = preload("res://scripts/track.gd")
const Race = preload("res://scripts/race.gd")
const Defs = preload("res://scripts/track_defs.gd")
const Tutorial = preload("res://scripts/tutorial.gd")
const UI = preload("res://scripts/ui.gd")

func _init() -> void:
	var bad := 0
	var tr := TrackData.new(Defs.TUTORIAL, "standard")
	Tutorial.dress(tr)
	if tr.obstacles.size() < 2 or tr.tokens.size() < 5:
		bad += 1
		printerr("extras: %d posts, %d gems" % [tr.obstacles.size(), tr.tokens.size()])
	var race := Race.new(tr, "trial", 1)
	var tut := Tutorial.new(race)
	var c = race.cars[0]
	var dt := 1.0 / 60.0
	var t := 0.0
	var waits := {}
	var laps: Array = []
	while t < 300.0 and not tut.complete:
		t += dt
		if tut.wait != "":
			waits[tut.wait] = waits.get(tut.wait, 0) + 1
		match tut.wait:
			"tap": tut.tap()
			"hold": race.press(0)
			"release": race.release(0)
			_:
				if tut.hooks >= 1:
					race.ai_think(c)
					race.inputs[0]["held"] = c.hook >= 0
		var sc := tut.update(dt)
		race.update(dt * sc)
		for e in race.events:
			if e["t"] == "lap":
				laps.append(e["lt"])
				tut.on_lap(c.lap - 1, e["lt"])
		race.events.clear()
	printerr("TUTORIAL laps=%s target=%.1f tries=%d hits=%d gems=%d/%d waits=%s" % [str(laps), tut.target, tut.tries, c.hits, c.gems, tr.tokens.size(), str(waits)])
	if not tut.complete:
		bad += 1
		printerr("did not reach the end (stage %s)" % tut.stage)
	if not (waits.has("hold") and waits.has("release") and waits.has("tap")):
		bad += 1
		printerr("the first bend did not freeze for hold and release")
	if tut.tries != 1:
		bad += 1
		printerr("AI needed %d tries at the target" % tut.tries)
	# the target is REF_LAP x TARGET_K: REF_LAP must still be what the AI laps (it stayed at the
	# old 10.0 after the swing boost went, making the target tighter than meant)
	# (its best flying lap: a lap with a wall touch costs a few tenths since walls hurt again,
	# 2026-12-14, and which lap the AI brushes a wall on differs between machines)
	if laps.size() >= 2:
		var best: float = laps.slice(1).min()
		if absf(best - tut.REF_LAP) > tut.REF_LAP * 0.05:
			bad += 1
			printerr("REF_LAP %.2f is off the AI's best lap %.2f" % [tut.REF_LAP, best])
	# loading tips show in every world: no "ice" outside the snow (the slide after letting go
	# was "on the ice" in the dunes too)
	for tip: String in UI.TIPS:
		if " ice" in tip.to_lower():
			bad += 1
			printerr("tip talks about ice in every world: " + tip)
	# one hook advice everywhere, the one the release grade rewards (a short rope: the tower
	# beside you), never the older "as the bend starts" (Guillaume, 2026-12-12)
	var said: String = " ".join(UI.TIPS) + FileAccess.get_file_as_string("res://scripts/tutorial.gd")
	for old in ["as the bend starts", "as you enter the bend"]:
		if old in said.to_lower():
			bad += 1
			printerr("hint still says to hook " + old)
	if c.gems == 0:
		bad += 1
		printerr("no gem picked up on the extras lap")
	printerr("TUTORIAL BAD: %d" % bad)
	quit(1 if bad > 0 else 0)
