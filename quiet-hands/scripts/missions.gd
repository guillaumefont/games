class_name Missions
extends RefCounted
## The missions, in play order: one training mission per character (alone, one tool at a time),
## then the full raid with all three. Every mission is on the same headland.
##
## A mission: id, title, brief, squad (character indices, the first one starts active), starts
## (positions, same order), guards (Level.guards() format; omitted = the full garrison), goal
## ("boat" = the full raid; "clear" = every guard down; "reach" = clear and reach `flag`;
## "mast" = blow the mast and live), alarm_fails (a shout ends a training run), and coach: the
## steps shown one at a time, each waiting for its `done` condition (see done()). A step's
## `show` says what to point at: a control ("stick", "action", "second", "use", "portraits")
## and/or a place ("flag", "guard:ID", "stair", "mast", "fence", "bush").

const ORDER := ["wren", "keeper", "fuse", "raid"]

static var _cache := {}


static func get_mission(id: String) -> Dictionary:
	if _cache.is_empty():
		for m in _all():
			_cache[m.id] = m
	return _cache.get(id, _cache["raid"])


static func next_of(id: String) -> String:
	var i := ORDER.find(id)
	return ORDER[i + 1] if i >= 0 and i + 1 < ORDER.size() else ""


static func _all() -> Array:
	var S := Vector2(0, 1)
	var N := Vector2(0, -1)
	var E := Vector2(1, 0)
	var W := Vector2(-1, 0)
	return [
		{
			"id": "wren", "title": "Training 1: Wren", "who": "Wren, knife man",
			"brief": "Take out the two guards with your knife, then reach the flag.",
			"squad": [Sim.WREN], "starts": [Vector2(5.0, 35.0)],
			"goal": "reach", "flag": Vector2(5.0, 11.5), "alarm_fails": true,
			"guards": [
				{"id": "T1", "name": "sentry", "kind": "sentry", "post": Vector2(13.5, 29.0),
					"beat": [[E, 1000.0]]},
				{"id": "T2", "name": "cliff walker", "kind": "patrol", "speed": 1.1,
					"route": [[Vector2(5, 22.5), 4.0, W], [Vector2(5, 17.5), 4.0, N]]},
			],
			"coach": [
				{"text": "Slide your LEFT thumb anywhere to walk. Keep it short to sneak, quiet.",
					"show": "stick", "done": "moved"},
				{"text": "Sneak up BEHIND the guard in the grass. Stay out of his light cone.",
					"show": "guard:T1", "done": "near:T1"},
				{"text": "Touch the guard: Wren sneaks up and strikes. Come from behind, or he shouts.",
					"icon": "knife", "show": "action", "done": "takedowns:1"},
				{"text": "Touch the body, or tap the yellow button, to pick it up.",
					"icon": "pickup", "show": "use", "done": "carrying"},
				{"text": "Touch a bush: he carries the body there and hides it.",
					"icon": "hide", "show": "bush", "done": "hidden"},
				{"text": "A guard walks the cliff path. Wait in the tall grass until he walks away north, then touch the low wall to vault it.",
					"icon": "vault", "show": "guard:T2", "done": "vaulted"},
				{"text": "Touch him when his back is turned. (The small button whistles: a guard comes to look.)",
					"icon": "knife", "show": "action", "done": "takedowns:2"},
				{"text": "Reach the flag.", "show": "flag", "done": "won"},
			],
		},
		{
			"id": "keeper", "title": "Training 2: Keeper", "who": "Keeper, sniper",
			"brief": "Climb the lighthouse and shoot the two guards from the top.",
			"squad": [Sim.KEEPER], "starts": [Vector2(57.0, 19.5)],
			"goal": "clear", "alarm_fails": true,
			"guards": [
				{"id": "K1", "name": "sentry", "kind": "sentry", "post": Vector2(44.0, 5.5),
					"beat": [[W, 1000.0]]},
				{"id": "K2", "name": "beach walker", "kind": "patrol", "speed": 1.2,
					"route": [[Vector2(36, 31), 3.0, S], [Vector2(46, 31), 3.0, S]]},
			],
			"coach": [
				{"text": "Touch the lighthouse: Keeper walks to the door by himself. (Or slide your LEFT thumb to walk.)",
					"show": "stair", "done": "ctx:climb"},
				{"text": "Tap the yellow button to climb. From the top you see over everything.",
					"icon": "climb", "show": "use", "done": "perch"},
				{"text": "Tap the eye: the guard you face is marked and you see where he will walk.",
					"icon": "mark", "show": "second", "done": "marked"},
				{"text": "Touch a guard: Keeper aims at him and shoots when steady. (The rifle button picks the guard he faces.)",
					"icon": "fire", "show": "action", "done": "kills:1"},
				{"text": "Shoot the other guard. A shot is heard 12 m around where it lands.",
					"icon": "fire", "show": "action", "done": "won"},
			],
		},
		{
			"id": "fuse", "title": "Training 3: Fuse", "who": "Fuse, sapper",
			"brief": "Get through the fence, plant the charge on the radio mast and get clear.",
			"squad": [Sim.FUSE], "starts": [Vector2(14.0, 5.0)],
			"goal": "mast", "alarm_fails": true, "cut_at": Vector2(22.0, 7.25),
			"guards": [
				{"id": "F1", "name": "yard sentry", "kind": "sentry", "post": Vector2(26.5, 12.5),
					"beat": [[S, 1000.0]]},
			],
			"coach": [
				{"text": "Tap this button to lie down: you can't be seen beyond 5 m.",
					"icon": "flat", "show": "prone", "done": "flat"},
				{"text": "Lying down, slide your LEFT thumb to crawl: slow and silent. Tap the button again to get up.",
					"icon": "flat", "show": "stick", "done": "crawled"},
				{"text": "Touch the fence: she walks there and cuts it.",
					"icon": "cut", "show": "fence", "done": "cut"},
				{"text": "Tap the big button: a firecracker lands ahead and guards go to look at the bang. Slide from it to aim.",
					"icon": "throw", "show": "action", "done": "thrown"},
				{"text": "Touch the radio mast: she walks there and plants the charge. Don't move while she works.",
					"icon": "plant", "show": "mast", "done": "planted"},
				{"text": "Get more than 10 m from the mast before it blows. Running is loud: sneak while a guard is near.",
					"show": "", "done": "won"},
			],
		},
		{
			"id": "raid", "title": "Operation Lighthouse Lamp", "who": "Wren, Keeper and Fuse",
			"brief": "Blow up the radio mast, then get all three to the boat at the jetty.",
			"squad": [Sim.WREN, Sim.KEEPER, Sim.FUSE], "starts": Level.STARTS,
			"goal": "boat", "alarm_fails": false,
			"coach": [
				{"text": "Tap a portrait on the right to switch character at once.",
					"show": "portraits", "done": "switched"},
				{"text": "Only Fuse carries the charge. Blow up the mast, then everyone to the boat.",
					"show": "mast", "done": "mast_down"},
				{"text": "Everyone to the boat at the jetty.", "show": "flag", "done": "won"},
			],
		},
	]


