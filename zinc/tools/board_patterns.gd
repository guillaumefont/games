extends SceneTree
## Boards laid out from patterns that real tables use, instead of searched for (Guillaume,
## 2026-12-10: "take inspiration from existing boards"). Each pattern places its shots where real
## designers put them, aims every mouth at the opposite flipper (cross-flipper shots), and the
## simulator only checks and fine-tunes. Writes <out>/<id>.json and <id>_dump.json for
## tools/board_plan.py:
##   godot --headless --path . --script tools/board_patterns.gd -- [out_dir]

const AIM_FROM_L := Vector2(19.0, 17.0)   # where a left-flipper shot leaves the flipper
const AIM_FROM_R := Vector2(29.0, 17.0)


static func aim(c: Vector2, from_left: bool) -> Vector2:
	return (c - (AIM_FROM_L if from_left else AIM_FROM_R)).normalized()


static func ramp(c: Vector2, from_left: bool, high: bool, half := 3.6) -> Dictionary:
	var d := aim(c, from_left)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var r := {"mouth": [c.x, c.y], "dir": [d.x, d.y], "half": half, "wire": true, "flipper": 0 if from_left else 1,
		"path": BoardGen.ramp_path(c, d, d.x < 0.0, high, rng)}
	if r.path.is_empty():
		push_error("ramp at %s has no ride" % c)
	return r


static func facing(c: Vector2, from_left: bool) -> Array:
	var n := -aim(c, from_left)
	return [n.x, n.y]


static func orbit(side: String) -> Dictionary:
	return {"side": side, "guide_x": 4.6 if side == "left" else Table.PLAY_W - 4.6, "y0": 48.0,
		"y1": 95.5 if side == "left" else 97.0}


static func cups(c: Vector2, sp := 9.6, rot := 0.0) -> Array:
	var out := []
	for k in 3:
		var a := rot + PI / 2.0 + k * TAU / 3.0
		var p := c + Vector2(cos(a), sin(a)) * sp / sqrt(3.0)
		out.append([p.x, p.y])
	return out


## The 90s fan: left orbit, left ramp, centre saucer, right ramp, right orbit, every ramp a
## cross shot that returns to the flipper on its far side; pops up top between the ramps.
static func fan() -> Dictionary:
	return {"name": "La Brasserie", "pattern": "fan",
		"orbits": [orbit("left"), orbit("right")],
		"ramps": [ramp(Vector2(14.0, 60.0), false, false), ramp(Vector2(34.0, 60.0), true, true)],
		"scoop": {"p": [24.0, 73.0], "kick": [0.0, -150.0]},
		"banks": [],
		"standups": [{"c": [18.0, 82.0], "n": facing(Vector2(18, 82), false), "w": 3.5},
			{"c": [30.0, 82.0], "n": facing(Vector2(30, 82), true), "w": 3.5}],
		"bumpers": cups(Vector2(24.0, 95.0)),
		"lanes": {"guides": [15.0, 21.0, 27.0, 33.0], "y0": 109.0, "y1": 116.0},
		"digital": [{"kind": "crates", "c": [24.0, 73.0], "half": 3.6, "trigger": "ramp+orbit+standup", "goal": 5}]}


## The 70s/80s side bank: a long drop bank down the left, one ramp on the right, a saucer on
## the right wall, a left orbit, pops in the middle under the top lanes.
static func side_bank() -> Dictionary:
	return {"name": "Le Tabac", "pattern": "side_bank",
		"orbits": [orbit("left")],
		"ramps": [ramp(Vector2(33.5, 61.0), true, false)],
		"scoop": {"p": [32.0, 82.0], "kick": [0.0, -150.0]},
		"banks": [{"c": [16.0, 63.0], "n": facing(Vector2(16, 63), false), "count": 4, "w": 2.7}],
		"standups": [{"c": [24.0, 74.0], "n": [0.0, -1.0], "w": 3.5}],
		"bumpers": cups(Vector2(22.0, 93.0), 10.0, 0.2),
		"lanes": {"guides": [12.0, 18.0, 24.0, 30.0], "y0": 109.0, "y1": 116.0},
		"digital": [{"kind": "crates", "c": [32.0, 82.0], "half": 3.6, "trigger": "bank", "goal": 1}]}


