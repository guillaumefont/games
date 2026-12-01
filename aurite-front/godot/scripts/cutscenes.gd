extends RefCounted
## In-engine cutscenes, as data. CutscenePlayer (cutscene.gd) plays them; main.gd sets the world up.
##
## A scene borrows a mission's map ("camp", "map": mission index). With "bare" it brings its own cast instead of
## the mission's units; without it the mission is set up as in play (posts, heroes, goal marks), which suits a
## mission intro. Map positions are tiles, like campaign.gd.
##
##   cast:  [{"id", "team", "u": [[type, n]], "at": [x, y]}  or  {"id", "team", "b": [types], "at"}]  ("go": [x, y] sets off at once)
##          or {"id", "tag": name}: the living units and buildings of the battle with that mission tag (act-break scenes)
##   "live": true plays the scene over the battle being fought (main.play_scene, asked by a mission trigger's
##          {"scene": id}): no new map, the cast comes from tags, the camera returns where it was afterwards.
##   shots: {"d": seconds, "cam": [x, y, dist, yaw°, pitch°], "to": [... end of the move], "follow": cast id,
##           "say": [who, line], "title": [eyebrow, title, line], "place": "where · when", "do": [action, ...]}
##   yaw 0 looks north from the south; 90 looks west from the east. A shot without "cam" starts where the last one ended.
##   actions (each may have "t", seconds into the shot): {"move": id, "to": [x, y]}, {"spawn": cast entry},
##           {"boom": [x, y], "s": size}, {"sfx": name}
## Keep lines short (one line on a phone, about 60 characters) and few: the player reads them in the letterbox.

const WHO := {"vey": "Kestrel Vey", "dace": "Marshal Dace", "harrow": "Ilse Harrow", "cantor": "The Cantor"}

static var _all := {}

static func all() -> Dictionary:
	if _all.is_empty(): _all = _scenes()
	return _all

static func has(id: String) -> bool:
	return all().has(id)

static func scene(id: String) -> Dictionary:
	return all()[id]

## The opening of a campaign plays before its first mission; "<camp>_<n>" is the intro of mission n.
static func opening_of(camp: String) -> String:
	return camp + "_open"

## A shot's length: its "d", or for a narrated shot ("voice": story line key) its line plus a pause ("pause", 0.6 s).
static func shot_len(sh: Dictionary) -> float:
	if not sh.has("voice"): return float(sh.d)
	var lp: Dictionary = preload("res://scripts/story_data.gd").LIPS.get(sh.voice, {})
	return maxf(float(sh.get("d", 0.0)), float(lp.get("len", 2.0)) + float(sh.get("pause", 0.6)))

## An opening and the reels that follow it ("<id>2", "<id>3" ...), in order.
static func chain(id: String) -> Array:
	var out: Array = [id] if has(id) else []
	var k := 2
	while has(id + str(k)): out.append(id + str(k)); k += 1
	return out

static func intro_of(camp: String, idx: int) -> String:
	return "%s_%d" % [camp, idx + 1]

