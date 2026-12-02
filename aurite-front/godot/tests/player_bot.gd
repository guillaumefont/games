extends RefCounted
## An honest player for the mission checks (AF_ONLY=play): it plays team 0 by the player's own rules (fog of war,
## buildings only where it has seen, no teleports, no kills by hand) and only gives orders a player could give from the
## objective panel and the map. Its base and production use the skirmish AI (Sim.ai_think with bot = true); the army is
## moved here, toward whatever the current goal asks for. A win proves an episode can be won by real play; a loss is a
## lead to look into by hand, not proof that a mission is unfair (the bot is a plain player, not a good one).

const T := 32
var s
var think_t := 0.0
var goal_i := -1
var goal_t0 := 0.0
var attack := false
var why := ""           # what the bot is doing, for the log
var orders := 0         # orders given (a rough measure of how busy a player is)

func _init(sim) -> void:
	s = sim

func tick() -> void:
	if s.over: return
	if s.gi != goal_i:
		goal_i = s.gi; goal_t0 = s.time; attack = false
	var g = s.goal()
	if g == null: return
	_fire(g)
	var saving := _spread_place(g)
	# saving up for the buildings the goal needs: no more units once the army is decent
	if s.find_hq(0) != null and not (saving and _army().size() >= 12): s.ai_think(s.teams[0], true)
	_build_for(g)
	var plan := _plan(g)
	why = plan.get("why", "")
	_move(plan)
	_heroes(plan)

# ---------------- what the goal asks for ----------------
func _plan(g: Dictionary) -> Dictionary:
	match g.k:
		"kill":
			return _kill_plan(s.goal_targets(g), "kill " + g.get("label", ""))
		"destroy_all":
			var es: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and (e.kind == "b" and e.d.kit == 0 or e.kind == "u" and not (e.d.harv or e.d.free)))
			# the player only knows what it has seen: buildings once seen, units in sight, else the enemy's side of the map
			var known: Array = es.filter(func(e): return s.visible_to_player(e))
			if known.is_empty() and es.size():
				var e0 = s.e0 if s.e0 != null else Vector2i(s.MW - 1 - s.p0.x, s.MH - 1 - s.p0.y)
				return {"k": "attack", "at": Vector2(e0.x * T + 16, e0.y * T + 16), "why": "scout the enemy"}
			return _kill_plan(known, "destroy all")
		"reach":
			return {"k": "go", "at": _tile(g.at), "who": g.get("who", "any"), "why": "reach"}
		"escort":
			return {"k": "go", "at": _tile(g.at), "who": "vip", "why": "escort"}
		"rescue":
			var cs: Array = s.ents.filter(func(e): return e.alive and e.captive)
			var c = _nearest_to(cs, _centre())
			if c == null: return {"k": "defend", "why": "rescue: nobody left"}
			return {"k": "go", "at": Vector2(c.x, c.y), "who": "any", "why": "rescue"}
		"capture", "own":
			var tg: Array = s.goal_targets(g, -1).filter(func(e): return e.team != 0)
			var t = _nearest_to(tg, _centre())
			if t == null: return {"k": "defend", "why": "own: done"}
			# clear the guards first: they would shoot the building the moment it changes hands
			var guards: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and (e.kind == "u" or e.d.dmg > 0) and e != t and not tg.has(e) and Vector2(e.x - t.x, e.y - t.y).length() < 7 * T)
			if guards.size(): return _kill_plan(guards, "clear the guards of " + t.type)
			return {"k": "capture", "t": t, "why": "capture " + t.type}
		"signal":
			return {"k": "signal", "at": _tile(g.at), "why": "signal"}
		"fire":
			return {"k": "defend", "why": "wait for the superweapon"}
		"hold":
			return {"k": "hold", "zones": g.zones, "r": g.r, "why": "hold"}
		"any":
			for sub in g.of:
				if sub.k == "kill" and s.goal_targets(sub).size(): return _kill_plan(s.goal_targets(sub), "any: kill")
			for sub in g.of:
				if sub.k == "reach": return {"k": "go", "at": _tile(sub.at), "who": sub.get("who", "any"), "why": "any: reach"}
			return {"k": "defend", "why": "any"}
		"flag":
			var p = _flag_plan(g.tag, 0)
			if p != null: return p
			return {"k": "defend", "why": "flag " + g.tag + ": wait"}
	return {"k": "defend", "why": g.k}

func _kill_plan(ts: Array, w: String) -> Dictionary:
	var t = _nearest_to(ts, _centre())
	if t == null: return {"k": "defend", "why": w + ": none left"}
	return {"k": "attack", "t": t, "at": Vector2(t.x, t.y), "why": w}