## Loop and stack: both orbits make one loop round the top, a left ramp, a drop bank on the
## right, pops tucked in the upper right where the right orbit lets out, a saucer upper left.
static func loop_stack() -> Dictionary:
	return {"name": "Le Comptoir", "pattern": "loop_stack",
		"orbits": [orbit("left"), orbit("right")],
		"ramps": [ramp(Vector2(15.0, 63.0), false, false)],
		"scoop": {"p": [16.0, 84.0], "kick": [10.0, -150.0]},
		"banks": [{"c": [33.0, 61.0], "n": facing(Vector2(33, 61), true), "count": 3, "w": 2.7}],
		"standups": [{"c": [24.0, 73.0], "n": [0.0, -1.0], "w": 3.5}],
		"bumpers": cups(Vector2(31.0, 93.0), 9.6, 0.3),
		"lanes": {"guides": [15.0, 21.0, 27.0, 33.0], "y0": 109.0, "y1": 116.0},
		"digital": [{"kind": "crates", "c": [16.0, 84.0], "half": 3.6, "trigger": "drop+orbit", "goal": 4}]}


## Le Grand Café: a fan of shot lines like a 90s table (Guillaume's reference photo, 2026-12-10:
## "when hitting one or two I want to be able to shoot multiple targets: the ramp, a loop that
## goes behind the ramp, a short loop to the bumper"). From left to right: left orbit, the loop
## up behind the left ramp, the left ramp, the loop's way back, the lane up to the cups, the right
## ramp, the right orbit. Upstairs, an upper flipper (evening only) has its own fan: the three top
## lanes and the arch. Three stages through the day change the board:
## morning, the right ramp is behind crates; noon, both ramps open; evening, the bar panel sinks,
## the upper flipper rises and the crates round the cellar saucer blow up. Two cellar shots pour
## a round for the house (TOURNÉE GÉNÉRALE) and the day starts again.
static func grand_cafe() -> Dictionary:
	var left := ramp(Vector2(15.0, 60.0), false, false, 3.2)
	var right := ramp(Vector2(34.0, 60.0), true, true, 3.2)
	var cr := func(r: Dictionary, side: float, along: float) -> Array:
		var c := Board.v2(r.mouth)
		var d := Board.v2(r.dir)
		var q: Vector2 = c + d * along + d.orthogonal() * side * float(r.half)
		return [q.x, q.y]
	# the ramps' mouth corners: -1 the left wall, +1 the right (orthogonal() points right of dir)
	var l_top_left: Array = cr.call(left, -1.0, Board.MOUTH_FRONT)
	var l_top_right: Array = cr.call(left, 1.0, Board.MOUTH_FRONT)
	var r_bot_left: Array = cr.call(right, -1.0, -Board.MOUTH_BACK)
	var r_apex: Array = cr.call(right, 0.0, Board.MOUTH_FRONT + 2.6)    # the roof's point behind the mouth
	var rc := Board.v2(right.mouth)
	var rd := Board.v2(right.dir)
	var rp := rd.orthogonal()
	var blk := []
	for q in [rc - rd * 2.2 - rp * 3.2, rc + rd * 5.0 - rp * 3.2, rc + rd * 7.5, rc + rd * 5.0 + rp * 3.2, rc - rd * 2.2 + rp * 3.2, rc - rd * 2.2 - rp * 3.2]:
		blk.append([q.x, q.y])
	var cellar := Vector2(36.5, 86.0)
	var dpts := []
	for q in Board.crates(cellar, 3.2):
		dpts.append([q.x, q.y])
	var arch := func(deg: float) -> Array:
		var p := Table.ARC_C + Vector2(cos(deg_to_rad(deg)), sin(deg_to_rad(deg))) * (Table.ARC_R - 0.35)
		return [p.x, p.y]
	return {"name": "Le Grand Café", "id": "le_grand_cafe", "pattern": "stages",
		"orbits": [orbit("left"), orbit("right")],
		"ramps": [left, right],
		"scoop": {"p": [cellar.x, cellar.y], "kick": [0.0, -150.0]},
		"banks": [],
		"standups": [],
		"bumpers": cups(Vector2(30.5, 97.5), 9.2),
		"lanes": {"guides": [14.0, 20.0, 26.0, 32.0], "y0": 109.0, "y1": 116.0},
		"loops": [
			# up beside the left orbit, round behind the left ramp, down beside the cups lane
			{"kind": "loop", "id": 0, "sensor": [[13.5, 85.6], [13.5, 88.8]],
				# inside the inner wall (round the left ramp's mouth) is closed off: no ball gets there
				"solid": [l_top_left, [9.4, 72.0], [10.8, 80.5], [13.5, 85.2], [16.4, 83.8], [18.8, 79.0], [19.4, 72.0], l_top_right],
				"walls": [
				[[5.3, 56.0], [5.3, 76.0], [6.6, 83.0], [10.0, 88.0], [13.5, 89.2], [17.0, 88.0], [21.6, 83.0], [23.6, 76.0], [23.6, 61.0]],
				[l_top_left, [9.4, 72.0], [10.8, 80.5], [13.5, 85.2], [16.4, 83.8], [18.8, 79.0], [19.4, 72.0], l_top_right],
				# a sloped cap over the loop's top, so nothing settles between it and the orbit
				[[4.7, 92.0], [15.0, 88.9]]]},
			# the short lane up into the cups, its right side a solid wedge down to the right ramp
			{"kind": "cuplane", "id": 0, "sensor": [[23.8, 76.0], [28.0, 76.0]], "walls": [
				[[28.2, 82.0], [28.2, 62.5], r_bot_left],
				[[28.2, 82.0], r_apex]]}],
		"arrows": [
			{"p": [2.4, 44.0], "deg": 92.0, "text": "TICKET"},
			{"p": [7.6, 50.0], "deg": 92.0, "text": "LE TOUR"},
			{"p": [left.mouth[0], 51.5], "deg": rad_to_deg(Board.v2(left.dir).angle()), "text": "NOISETTE"},
			{"p": [21.0, 54.0], "deg": 95.0, "text": "RETOUR"},
			{"p": [26.0, 54.0], "deg": 90.0, "text": "TASSES"},
			{"p": [right.mouth[0], 51.5], "deg": rad_to_deg(rd.angle()), "text": "ALLONGÉ"},
			{"p": [45.6, 44.0], "deg": 88.0, "text": "POURBOIRE"},
			{"p": [17.0, 103.0], "deg": 72.0, "text": ""},
			{"p": [19.2, 101.6], "deg": 52.0, "text": ""},
			{"p": [20.8, 99.8], "deg": 36.0, "text": ""}],
		"stages": [
			{"name": "LE MATIN", "sub": "OPEN THE TERRACE", "what": "loop+orbit+cuplane", "goal": 5},
			{"name": "LE MIDI", "sub": "BOTH RAMPS OPEN", "what": "ramp", "goal": 4},
			{"name": "LE SOIR", "sub": "THE CELLAR IS OPEN", "what": "scoop", "goal": 2}],
		"walls": [
			# morning: crates filling the right ramp's mouth (pointed on top: nothing rests in it)
			{"pts": blk, "stage": [1, 1], "style": "crates"},
			# morning and noon: the bar panel over the upper flipper, and crates round the cellar
			{"pts": [[8.6, 96.4], [8.6, 102.5], [13.5, 100.2], [16.4, 96.0], [8.6, 96.4]], "stage": [1, 2], "style": "panel"},
			{"pts": dpts, "stage": [1, 2], "style": "crates"},
			# evening: a guide down the left wall onto the upper flipper
			{"pts": [[6.0, 105.6], [9.2, 100.6]], "stage": [3, 3], "style": "wall"}],
		"upper": {"pivot": [10.5, 98.8], "right": false, "len": 5.8, "rest": -40.0, "up": 30.0, "stage": [3, 3]},
		"toggles": [
			# over the top: each left-ramp shot swings it across the arch, dropping orbit and launch
			# balls into the lanes instead of round to the left side
			{"pivot": arch.call(60.0), "len": 5.0, "a": -30.0, "b": 215.0, "on": "ramp:0"},
			# at the top of the cups lane: each loop swings it, sending the lane's ball off left
			# into the cups or right towards the cellar
			{"pivot": [27.8, 84.0], "len": 3.6, "a": 120.0, "b": 60.0, "on": "loop"}],
		"digital": []}