static func _scenes() -> Dictionary:
	return {
		# ---------------- Campaign II opening: the Vanguard lands, Vey sets off to light the fire (rewritten in phase 7)
		"ashen_open": {"camp": "ashen", "map": 0, "bare": true,
			"cast": [
				{"id": "van", "team": 1, "u": [["tank", 2], ["rifle", 4], ["buggy", 2]], "at": [58, 40], "go": [39, 40]},
				{"id": "van2", "team": 1, "u": [["rifle", 3], ["lancer", 2], ["buggy", 1]], "at": [58, 21], "go": [40, 22]},
				{"id": "town", "team": 0, "b": ["refinery", "power", "barracks", "power"], "at": [15, 43]},
				{"id": "vey", "team": 0, "u": [["vey", 1]], "at": [10, 53]},
				{"id": "cell", "team": 0, "u": [["rifle", 4], ["pyro", 2], ["medic", 1]], "at": [9, 55]}],
			"shots": [
				{"d": 7.0, "cam": [34, 32, 24, -20, 56], "to": [38, 32, 20, 5, 50],
				 "title": ["Campaign II  ·  The Ashen Pact", "Embers of the Pact", ""], "place": "The Sable valley · dawn"},
				{"d": 7.0, "follow": "van", "cam": [0, 0, 13, 100, 32], "to": [0, 0, 11, 80, 30],
				 "say": ["vey", "They came at first light. Barges on the Sable."]},
				{"d": 6.5, "cam": [17, 46, 15, -30, 36], "to": [16, 45, 13, -10, 34],
				 "say": ["vey", "The foundry towns still sleep. No one has lit the fire."]},
				{"d": 6.5, "cam": [10, 53, 8, -45, 40], "to": [10, 52, 7, -30, 36],
				 "say": ["vey", "So we will. Cell, on me. Up Hollin's Rise."],
				 "do": [{"t": 3.0, "move": "vey", "to": [24, 31]}, {"t": 3.2, "move": "cell", "to": [23, 33]}]},
				{"d": 6.0, "follow": "cell", "cam": [0, 0, 12, -60, 38], "to": [0, 0, 13, -40, 40],
				 "say": ["vey", "One fire on the Rise, and the whole valley wakes."]},
				{"d": 6.5, "cam": [30, 28, 20, -40, 44], "to": [32, 28, 26, -20, 56],
				 "title": ["Embers of the Pact", "The Pact rises", ""]},
			]},

		# ---------------- Campaign II, mission 1 intro: Smoke on the River
		"ashen_1": {"camp": "ashen", "map": 0,
			"shots": [
				{"d": 5.0, "cam": [9, 52, 9, -45, 40], "to": [9, 52, 8, -30, 36], "place": "Hollin's Rise · dawn",
				 "say": ["vey", "The old signal tower is up on the Rise."]},
				{"d": 6.0, "cam": [17, 44, 15, -15, 36], "to": [24, 34, 15, -25, 36],
				 "say": ["vey", "Vanguard pickets on the slope. Clear them as we go."]},
				{"d": 5.5, "cam": [33, 19, 12, -20, 40], "to": [33, 20, 15, 0, 44],
				 "say": ["vey", "Light the fire, then hold until the militia comes."]},
				{"d": 2.5, "cam": [33, 20, 15, 0, 44], "to": [9, 53, 19, 0, 54]},
			]},

		# ---------------- Campaign III opening (III-1 First Song): the crater at night, something moves at the seam
		"choir_open": {"camp": "choir", "map": 0, "bare": true,
			"cast": [
				{"id": "smoke", "team": 1, "b": ["power"], "at": [40, 25]},
				{"id": "post", "team": 1, "b": ["uplink", "turret"], "at": [53, 10]},
				{"id": "guard", "team": 1, "u": [["rifle", 3]], "at": [44, 24]},   # out of reach of the seam: no fight in the opening
				{"id": "seam", "team": 0, "u": [["thrall", 6]], "at": [33, 38]},
				{"id": "cantor", "team": 0, "u": [["cantor", 1]], "at": [31, 39]}],
			"shots": [
				{"d": 7.0, "cam": [32, 36, 34, 0, 52], "to": [32, 36, 28, 15, 46],
				 "title": ["Campaign III  ·  The Hollow Song", "The Hollow Song", ""], "place": "The Redrock crater · the night of the blast",
				 "do": [{"t": 1.0, "boom": [40, 22], "s": 1.4}, {"t": 2.4, "boom": [26, 26], "s": 1.0}, {"t": 0.5, "sfx": "bigboom"}]},
				{"d": 6.5, "cam": [33, 38, 9, 20, 28], "to": [32, 38, 7, -10, 26],
				 "say": ["cantor", "We heard the charges again. This time the roof opened."]},
				{"d": 6.0, "follow": "cantor", "cam": [0, 0, 8, 160, 30], "to": [0, 0, 10, 190, 32],
				 "say": ["cantor", "We are few. We are hungry."],
				 "do": [{"t": 2.0, "move": "seam", "to": [32, 32]}, {"t": 2.2, "move": "cantor", "to": [32, 31]}]},
				{"d": 6.5, "cam": [50, 14, 12, 135, 42], "to": [51, 13, 10, 150, 40],
				 "say": ["cantor", "Up there. The ones who lit the fire."]},
				{"d": 6.5, "cam": [32, 36, 22, 0, 48], "to": [32, 34, 30, 10, 62],
				 "title": ["The Hollow Song", "Something is singing", ""]},
			]},

		# ---------------- Campaign I opening: the prologue, a Directorate newsreel in three reels (believable cutscenes,
		# 2026-12-01: the first scene must say where we are, what aurite is, who the Pact are and who the player is).
		# The narration is story line I-0 (aurite-front/story/c1.md); each "voice" shot lasts as long as its line.
		"vanguard_open": {"camp": "vanguard", "map": 3, "bare": true, "reel": true, "sting": "newsreel_open",
			"cast": [
				{"id": "col", "team": 0, "u": [["tank", 3], ["buggy", 2], ["rifle", 4]], "at": [10, 18], "go": [30, 22]},
				{"id": "drills", "team": 0, "b": ["drill"], "at": [18, 16]}],
			"shots": [
				{"d": 2.8, "cam": [32, 34, 24, 200, 58], "card": ["", "Directorate Information Service", ""]},
				{"voice": "i_0_r01", "pause": 0.4, "card": ["", "Directorate Information Service", "presents"]},
				{"voice": "i_0_r02", "cam": [32, 34, 24, 200, 58], "to": [31, 30, 20, 170, 52],
				 "title": ["", "The Sable Concession", ""]},
				{"voice": "i_0_r03", "cam": [24, 31, 10, 195, 32], "to": [24, 29, 7.5, 160, 30]},
				{"voice": "i_0_r04", "follow": "col", "cam": [0, 0, 12, 235, 32], "to": [0, 0, 10, 255, 30]},
				{"voice": "i_0_r05", "pause": 1.2, "cam": [9, 44, 10, 290, 32], "to": [9, 42, 14, 305, 36]}]},
		"vanguard_open2": {"camp": "vanguard", "map": 2, "bare": true, "reel": true,
			"cast": [
				{"id": "town", "team": 1, "b": ["hq", "muster", "workshop", "hearth"], "at": [28, 10]},
				{"id": "furn", "team": 1, "b": ["kiln", "kiln", "kiln", "smelter"], "at": [70, 14]},
				{"id": "guns", "team": 1, "b": ["pylon", "turret", "pylon"], "at": [32, 24]},
				{"id": "march", "team": 1, "u": [["militia", 4], ["pyro", 2], ["scorpion", 1]], "at": [18, 18], "go": [34, 21]}],
			"shots": [
				{"voice": "i_0_r06", "cam": [36, 28, 20, 350, 50], "to": [34, 25, 17, 10, 46], "place": "Kettleford · the foundry towns"},
				{"voice": "i_0_r07", "follow": "march", "cam": [0, 0, 10, 200, 32], "to": [0, 0, 9, 225, 30]},
				{"voice": "i_0_r08", "pause": 1.2, "cam": [70, 22, 13, 100, 34], "to": [67, 20, 10, 120, 32]}]},
		# the fleet lies in the strait on map 7: the coast maps' seas run off the edge of the map, which must never show
		"vanguard_open3": {"camp": "vanguard", "map": 7, "bare": true, "reel": true,
			"cast": [
				{"id": "fleet", "team": 0, "u": [["hydrofoil", 3]], "at": [62, 57]}],
			"shots": [
				{"voice": "i_0_r09", "cam": [62, 56, 14, 100, 36], "to": [62, 56, 12, 80, 32], "place": "Off the south coast · night"},
				{"voice": "i_0_r10", "cam": [62, 57, 6, 110, 30], "to": [62, 57, 5, 90, 27]},
				{"voice": "i_0_r11", "pause": 1.4, "cam": [62, 57, 3.6, 75, 26], "to": [62, 57, 2.8, 70, 24]},
				{"d": 4.5, "card": ["Campaign I  ·  The Vanguard", "Iron Tide", "Lawful administration returns"]}]},
	}

