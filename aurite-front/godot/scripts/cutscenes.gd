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
				{"d": 7.0, "cam": [36, 30, 36, -20, 38], "to": [42, 34, 32, 5, 34],
				 "title": ["Campaign II  ·  The Ashen Pact", "Embers of the Pact", ""], "place": "The Sable valley · dawn"},
				{"d": 7.0, "follow": "van", "cam": [0, 0, 13, 115, 22], "to": [0, 0, 11, 85, 18],
				 "say": ["vey", "They came at first light. Barges on the Sable."]},
				{"d": 6.5, "cam": [17, 46, 15, 35, 30], "to": [14, 45, 13, -5, 26],
				 "say": ["vey", "The foundry towns still sleep. No one has lit the fire."]},
				{"d": 6.5, "cam": [10, 54, 8, 25, 20], "to": [10, 53, 7, -10, 17],
				 "say": ["vey", "So we will. Cell, on me. Up Hollin's Rise."],
				 "do": [{"t": 3.0, "move": "vey", "to": [24, 31]}, {"t": 3.2, "move": "cell", "to": [23, 33]}]},
				{"d": 6.0, "follow": "cell", "cam": [0, 0, 12, -150, 26], "to": [0, 0, 13, -170, 30],
				 "say": ["vey", "One fire on the Rise, and the whole valley wakes."]},
				{"d": 6.5, "cam": [30, 28, 20, -40, 30], "to": [32, 26, 34, -20, 44],
				 "title": ["Embers of the Pact", "The Pact rises", ""]},
			]},

		# ---------------- Campaign II, mission 1 intro: Smoke on the River
		"ashen_1": {"camp": "ashen", "map": 0,
			"shots": [
				{"d": 5.0, "cam": [9, 53, 9, 20, 22], "to": [9, 53, 8, -10, 20], "place": "Hollin's Rise · dawn",
				 "say": ["vey", "The old signal tower is up on the Rise."]},
				{"d": 6.0, "cam": [17, 44, 15, -15, 32], "to": [24, 34, 15, -25, 32],
				 "say": ["vey", "Vanguard pickets on the slope. Clear them as we go."]},
				{"d": 5.5, "cam": [33, 19, 12, -40, 26], "to": [33, 18, 15, -10, 32],
				 "say": ["vey", "Light the fire, then hold until the militia comes."]},
				{"d": 2.5, "cam": [33, 18, 15, -10, 32], "to": [9, 53, 19, 0, 54]},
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
				{"d": 6.5, "cam": [33, 38, 9, 20, 18], "to": [32, 38, 7, -10, 14],
				 "say": ["cantor", "We heard the charges again. This time the roof opened."]},
				{"d": 6.0, "follow": "cantor", "cam": [0, 0, 8, 160, 20], "to": [0, 0, 10, 190, 24],
				 "say": ["cantor", "We are few. We are hungry."],
				 "do": [{"t": 2.0, "move": "seam", "to": [32, 32]}, {"t": 2.2, "move": "cantor", "to": [32, 31]}]},
				{"d": 6.5, "cam": [50, 14, 14, -30, 24], "to": [52, 11, 12, -10, 20],
				 "say": ["cantor", "Up there. The ones who lit the fire."]},
				{"d": 6.5, "cam": [32, 36, 22, 0, 40], "to": [32, 34, 40, 10, 60],
				 "title": ["The Hollow Song", "Something is singing", ""]},
			]},

		# ---------------- Campaign I opening (I-1 Landfall): the fleet off Gull Strand, Harrow wades ashore
		"vanguard_open": {"camp": "vanguard", "map": 0, "bare": true,
			"cast": [
				{"id": "fleet", "team": 0, "u": [["hydrofoil", 3]], "at": [36, 54]},
				{"id": "g1", "team": 1, "b": ["turret"], "at": [16, 20]},
				{"id": "g2", "team": 1, "b": ["turret", "power"], "at": [36, 18]},
				{"id": "g3", "team": 1, "b": ["turret"], "at": [56, 20]},
				{"id": "bunker", "team": 1, "b": ["turret", "barracks"], "at": [36, 36]},
				{"id": "pact", "team": 1, "u": [["rifle", 3], ["pyro", 1]], "at": [35, 34]},
				{"id": "harrow", "team": 0, "u": [["harrow", 1]], "at": [10, 52]},
				{"id": "rangers", "team": 0, "u": [["ranger", 3], ["rifle", 3]], "at": [12, 52]}],
			"shots": [
				{"d": 7.0, "cam": [36, 50, 30, 180, 14], "to": [36, 48, 26, 170, 18],
				 "title": ["Campaign I  ·  The Vanguard", "Iron Tide", ""], "place": "Gull Strand · morning"},
				{"d": 6.0, "follow": "fleet", "cam": [0, 0, 14, 0, 32], "to": [0, 0, 12, 20, 28],
				 "say": ["dace", "The Sable Concession. Ours by charter, theirs by habit."]},
				{"d": 6.0, "cam": [36, 22, 16, 10, 34], "to": [30, 21, 14, -15, 30],
				 "say": ["dace", "Three guns on the cliffs keep my fleet off the beach."]},
				{"d": 6.5, "cam": [11, 51, 8, 25, 16], "to": [12, 50, 8, -5, 18],
				 "say": ["harrow", "Feet in the surf, Marshal. Rangers with me."],
				 "do": [{"t": 1.5, "move": "harrow", "to": [16, 46]}, {"t": 1.7, "move": "rangers", "to": [17, 47]}]},
				{"d": 6.5, "follow": "rangers", "cam": [0, 0, 16, -30, 30], "to": [0, 0, 28, -10, 42],
				 "title": ["Iron Tide", "Lawful administration returns", ""]},
			]},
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