## Le Boulevard (Guillaume, 2026-12-10, after a photo of a dense 90s table: "what you are designing
## is far inferior"): an original café board with that kind of table's shot structure, dense and
## intricate. From left to right: left orbit, left wireform ramp, the centre lane up to a scoop,
## the short lane up into the cup nest at the top right, right wireform ramp, right orbit; a
## target splits the two centre lanes. The ramps cross over the upper field. An upper flipper on
## the left wall, fed by the left orbit's guide, has its own fan: the top lanes, a drop bank, the
## nest. Two stages: morning, crates close the right ramp and the scoop lane; evening, all open,
## three scoops pour the round (TOURNÉE GÉNÉRALE) and morning comes back.
static func boulevard() -> Dictionary:
	var left := ramp(Vector2(13.9, 60.0), false, false, 3.4)
	var right := ramp(Vector2(34.0, 60.0), true, true, 3.4)
	var rc := Board.v2(right.mouth)
	var rd := Board.v2(right.dir)
	var rp := rd.orthogonal()
	var blk := []
	for q in [rc - rd * 2.2 - rp * 3.4, rc + rd * 5.0 - rp * 3.4, rc + rd * 7.5, rc + rd * 5.0 + rp * 3.4, rc - rd * 2.2 + rp * 3.4, rc - rd * 2.2 - rp * 3.4]:
		blk.append([q.x, q.y])
	var arch := func(deg: float) -> Array:
		var p := Table.ARC_C + Vector2(cos(deg_to_rad(deg)), sin(deg_to_rad(deg))) * (Table.ARC_R - 0.35)
		return [p.x, p.y]
	var ld := rad_to_deg(Board.v2(left.dir).angle())
	var rdd := rad_to_deg(rd.angle())
	return {"name": "Le Boulevard", "id": "le_boulevard", "pattern": "stages",
		"orbits": [orbit("left"), orbit("right")],
		"ramps": [left, right],
		"scoop": {"p": [21.6, 74.0], "kick": [0.0, -150.0], "fixed": true},
		"banks": [{"c": [11.5, 102.5], "n": [-0.42, -0.91], "count": 3, "w": 2.7}],
		# a pair of glasses on each side wall
		"standups": [
			{"c": [7.6, 69.5], "n": [1.0, 0.0], "w": 2.6}, {"c": [7.6, 74.0], "n": [1.0, 0.0], "w": 2.6},
			{"c": [40.4, 69.5], "n": [-1.0, 0.0], "w": 2.6}, {"c": [40.4, 74.0], "n": [-1.0, 0.0], "w": 2.6}],
		"bumpers": cups(Vector2(33.0, 95.0), 9.0),
		"lanes": {"guides": [14.0, 20.0, 26.0, 32.0], "y0": 109.0, "y1": 116.0},
		"loops": [
			# the nest lane: up past the scoop, between its wall and this guide, then out to the right into the cups
			{"kind": "cuplane", "id": 0, "sensor": [[24.4, 70.0], [28.0, 70.0]], "walls": [
				[[28.0, 64.0], [28.9, 68.0], [28.9, 74.0], [33.2, 85.0]]]}],
		"walls": [
			# the nest lane's left wall, and the open scoop against it under a pointed cap
			{"pts": [[24.0, 62.0], [24.0, 84.0]], "stage": [1, 99], "style": "wall"},
			{"pts": [[19.2, 75.4], [20.6, 77.2], [24.0, 77.2], [24.0, 80.5], [19.2, 75.4]], "stage": [1, 99], "style": "wall"},
			# sloped caps over the glasses on the side walls (no pocket against the orbit guides)
			{"pts": [[4.95, 78.2], [7.6, 75.4]], "stage": [1, 99], "style": "wall"},
			{"pts": [[43.05, 78.2], [40.4, 75.4]], "stage": [1, 99], "style": "wall"},
			# morning: crates fill the right ramp's mouth and cover the scoop
			{"pts": blk, "stage": [1, 1], "style": "crates"},
			{"pts": [[19.5, 71.5], [19.5, 75.2], [20.7, 76.8], [23.6, 76.8], [23.6, 71.5], [21.6, 70.0], [19.5, 71.5]], "stage": [1, 1], "style": "crates"}],
		"upper": {"pivot": [6.3, 83.5], "right": false, "len": 5.8, "rest": -35.0, "up": 30.0, "stage": [1, 99]},
		"stages": [
			{"name": "LE MATIN", "sub": "OPEN THE BOULEVARD", "what": "ramp+orbit+drop", "goal": 5},
			{"name": "LE SOIR", "sub": "THE SCOOP IS OPEN", "what": "scoop", "goal": 3}],
		"toggles": [
			{"pivot": arch.call(60.0), "len": 5.0, "a": -30.0, "b": 215.0, "on": "ramp:0"},
			{"pivot": arch.call(120.0), "len": 5.0, "a": 30.0, "b": -60.0, "on": "ramp:1"}],
		"arrows": [
			{"p": [2.4, 44.0], "deg": 92.0, "text": "TICKET"},
			{"p": [left.mouth[0] + 1.0, 50.0], "deg": ld, "text": "NOISETTE"},
			{"p": [22.2, 54.0], "deg": 90.0, "text": "LE COMPTOIR"},
			{"p": [26.2, 54.0], "deg": 80.0, "text": ""},
			{"p": [right.mouth[0] - 1.0, 50.0], "deg": rdd, "text": "ALLONGÉ"},
			{"p": [45.6, 44.0], "deg": 88.0, "text": "POURBOIRE"},
			{"p": [11.5, 90.0], "deg": 72.0, "text": ""},
			{"p": [13.0, 88.0], "deg": 52.0, "text": ""},
			{"p": [14.0, 85.7], "deg": 34.0, "text": ""}],
		"digital": []}


