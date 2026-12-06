extends SceneTree
# Track pieces of the late worlds: boost strips throw a car past its cruise speed only when
# it drives over them (on its own side in Reverse too), and the sand world races on tracks
# built round them. Towers never move: sliding towers were taken out (Guillaume, 2026-12-06:
# "It adds an element of luck in what should be a skill game"), so no track carries them and
# every tower stands still through a race.
const TrackData = preload("res://scripts/track.gd")
const Race = preload("res://scripts/race.gd")
const Defs = preload("res://scripts/track_defs.gd")
const Campaign = preload("res://scripts/campaign.gd")

var bad := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		printerr("FAIL: ", what)

func _def(name: String) -> Dictionary:
	for d in Defs.TRACKS:
		if d["name"] == name:
			return d
	return {}

# a lone car set down on the road at distance sv, lateral offset lat, driving at cruise speed
func _drive(tr: TrackData, sv: float, lat: float, secs: float) -> float:
	var race := Race.new(tr, "trial", 1)
	var c = race.cars[0]
	var q := tr.point_at(sv)
	c.pos = q["pos"] + TrackData.perp(q["dir"]) * lat
	c.h = q["dir"].angle()
	c.vel = q["dir"] * Race.MAX
	var nr := tr.nearest_raw(c.pos)
	c.seg = nr["i"]; c.seg_t = nr["t"]; c.s = tr.s_of(c.seg, c.seg_t); c.last_s = c.s
	var top := 0.0
	var t := 0.0
	while t < secs:
		race.update(1.0 / 60.0)
		race.events.clear()
		top = maxf(top, c.vel.length())
		t += 1.0 / 60.0
	return top

func _init() -> void:
	# boost strips
	for v in ["standard", "reverse"]:
		var tr := TrackData.new(_def("Slipstream"), v)
		check(tr.boosts.size() == 3, "Slipstream %s has its three strips" % v)
		for b in tr.boosts:
			var before: float = b["s"] - 150.0
			var on := _drive(tr, before, b["off"], 0.5)
			var off := _drive(TrackData.new(_def("Slipstream"), v), before, b["off"] + (-1.0 if b["off"] >= 0.0 else 1.0) * (b["w"] / 2.0 + 60.0), 0.5) if b["off"] != 0.0 else Race.MAX
			check(on > Race.MAX * (Race.BOOST_K - 0.05), "%s strip at %.0f throws the car up (%.0f)" % [v, b["s"], on])
			check(off < Race.MAX * 1.05, "%s strip at %.0f: beside it, no boost (%.0f)" % [v, b["s"], off])
	# a side strip is on the same side of the road both ways round (seen from above)
	var ts := TrackData.new(_def("Slipstream"), "standard")
	var trv := TrackData.new(_def("Slipstream"), "reverse")
	var side_pt := func(tr: TrackData, b: Dictionary) -> Vector2:
		var q := tr.point_at(b["s"] + b["len"] / 2.0)
		return q["pos"] + TrackData.perp(q["dir"]) * b["off"]
	var p0: Vector2 = side_pt.call(ts, ts.boosts[0])
	var best := INF
	for b in trv.boosts:
		best = minf(best, p0.distance_to(side_pt.call(trv, b)))
	check(best < 60.0, "Reverse keeps the strip where it was (%.0f apart)" % best)

	# no moving towers ("Remove moving towers" case): no track asks for one, and through a race
	# every tower stays where the track put it, on the tracks that used to carry them too
	for d in Defs.TRACKS:
		check(not d.has("sliders"), "%s has no sliding towers" % d["name"])
	for name in ["Shuttle", "Tramline"]:
		for v in ["standard", "reverse"]:
			var r := Race.new(TrackData.new(_def(name), v), "trial", 1)
			var at := []
			for a in r.track.anchors:
				at.append((a as TrackData.Anchor).pos)
			for i in 600:
				r.update(1.0 / 60.0)
			var moved := 0.0
			for k in at.size():
				moved = maxf(moved, (r.track.anchors[k] as TrackData.Anchor).pos.distance_to(at[k]))
			check(moved < 0.01, "%s %s: towers stand still through a race (moved %.1f)" % [name, v, moved])

	# the late worlds race on the new tracks
	var uses := {}
	for i in Campaign.count():
		var e := Campaign.event(i)
		var d: Dictionary = Defs.TRACKS[e["track"]]
		if d.has("boosts"):
			uses[e["chapter"]] = uses.get(e["chapter"], 0) + 1
	check(uses.get(0, 0) == 0 and uses.get(1, 0) == 0, "the first two worlds keep the plain tracks")
	check(uses.get(2, 0) >= 2, "the sand world brings in boost strips (%d events)" % uses.get(2, 0))
	var rock := {}
	for i in Campaign.count():
		var e := Campaign.event(i)
		if e["chapter"] == 3:
			rock[Defs.TRACKS[e["track"]]["name"]] = true
	check(rock.has("Shuttle") and rock.has("Tramline"), "the rock world still races Shuttle and Tramline, now with fixed towers")
	printerr("BAD: ", bad)
	quit(1 if bad else 0)