## Whether a coach step's condition holds now. `seen` keeps what happened earlier in the run
## (events don't last): Hud feeds it every tick with note().
static func done(cond: String, sim: Sim, seen: Dictionary) -> bool:
	var p := cond.split(":")
	var a := sim.agents[sim.active]
	match p[0]:
		"moved": return seen.has("moved")
		"near":
			for g in sim.guards:
				if g.id == p[1]:
					return g.state == Sim.DEAD or a.pos.distance_to(g.pos) < 4.0
			return true
		"takedowns": return sim.takedowns >= int(p[1])
		"kills":
			var n := 0
			for g in sim.guards:
				if g.state == Sim.DEAD:
					n += 1
			return n >= int(p[1])
		"carrying": return seen.has("carrying") or seen.has("hide")
		"hidden": return seen.has("hide")
		"vaulted": return seen.has("vault")
		"ctx": return seen.has("ctx:" + p[1]) or seen.has("climb")
		"perch": return seen.has("climb")
		"marked": return seen.has("mark")
		"flat": return seen.has("flat")
		"crawled": return seen.has("crawled")
		"cut": return seen.has("cut")
		"thrown": return seen.has("bang")
		"planted": return seen.has("plant")
		"switched": return sim.switches > 0
		"mast_down": return sim.mast_down
		"won": return sim.result == "won"
	return false


## Remembers this tick's events and states the coach waits for.
static func note(sim: Sim, seen: Dictionary) -> void:
	var a := sim.agents[sim.active]
	if a.moving:
		seen["moved"] = true
		if a.flat:
			seen["crawled"] = true
	if a.carrying >= 0:
		seen["carrying"] = true
	var c := sim.context(a)
	if not c.is_empty():
		seen["ctx:" + str(c.kind)] = true
	for e in sim.events:
		seen[e[0]] = true