## La Mezzanine (Guillaume, 2026-12-10: "now with that knowledge can you design an original
## intricate design?"). Two levels, after the expired two-level playfield patent (US 4,606,545):
## the café's mezzanine stands over the top left of the table with its own pair of flippers,
## three bottles and a balcony lane that runs round its top (a mini orbit). The stairs (the left
## ramp, shot from the right flipper) climb onto it; a ball past its flippers goes down the stairs
## and comes out of the scoop. Down below, a 90s fan: left orbit, the stairs, a drop bank under the
## mezzanine, the scoop, the lane into the pops, the right ramp that crosses over the mezzanine to
## the left inlane, the right orbit, two glasses on the right wall. Both orbits and the launch
## feed the pops (a gate on the arch). Stages: crates block the stairs until the drops are
## cleared; then the mezzanine is open; then the grand service at the scoop.
static func mezzanine() -> Dictionary:
	var sa := aim(Vector2(13.0, 62.0), false)
	var stairs := {"name": "L'ESCALIER", "mouth": [13.0, 62.0], "dir": [sa.x, sa.y], "half": 3.4, "wire": true, "flipper": 1}
	stairs.path = [[13.0, 62.0, 0.0], [10.65, 68.6, 0.5], [8.6, 74.5, 2.0], [7.0, 80.0, 3.6], [6.4, 84.0, 4.9],
		[6.5, 88.0, 5.3], [6.9, 92.5, 5.2], [7.3, 96.5, 5.0]]
	stairs.to_deck = true
	var right := ramp(Vector2(34.0, 60.0), true, true, 3.4)
	right.name = "LE ZINC"
	var sc := Board.v2(stairs.mouth)
	var sd := Board.v2(stairs.dir)
	var sp := sd.orthogonal()
	var blk := []
	for q in [sc - sd * 2.2 - sp * 3.4, sc + sd * 5.0 - sp * 3.4, sc + sd * 7.5, sc + sd * 5.0 + sp * 3.4, sc - sd * 2.2 + sp * 3.4, sc - sd * 2.2 - sp * 3.4]:
		blk.append([q.x, q.y])
	var bottle := func(x: float) -> Dictionary:
		return {"c": [x, 106.5], "n": [0.0, -1.0], "w": 2.4}
	var sdeg := rad_to_deg(sd.angle())
	var rdeg := rad_to_deg(Board.v2(right.dir).angle())
	return {"name": "La Mezzanine", "id": "la_mezzanine", "pattern": "stages",
		"orbits": [{"side": "left", "guide_x": 4.6, "y0": 48.0, "y1": 95.5, "gate": false, "name": "LE TOUR"},
			{"side": "right", "guide_x": Table.PLAY_W - 4.6, "y0": 48.0, "y1": 97.0, "name": "LA RUE"}],
		"ramps": [stairs, right],
		"arch_gate": [[30.46, 127.3], [28.6, 115.4]],
		"scoop": {"p": [24.2, 73.0], "kick": [0.0, -150.0], "fixed": true},
		"banks": [{"c": [14.6, 80.8], "n": [0.0, -1.0], "count": 3, "w": 2.6}],
		"standups": [{"c": [40.4, 69.5], "n": [-1.0, 0.0], "w": 2.6}, {"c": [40.4, 74.0], "n": [-1.0, 0.0], "w": 2.6}],
		"bumpers": [[38.8, 105.0], [33.4, 98.0], [39.0, 91.0]],
		"deck": {
			"z": 5.0,
			"poly": [[5.0, 92.0], [10.0, 86.0], [14.9, 84.0], [19.6, 84.0], [24.5, 86.0], [29.5, 92.0], [29.5, 113.5], [27.5, 117.2], [21.0, 118.2], [15.0, 115.8], [10.0, 111.0], [6.6, 104.5], [5.0, 99.0]],
			"walls": [
				# its rail all round but the gap between its flippers (the stairs down)
				[[14.9, 84.0], [10.0, 86.0], [5.0, 92.0], [5.0, 99.0], [6.6, 104.5], [10.0, 111.0], [15.0, 115.8], [21.0, 118.2], [27.5, 117.2], [29.5, 113.5], [29.5, 92.0], [24.5, 86.0], [19.6, 84.0]],
				# the lanes up each side to the balcony
				[[9.8, 95.0], [9.8, 103.0]], [[24.8, 95.0], [24.8, 105.0]],
				# inlane slopes onto the flippers
				[[5.0, 93.0], [9.9, 89.3]], [[29.5, 93.0], [24.6, 89.3]]],
			"solid": [[[5.0, 92.0], [5.0, 93.0], [9.9, 89.3], [10.6, 88.0], [10.0, 86.0]],
				[[29.5, 92.0], [29.5, 93.0], [24.6, 89.3], [23.9, 88.0], [24.5, 86.0]]],
			"flippers": [{"pivot": [10.6, 88.0], "right": false, "len": 4.8, "rest": -30.0, "up": 30.0},
				{"pivot": [23.9, 88.0], "right": true, "len": 4.8, "rest": -30.0, "up": 30.0}],
			"bottles": [bottle.call(14.85), bottle.call(17.25), bottle.call(19.65)],
			"sensors": [{"a": [25.2, 100.0], "b": [29.1, 100.0], "kind": "deckloop", "id": 0}],
			"labels": [{"text": "LA MEZZANINE", "p": [17.25, 96.5], "size": 1.0}, {"text": "LE BALCON", "p": [27.2, 98.0], "size": 0.6, "deg": 90.0}],
			"drain": "scoop"},
		"walls": [
			# the scoop's backstop: a ball past it comes back down into it
			{"pts": [[21.8, 74.6], [23.0, 76.3], [25.4, 76.3], [26.6, 74.6], [24.2, 79.2], [21.8, 74.6]], "stage": [1, 99], "style": "wall"},
			# a sloped cap over the glasses
			{"pts": [[43.05, 78.2], [40.4, 75.4]], "stage": [1, 99], "style": "wall"},
			# the morning: crates stacked on the stairs
			{"pts": blk, "stage": [1, 1], "style": "crates"}],
		"stages": [
			{"name": "LE COMPTOIR", "sub": "CLEAR THE DROPS", "what": "drop", "goal": 3},
			{"name": "LA MEZZANINE", "sub": "UP THE STAIRS", "what": "bottle+deckloop+deck", "goal": 12},
			{"name": "LE GRAND SERVICE", "sub": "SHOOT THE SCOOP", "what": "scoop", "goal": 2}],
		"arrows": [
			{"p": [2.4, 44.0], "deg": 92.0, "text": ""},
			{"p": [sc.x + 1.4, 52.0], "deg": sdeg, "text": ""},
			{"p": [15.4, 56.0], "deg": 97.0, "text": "CROISSANTS"},
			{"p": [23.6, 56.0], "deg": 90.0, "text": "LA CAISSE"},
			{"p": [28.0, 58.0], "deg": 70.0, "text": "LES TASSES"},
			{"p": [right.mouth[0] - 1.0, 50.0], "deg": rdeg, "text": ""},
			{"p": [45.6, 44.0], "deg": 88.0, "text": ""}],
		"digital": []}