## Puts the scene's cast on the map; returns {cast id: [Ent]}.
static func setup(S: Sim, sc: Dictionary) -> Dictionary:
	var cast := {}
	for c in sc.get("cast", []): spawn(S, cast, c)
	return cast

static func spawn(S: Sim, cast: Dictionary, c: Dictionary) -> void:
	var got: Array = cast.get(c.id, [])
	if c.has("tag"):
		got.append_array(S.ents.filter(func(e): return e.alive and e.tag == c.tag))
	for t in c.get("b", []):
		var b := S.place_near(c.team, t, c.at[0], c.at[1])
		if b != null:
			b.born = -9.0; got.append(b)
	if c.has("u") and c.has("at"): got.append_array(S.squad(c.team, c.u, c.at[0], c.at[1]))
	cast[c.id] = got
	if c.has("go"): act(S, cast, {"move": c.id, "to": c.go})

## Runs one timeline action on the sim. Sounds go through the host.
static func act(S: Sim, cast: Dictionary, a: Dictionary) -> void:
	if a.has("move"):
		var us: Array = cast.get(a.move, []).filter(func(e): return e.alive and e.kind == "u")
		S.group_move(us, a.to[0] * S.T + 16, a.to[1] * S.T + 16, "move")
	if a.has("spawn"): spawn(S, cast, a.spawn)
	if a.has("boom"): S.explode(a.boom[0] * S.T + 16, a.boom[1] * S.T + 16, a.get("s", 1.0))
	if a.has("sfx"): S.host.sfx(a.sfx)

## Middle of a cast group's living members, in world units, or null.
static func centre(cast: Dictionary, id: String):
	var n := 0; var p := Vector2()
	for e in cast.get(id, []):
		if e.alive: p += Vector2(e.x, e.y); n += 1
	return p / n if n else null