## A flag goal is set by a trigger: follow its condition back to something the player can do.
func _flag_plan(tag: String, depth: int):
	if depth > 6: return null
	for tr in s.mission.get("triggers", []):
		if s.trig_done.has(tr.id): continue
		for a in tr.get("do", []):
			if a.get("flag", "") == tag: return _cond_plan(tr.when, depth + 1)
	return null

func _cond_plan(c: Dictionary, depth: int):
	if depth > 8: return null
	if c.has("all"):
		for x in c.all:
			if not s.cond(x):
				var p = _cond_plan(x, depth + 1)
				if p != null: return p
		return null
	if c.has("any"):
		for x in c.any:
			var p = _cond_plan(x, depth + 1)
			if p != null: return p
		return null
	if c.has("after"):
		if s.trig_done.has(c.after[0]): return null   # only time to wait
		for tr in s.mission.get("triggers", []):
			if tr.id == c.after[0]: return _cond_plan(tr.when, depth + 1)
		return null
	if c.has("flag"): return _flag_plan(c.flag, depth + 1)
	if c.has("enter"): return {"k": "go", "at": _tile(c.enter), "who": c.get("who", "any"), "why": "enter"}
	if c.has("dead"):
		var ts: Array = s.ents.filter(func(e): return e.alive and e.tag == c.dead and e.team != 0)
		return _kill_plan(ts, "dead " + c.dead)
	if c.has("seen") or c.has("spotted"):
		var tag: String = c.get("seen", c.get("spotted", ""))
		var t = _nearest_to(s.ents.filter(func(e): return e.alive and e.tag == tag), _centre())
		if t != null: return {"k": "go", "at": Vector2(t.x, t.y), "who": "any", "why": "see " + tag}
	if c.has("count"):
		# units to make by hand (wrecks to revive): the army guards the Scrappers at work
		var sc = _nearest_to(s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u" and e.order == "scrap"), _centre())
		if sc != null: return {"k": "go", "at": Vector2(sc.x, sc.y), "who": "any", "why": "guard the Scrappers"}
		return {"k": "defend", "why": "build " + str(c.count.get("types", []))}
	if c.has("spare"): return {"k": "defend", "why": "power"}
	if c.has("k"):
		match c.k:
			"kill": return _kill_plan(s.goal_targets(c), "kill")
			"reach": return {"k": "go", "at": _tile(c.at), "who": c.get("who", "any"), "why": "reach"}
	return null

# ---------------- base work a goal asks for ----------------
func _build_for(g: Dictionary) -> void:
	var tm: Dictionary = s.teams[0]; var q: Dictionary = tm.prod.bld
	# buildings or units a trigger counts ("Gardens in five hollows", "Three Chorus Wells", "Fuse a Knot")
	var want := _counts(g)
	for ty in want:
		if s.count(0, ty) >= want[ty]: continue
		if D.BLD.has(ty):
			if q.cur == "" and s.avail(0, ty) and s.has_req(0, D.def_of(ty).req) and not s.at_limit(0, ty): q.cur = ty
		elif ty == "knot":
			var th: Array = s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u" and e.d.fuse != "")
			if th.size() >= 4: s.fuse(0, th.slice(0, 4))
	# spare power: one more power plant whenever the grid is short
	if _wants_spare(g) and q.cur == "" and s.find_hq(0) != null:
		var pw: String = s.tr_t(0, "power")
		if s.avail(0, pw) and tm.credits > 600: q.cur = pw
	# Signal: walk Masts out toward the goal
	if g.k == "signal" and s.find_hq(0) != null:
		s.ai_aim[0] = Vector2i(int(g.at[0]), int(g.at[1]))
		var pw: String = s.tr_t(0, "power")
		if q.cur == "" and not q.ready and s.avail(0, pw): q.cur = pw
	# capture and own: engineers
	if g.k in ["capture", "own"] and s.count(0, "barracks") > 0:
		var eng: String = D.sub(tm.fac, "engineer")
		var iq: Dictionary = tm.prod.inf
		var have: int = s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u" and e.d.eng).size()
		if eng != "" and have < 2 and iq.cur == "" and iq.queue.is_empty() and s.avail(0, eng): iq.queue.append(eng)
	# wrecks to revive (II-3): every Scrapper goes for the nearest wreck that still has a vehicle in it
	# (one Scrapper a wreck, only wrecks still fit to drive, nearest first)
	var taken: Array = s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u" and e.order == "scrap").map(func(e): return e.wk)
	for u in s.ents:
		if u.alive and u.team == 0 and u.kind == "u" and u.d.scrap and u.order != "scrap":
			var best = null; var bd := 1e9
			for w in s.wrecks:
				if taken.has(w) or w.intact < D.WRECK.revive + 0.12: continue
				var dd := Vector2(w.x - u.x, w.y - u.y).length()
				if dd < bd: bd = dd; best = w
			if best != null: s.scrap_order([u], best); taken.append(best); orders += 1

## A count that wants its buildings spread out ("apart"): keep ordering them and put each one far from the others.
func _spread_place(g: Dictionary) -> bool:
	if g.k != "flag": return false
	var q: Dictionary = s.teams[0].prod.bld
	for tr in s.mission.get("triggers", []):
		if s.trig_done.has(tr.id) or not tr.when.has("count") or not tr.when.count.has("apart"): continue
		var c: Dictionary = tr.when.count; var ty: String = c.types[0]; var ap: float = float(c.apart)
		if s.cond(tr.when): continue
		if (q.cur == "" or (q.cur != ty and q.prog == 0.0)) and s.avail(0, ty): q.cur = ty
		if q.cur == ty and q.ready:
			var mine: Array = s.ents.filter(func(e): return e.alive and e.team == 0 and e.type == ty and not e.dorm)
			var hq = s.find_hq(0)
			var best = null; var bd := 1e9
			for y in range(1, s.MH - 2):
				for x in range(1, s.MW - 2):
					var p := Vector2(x + 1, y + 1) * T
					if mine.any(func(e): return Vector2(e.x, e.y).distance_to(p) < ap * T): continue
					var dd: float = p.distance_to(Vector2(hq.x, hq.y)) if hq != null else 0.0
					if dd >= bd or not s.can_place(0, ty, x, y, true): continue
					bd = dd; best = Vector2i(x, y)
			if best != null:
				s.add_building(0, ty, best.x, best.y); q.cur = ""; q.ready = false; q.prog = 0.0; q.paid = 0.0; orders += 1
		return true
	return false

func _counts(g: Dictionary) -> Dictionary:
	var out := {}
	if g.k != "flag": return out
	for tr in s.mission.get("triggers", []):
		if s.trig_done.has(tr.id): continue
		var c: Dictionary = tr.when
		if c.has("count") and c.count.get("team", 0) == 0 and c.count.has("ge") and not c.count.has("apart"):
			for ty in c.count.get("types", []):
				out[ty] = max(out.get(ty, 0), int(c.count.ge))
				break
	return out

func _wants_spare(g: Dictionary) -> bool:
	if g.k != "flag": return false
	for tr in s.mission.get("triggers", []):
		if not s.trig_done.has(tr.id) and tr.when.has("spare"): return true
	return false

func _fire(g: Dictionary) -> void:
	if g.k != "fire": return
	for b in s.ents:
		if b.alive and b.team == 0 and b.kind == "b" and b.rdy:
			s.launch_sw(b, g.at[0] * T + 16, g.at[1] * T + 16); orders += 1; return

# ---------------- the army ----------------
func _army() -> Array:
	return s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u" and not e.captive and e.abd == null and not e.d.harv and not e.d.eng and not e.d.ship and not e.d.root and e.tag != "vip" and (e.d.dmg > 0 and e.d.fuse == "" or e.type == "knot") and not _precious(e))

## A unit the mission is lost without (a hero, the Saint): a player keeps it behind the line.
func _precious(e) -> bool:
	return e.d.hero or s.mission.keep.has(e.type)

## Heroes walk a few tiles behind the army, and fall back to the start when badly hurt (unless the goal needs them).
func _heroes(p: Dictionary) -> void:
	var hs: Array = s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u" and not e.captive and e.abd == null and _precious(e))
	if hs.is_empty(): return
	var army := _army()
	var start := Vector2(s.p0.x * T + 16, s.p0.y * T + 16)
	var hq = s.find_hq(0)
	if hq != null: start = Vector2(hq.x, hq.y + 2 * T)
	var c := _centre()
	var at: Vector2 = p.get("at", c)
	var needed: bool = p.get("who", "") == "hero" or (s.goal() != null and s.goal().k == "reach" and army.is_empty())
	for h in hs:
		var to: Vector2
		if needed and (army.is_empty() or c.distance_to(at) < 6 * T or h.hp > h.max_hp * 0.5): to = at
		elif h.hp < h.max_hp * 0.4 or army.is_empty(): to = start if army.is_empty() and hq != null else (c + (start - c).normalized() * 6 * T if c.distance_to(start) > 6 * T else start)
		else: to = c + (start - c).normalized() * 4 * T if c.distance_to(start) > 4 * T else c
		if army.is_empty() and hq == null and not needed: to = at   # no army and no base: the hero has to do the job
		_send([h], to, "move" if h.hp < h.max_hp * 0.4 else "amove", 2.0)

func _centre() -> Vector2:
	var a := _army()
	if a.is_empty():
		var h = s.find_hq(0)
		return Vector2(h.x, h.y) if h != null else Vector2(s.p0.x * T, s.p0.y * T)
	var c := Vector2.ZERO
	for u in a: c += Vector2(u.x, u.y)
	return c / a.size()

func _move(p: Dictionary) -> void:
	var army := _army()
	var hq = s.find_hq(0)
	var home: Vector2 = Vector2(hq.x, hq.y) if hq != null else _centre()
	# a threat at home comes first while the army is there anyway (or the goal is to sit tight)
	var intr = null
	if hq != null:
		intr = _nearest_to(s.ents.filter(func(e): return e.alive and e.team == 1 and e.kind == "u" and s.visible_to_player(e) and Vector2(e.x - hq.x, e.y - hq.y).length() < 14 * T), home)
	var k: String = p.get("k", "defend")
	if k == "defend" or k == "signal":
		var tgt: Vector2 = Vector2(intr.x, intr.y) if intr != null else home
		_send(army, tgt, "amove", 4.0)
		return
	# with a base, wait for a real army before going out (a player would), unless time is short
	var gathered: bool = hq == null or army.size() >= 10 or s.time - goal_t0 > 240 or attack
	if not gathered:
		_send(army, Vector2(intr.x, intr.y) if intr != null else home.lerp(p.get("at", home), 0.25), "amove", 4.0)
		return
	attack = true
	match k:
		"attack":
			var t = p.get("t", null)
			if t != null:
				var near: Array = army.filter(func(u): return Vector2(u.x - t.x, u.y - t.y).length() < 9 * T and s.can_hit(u.d, t) and u.target == null)
				if near.size(): s.attack_order(near, t); orders += 1
			_send(army, p.at, "amove", 2.5)
		"go":
			var who: String = p.get("who", "any")
			if who == "vip":
				var vips: Array = s.ents.filter(func(e): return e.alive and e.team == 0 and e.tag == "vip" and e.abd == null and not e.captive)
				# the army walks ahead, the VIPs follow a little behind
				_send(army, p.at, "amove", 2.5)
				var c := _centre()
				for v in vips:
					var to: Vector2 = p.at if Vector2(v.x, v.y).distance_to(p.at) < c.distance_to(p.at) + 4 * T or army.size() < 3 else c
					_send([v], to, "move", 2.5)
				return
			var movers := army
			if who == "hero":
				var h = s._hero_alive(0)
				if h != null and not movers.has(h): movers = movers + [h]
			elif who == "ground": movers = army.filter(func(u): return not u.d.air)
			elif who != "any":
				movers = movers + s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u" and e.tag == who and not movers.has(e))
			_send(movers, p.at, "amove", 2.5)
		"capture":
			var t = p.t
			_send(army, Vector2(t.x, t.y), "amove", 4.0)
			var engs: Array = s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u" and e.d.eng and e.order != "capture" and e.order != "scrap")
			if engs.size(): s.eng_order(engs, t); orders += 1
		"hold":
			var zs: Array = p.zones
			for i in army.size():
				var z: Array = zs[i % zs.size()]
				_send([army[i]], _tile(z), "amove", float(p.r) * 0.6)

## Orders units that are idle or far from the spot (a player re-taps every so often, not every second).
func _send(us: Array, at: Vector2, order: String, slack: float) -> void:
	var go: Array = us.filter(func(u): return (u.order == "none" and u.target == null and Vector2(u.x, u.y).distance_to(at) > slack * T) or (u.order == "none" and u.target == null and u.path.is_empty() and Vector2(u.x, u.y).distance_to(at) > slack * 2 * T))
	if go.is_empty(): return
	s.group_move(go, at.x, at.y, order); orders += 1

func _nearest_to(es: Array, at: Vector2):
	var best = null; var bd := 1e9
	for e in es:
		var dd := Vector2(e.x, e.y).distance_to(at)
		if dd < bd: bd = dd; best = e
	return best

func _tile(a) -> Vector2:
	return Vector2(float(a[0]) * T + 16, float(a[1]) * T + 16)