## Every state a multi-stage board can be in: each stage, with the flaps all at a and all at b.
static func states(spec: Dictionary) -> Array:
	var out := []
	for s in range(1, spec.get("stages", []).size() + 1):
		for side in ["a", "b"]:
			var v: Dictionary = spec.duplicate(true)
			v.start_stage = s
			for tg in v.get("toggles", []):
				tg.start = side
			out.append(v)
	return out


## The spec with its crates blown away: the shots behind them are measured open.
static func opened(spec: Dictionary) -> Dictionary:
	var o := spec.duplicate(true)
	o.digital = o.digital.filter(func(d): return d.kind != "crates")
	if o.has("stages"):
		o.start_stage = o.stages.size()     # a multi-stage board measured in its last, most open stage
	return o


## Fine-tuning in the simulator: turns each ramp mouth a few degrees, and moves the saucer a
## little, to bring each shot's window (real ms, from its own flipper) near TARGET_MS: hard
## enough to miss, makeable (Guillaume: "make it more of a challenge").
const TARGET_MS := 14.0


static func _window(spec: Dictionary, shot: String, fi: int) -> float:
	var sw := BoardGen.sweep(opened(spec))
	var total := 0.0
	for k in sw.shots:
		var sh: Dictionary = sw.shots[k]
		if sh.shot == shot and sh.flipper == fi:
			total += sh.total
	return total


static func tune(spec: Dictionary) -> void:
	for i in spec.ramps.size():
		if "saucer" in OS.get_cmdline_user_args():
			break
		var r: Dictionary = spec.ramps[i]
		var c := Board.v2(r.mouth)
		var d0 := Board.v2(r.dir)
		var best := [INF, r.duplicate(true)]
		for deg in [0.0, -4.0, 4.0, -8.0, 8.0]:
			var d := d0.rotated(deg_to_rad(deg))
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			var path := BoardGen.ramp_path(c, d, d.x < 0.0, i == 1, rng)
			if path.is_empty():
				continue
			spec.ramps[i] = r.duplicate(true)
			spec.ramps[i].dir = [d.x, d.y]
			spec.ramps[i].path = path
			var w := _window(spec, "ramp:%d" % i, r.flipper)
			print("    ramp %d turned %+.0f deg: %.0f ms" % [i, deg, w])
			if absf(w - TARGET_MS) < best[0]:
				best = [absf(w - TARGET_MS), spec.ramps[i].duplicate(true)]
		spec.ramps[i] = best[1]
	if spec.has("scoop") and not spec.scoop.get("fixed", false):
		var p0 := Board.v2(spec.scoop.p)
		var best := [INF, p0]
		for off in [Vector2.ZERO, Vector2(-3, 0), Vector2(3, 0), Vector2(-3, -3), Vector2(3, -3), Vector2(0, 3)]:
			spec.scoop.p = [p0.x + off.x, p0.y + off.y]
			var w := maxf(_window(spec, "scoop:0", 0), _window(spec, "scoop:0", 1))
			print("    saucer moved %s: %.0f ms" % [off, w])
			if absf(w - TARGET_MS) < best[0]:
				best = [absf(w - TARGET_MS), p0 + off]
		spec.scoop.p = [best[1].x, best[1].y]
		for st in spec.standups:     # standups beside the saucer move with it
			if Board.v2(st.c).distance_to(p0) < 10.0:
				st.c = [st.c[0] + best[1].x - p0.x, st.c[1] + best[1].y - p0.y]
		for d in spec.digital:
			if d.kind == "crates":
				d.c = spec.scoop.p.duplicate()


## The simulator's say: each shot's window and tier, the doc's gates, bot games.
static func check(spec: Dictionary) -> Dictionary:
	if spec.has("scoop"):
		var ej := BoardGen.scoop_eject(opened(spec))
		spec.scoop.kick = [ej[0].x, ej[0].y]
		print("  saucer eject %s, %.0f%% to a flipper" % [ej[0], ej[1] * 100.0])
	var o := opened(spec)
	var sw := BoardGen.sweep(o)
	var m := BoardGen.metrics(o, sw, BoardGen.markov(o, sw))
	for sh in m.shots:
		print("  %-10s from %s  %4.0f ms  %s" % [sh.shot, "LR"[sh.flipper], sh.total, sh.tier])
	print("  F %.2f, ball time %.0f s" % [m.fitness, m.metrics.ball_time[0]])
	print("  launch %.2f, rest points %d" % [BoardGen.launch_rate(spec), BoardGen.rest_points(spec, 4.0).size()])
	for v in states(spec):
		var rp := BoardGen.rest_points(v, 4.0)
		if not rp.is_empty():
			print("  stage %d flaps %s: rest points %s" % [v.start_stage, v.toggles[0].start if v.has("toggles") else "-", rp])
	var games := BoardGen.bot_games(spec, 3)
	print("  bot games end %s, %.0f s a ball" % [games[0], games[1]])
	return sw


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/pat"
	DirAccess.make_dir_recursive_absolute(out)
	for spec in [fan(), side_bank(), loop_stack(), grand_cafe(), boulevard(), mezzanine()]:
		var id: String = spec.get("id", spec.name.to_snake_case())
		if args.size() > 2 and not id in args.slice(2):
			continue
		spec.id = id
		var sw := {}
		if "tune" in args:
			tune(spec)
		if "check" in args or "tune" in args:
			sw = check(spec)     # also sets the saucer's kick
		var f := FileAccess.open(out + "/%s.json" % id, FileAccess.WRITE)
		f.store_string(JSON.stringify(spec, "\t"))
		f.close()
		f = FileAccess.open(out + "/%s_dump.json" % id, FileAccess.WRITE)
		f.store_string(JSON.stringify(BoardGen.dump(spec, sw)))
		f.close()
		print("wrote ", id)
	quit()
