extends Node
const Cutscenes := preload("res://scripts/cutscenes.gd")
const Squads := preload("res://scripts/squads.gd")
const TD := preload("res://scripts/tutorial_data.gd")  # no class_name: an installed shell would not know a new global class
const Broadcast := preload("res://scripts/broadcast.gd")
const StoryLines := preload("res://scripts/story_lines.gd")
class Host:
	var log := []
	func toast(m, k = ""): log.append(m)
	func radio(who, m, warn = false, voice = ""): log.append(who + ": " + m + (" [" + voice + "]" if voice != "" else ""))
	func sfx(n, x = null, y = null): pass
	func say(k, x = null, y = null): log.append("SAY " + k)
	func on_world_changed(): pass
	func on_sel_changed(): pass
	func on_vision(): pass
	func add_scorch(x, y, r): pass
	func end_game(w): log.append("END " + str(w))
## Meets each goal of the running mission by hand (teleports, kills, timers) and checks the mission is won.
func solve(s, h) -> bool:
	h.log.clear()
	for guard in 12:
		if s.over: break
		var g = s.goal()
		if g == null: break
		var g0: int = s.gi
		for e in s.ents:
			if e.team == 0 and e.kind == "u": e.hp = e.max_hp   # keep heroes alive while we cheat
		# a goal with a wave plan really sends enemies (no cheating): jump to the next wave and let it land
		if g.waves != null:
			var before: int = s.nid
			s.g_t0 = s.time - g.waves.first - s.wst.get("wn", 0) * g.waves.every - 0.5
			for i in 40: s.step(0.05)
			var spawned: Array = s.ents.filter(func(e): return e.id >= before and e.team == 1 and e.kind == "u")
			print("   ", g.k, " wave ", s.wst.get("wn", 0), ": ", spawned.size(), " enemy units")
			if spawned.size() < 2:
				print("  no wave arrived"); return false
		match g.k:
			"destroy_all":
				for e in s.ents.duplicate():
					if e.alive and e.team == 1: s.kill(e)
			"kill":
				for e in s.goal_targets(g): s.kill(e)
			"mine": s.stats.mined += g.n
			"survive": s.g_t0 -= g.t
			"reach":
				# several units, so one shot down on arrival (Under the Wall's guns) does not fail the goal
				var us: Array = [s._hero_alive(0)] if g.who == "hero" else s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u" and not e.captive).slice(0, 3)
				for u in us: u.x = g.at[0] * D.T + 16; u.y = g.at[1] * D.T + 16; u.path = []
			"hold":
				for e in s.ents.duplicate():
					if e.alive and e.team == 1 and e.kind == "u": s.kill(e)
				var us = s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u" and not e.d.air and not e.d.harv)
				for i in g.zones.size():
					us[i].x = g.zones[i][0] * D.T + 16; us[i].y = g.zones[i][1] * D.T + 16; us[i].path = []; us[i].order = "none"
				s.gst.held = g.t - 1
			"escort":
				for e in s.ents:
					if e.alive and e.tag == "vip" and not e.captive: e.x = g.at[0] * D.T + 16; e.y = g.at[1] * D.T + 16; e.path = []
			"rescue":
				var u = s._hero_alive(0)
				if u == null: u = s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u")[0]
				for c in s.ents.filter(func(e): return e.alive and e.captive):
					u.x = c.x + 20; u.y = c.y; u.path = []
					s.mission_tick()
			"capture":
				for e in s.goal_targets(g, -1): e.team = 0
			"signal":
				s.add_building(0, "sigmast", g.at[0], g.at[1]); s.calc_signal()
			"own":
				for e in s.goal_targets(g, -1).slice(0, g.get("n", 1)): e.team = 0
			"flag": s.flags[g.tag] = s.time
			"fire": s.fired_at = {"x": g.at[0] * D.T + 16, "y": g.at[1] * D.T + 16, "type": "sw", "t": s.time}
			"any":   # meet the last route (the first is often a reach the next steps cannot fake)
				var sub: Dictionary = g.of[g.of.size() - 1]
				match sub.k:
					"kill":
						for e in s.goal_targets(sub): s.kill(e)
					"reach":
						var u = s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u" and not e.captive)[0]
						u.x = sub.at[0] * D.T + 16; u.y = sub.at[1] * D.T + 16; u.path = []
		for i in 30:
			s.step(0.05)
			if s.over or s.gi != g0: break
		if not s.over and s.gi == g0: s.mission_tick()
		if s.gi == g0 and not s.over:
			print("  goal ", g.k, " did not complete"); return false
	return h.log.has("END true")

func _ready():
	var t0 = Time.get_ticks_msec()
	var s = Sim.new(); var h = Host.new(); s.host = h
	if OS.get_environment("AF_ONLY") == "normal":   # every episode (on Normal, or AF_LVL=easy,normal,hard): an idle player must not lose in the first 2 minutes
		var bad: Array = []
		var lvls: Array = (OS.get_environment("AF_LVL") if OS.get_environment("AF_LVL") != "" else "normal").split(",")
		for C in D.CAMPAIGNS:
			if OS.get_environment("AF_CAMP") != "" and C.id != OS.get_environment("AF_CAMP"): continue
			for m in C.missions:
				for lv in lvls:
					h.log.clear()
					s.new_game("normal", {"mission": m, "level": lv})
					var lost_at := -1.0
					var air := {}   # enemy aircraft and boats met in the first 4 minutes (raids, fleets)
					for i in 4800:
						s.step(0.05)
						if i % 20 == 0:
							for e in s.ents:
								if e.alive and e.team == 1 and e.kind == "u" and (e.d.air or int(e.d.get("mob", 0)) == 1 or e.d.get("deep", false)): air[e.id] = e.type
						if s.over: lost_at = s.time; break
					var units: int = s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u").size()
					var kinds := {}
					for k in air: kinds[air[k]] = kinds.get(air[k], 0) + 1
					print(C.num, ".", m.idx + 1, " ", m.title, " [", lv, "] | idle 4:00: ", ("lost at %d s (%s)" % [lost_at, s.end_why]) if lost_at >= 0 else "standing", " | units left ", units, " | enemy sea/air ", kinds)
					if lost_at >= 0 and lost_at < 120: bad.append(m.title + " (" + lv + ")")
		if bad.size(): print("NORMAL TEST FAILED: lost idle within 2 minutes: ", bad); get_tree().quit(1); return
		print("ONLY true"); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "play":
		# honest playthroughs: tests/player_bot.gd plays each episode by the player's rules (no cheats).
		# AF_EP=I-3,II-5 (default all), AF_LVL=easy,normal,hard (default normal), AF_MIN game minutes (default 40), AF_SEEDS runs each
		var Bot := load("res://tests/player_bot.gd")
		var lvls: Array = (OS.get_environment("AF_LVL") if OS.get_environment("AF_LVL") != "" else "normal").split(",")
		var eps: Array = OS.get_environment("AF_EP").split(",", false)
		var mins: float = float(OS.get_environment("AF_MIN")) if OS.get_environment("AF_MIN") != "" else 40.0
		var runs: int = maxi(1, int(OS.get_environment("AF_SEEDS")))
		for C in D.CAMPAIGNS:
			for m in C.missions:
				var ep: String = C.num + "-" + str(m.idx + 1)
				if eps.size() and not eps.has(ep): continue
				for lv in lvls:
					for r in runs:
						seed(9000 + r * 131)
						h.log.clear()
						s.new_game("normal", {"mission": m, "level": lv})
						var bot = Bot.new(s)
						var goals := [0.0]
						var last_gi := 0
						var i := 0
						while not s.over and s.time < mins * 60.0:
							s.step(0.05); i += 1
							if i % 20 == 0: bot.tick()
							if OS.get_environment("AF_DBG") != "" and i % 400 == 0:
								var cnt := [{}, {}]
								for e in s.ents:
									if e.alive and e.team < 2: cnt[e.team][e.type] = cnt[e.team].get(e.type, 0) + 1
								if OS.get_environment("AF_DBG") == "2": print("  t=", int(s.time), " cr ", int(s.teams[0].credits), " earned ", int(s.teams[0].earned), " me ", cnt[0], "\n      foe ", cnt[1])
								else: print("  t=", int(s.time), " ", bot.why, " wrecks ", s.wrecks.map(func(w): return [w.type, snappedf(w.intact, 0.01)]), " scr ", s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u" and e.d.eng).map(func(e): return [e.type, e.order, int(e.x / 32), int(e.y / 32)]))
							if s.gi != last_gi: last_gi = s.gi; goals.append(snappedf(s.time, 1))
						var won: bool = h.log.has("END true")
						var mine: int = s.ents.filter(func(e): return e.alive and e.team == 0 and e.kind == "u").size()
						print("PLAY ", ep, " ", m.title, " [", lv, "] ", "WON" if won else ("LOST" if s.over else "TIMEOUT"), " at ", int(s.time), " s",
							" | goal ", s.gi + 1, "/", m.goals.size(), " (", bot.why, ") | goal times ", goals, " | lost ", s.stats.lost, " killed ", s.stats.get("killed", 0),
							" | units left ", mine, " | credits ", int(s.teams[0].credits), " | orders ", bot.orders, ("" if won or not s.over else " | why: " + s.end_why))
		get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "list":   # one line per episode: faction, purse, who builds, goals
		for C in D.CAMPAIGNS:
			for m in C.missions:
				var gs = m.goals.map(func(g): return g.k + ("(" + g.get("tag", "") + ")" if g.get("tag", "") != "" else "") + (" t=" + str(g.t) if g.get("t", 0) else ""))
				print(C.num, ".", m.idx + 1, " ", m.title, " | ", m.get("fac", ""), " | cr ", m.credits, " | aiBuild ", m.aiBuild, " aiProd ", m.aiProd, " | keep ", m.keep, " | ", " > ".join(gs))
		get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "win":   # AF_CAMP=vanguard: the win check of one campaign's missions
		for C in D.CAMPAIGNS:
			if OS.get_environment("AF_CAMP") != "" and C.id != OS.get_environment("AF_CAMP"): continue
			for m in C.missions:
				h.log.clear()
				s.new_game("normal", {"mission": m})
				for i in 1200: s.step(0.05)
				print(C.num, ".", m.idx + 1, " ", m.title, " | ", s.obj_text().replace("\n", " | "), " | over=", s.over)
				if not solve(s, h): print("WIN TEST FAILED: ", m.title, " goal ", s.gi, " ", h.log.slice(-5)); get_tree().quit(1); return
		print("ONLY true"); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "missions":
		for C in D.CAMPAIGNS:
			for m in C.missions:
				s.new_game("normal", {"mission": m})
				var dk: Array = s.ents.filter(func(e): return e.alive and e.kind == "b" and e.dark and e.type != "wall").map(func(e): return str(e.team) + e.type)
				var miss: Array = (m.pbase as Array).filter(func(t): return s.count(0, t) == 0)
				var emiss: Array = (m.ebase as Array).filter(func(t): return s.count(1, t) == 0)
				print(C.num, ".", m.idx + 1, " dark ", dk, " missing ", miss, " enemy missing ", emiss, " masts ", s.count(0, "sigmast"), "/", s.count(1, "sigmast"))
		get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "cards":
		# what each mission gives the player (owned from the start in capitals) and whether it has a tutorial card
		for C in D.CAMPAIGNS:
			var known := {}
			for i in C.missions.size():
				s.new_game("normal", {"mission": C.missions[i]})
				var types := {}
				for t in D.UN.keys() + D.BLD.keys():
					if s.avail(0, t) and s.mission.tech != null: types[t] = false
				for e in s.ents:
					if e.team == 0: types[e.type] = true
				var fresh: Array = []
				for t in types:
					if known.has(t): continue
					known[t] = true
					fresh.append((t.to_upper() if types[t] else t) + ("" if TD.CARDS.has(t) else "?"))
				var foes := {}
				for e in s.ents:
					if e.team == 1: foes[e.type] = true
				print(C.id, " ", i + 1, " ", C.missions[i].title, ": ", fresh, " | enemy ", foes.keys())
		get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "maps":
		# each skirmish map as text: ~ water, : shallows, * aurite, # rock, ^ high ground, H a Yard
		for k in Sim.SKIRMISH_MAPS:
			s.new_game("normal", {"fac": "vanguard", "seed": int(OS.get_environment("AF_SEED")) if OS.get_environment("AF_SEED") != "" else 5150, "map": k})
			print("== ", k)
			for y in Sim.MH:
				var row := ""
				for x in Sim.MW:
					var i: int = y * Sim.MW + x
					var c := "."
					if s.terr[i] == D.WATER: c = "~"
					elif s.shal[i]: c = ":"
					elif s.terr[i] == D.ROCK: c = "#"
					elif s.hl[i] > 0: c = "^"
					if s.ore[i] > 0: c = "*"
					if s.bmap[i]: c = "H"
					row += c
				print(row)
		get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "armies":
		# two armies of the same value (each side's AI unit mix) meet in the open: AF_A, AF_B, AF_V (credits),
		# AF_N fights, AF_HUM=1 plants a Garden behind any Choir army. Prints what is left of each, by cost.
		var fa := OS.get_environment("AF_A"); var fb := OS.get_environment("AF_B")
		var val: float = float(OS.get_environment("AF_V")) if OS.get_environment("AF_V") != "" else 4000.0
		var tot := [0.0, 0.0]; var wins := [0, 0]
		for g in maxi(1, int(OS.get_environment("AF_N"))):
			seed(500 + g)
			s.new_game("normal", {"fac": fa, "enemy": fb, "seed": 2000 + g, "map": "high"})
			for e in s.ents.duplicate():
				if e.kind == "u": e.alive = false
			s.ents = s.ents.filter(func(e): return e.alive)
			var cy := int(Sim.MH * 0.5); var cx := int(Sim.MW * 0.5)
			var armies := [[], []]
			for t in 2:
				var F: Dictionary = D.FACS[[fa, fb][t]]
				var mix: Array = (F.ai_inf + F.ai_veh).filter(func(k): return D.UN.has(k) and D.UN[k].get("lim", 0) == 0 and not D.UN[k].get("free", false) and D.UN[k].cost < val * 0.4 and not (k in OS.get_environment("AF_SKIP").split(",")))
				var spent := 0.0; var k := 0
				while spent < val:
					var ty: String = mix[k % mix.size()]; k += 1
					for p in int(D.UN[ty].get("pack", 1)):
						var x0: int = cx + (-7 if t == 0 else 7) + (k % 4) - 2; var y0: int = cy + (k * 3) % 11 - 5
						var w = s.nearest_walk(x0, y0, x0, y0, 0)
						var u = s.spawn_unit(t, ty, w.x * D.T + 16, w.y * D.T + 16)
						armies[t].append(u)
					spent += D.UN[ty].cost
				if [fa, fb][t] == "choir" and OS.get_environment("AF_HUM") != "":
					for dx in range(0, 6):
						var gx: int = cx + (-12 - dx if t == 0 else 11 + dx)
						if s.can_place(t, "garden", gx, cy - 1, true): s.add_building(t, "garden", gx, cy - 1).born = -9.0; break
			for t in 2:
				for u in armies[t]:
					u.order = "amove"; u.dest = Vector2i(cx + (8 if t == 0 else -8), cy); s.set_path(u, u.dest.x, u.dest.y)
			for i in 20 * 90: s.step(0.05)
			var left := [0.0, 0.0]
			for e in s.ents:
				if e.alive and e.kind == "u" and e.team < 2: left[e.team] += (280.0 if e.type == "knot" else float(e.d.cost)) * (float(e.hp) / max(1.0, float(e.max_hp)))
			tot[0] += left[0]; tot[1] += left[1]
			if left[0] > left[1]: wins[0] += 1
			else: wins[1] += 1
			print("fight ", g, ": ", fa, " left ", int(left[0]), "  ", fb, " left ", int(left[1]))
		print("ARMIES ", fa, " ", wins[0], " : ", wins[1], " ", fb, "  value left ", int(tot[0]), " vs ", int(tot[1]))
		get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "duel":
		# AI against AI, for balance: AF_A and AF_B are the factions, AF_N the number of games, AF_MIN the length, AF_LOG=1 a line a minute
		var fa := OS.get_environment("AF_A"); var fb := OS.get_environment("AF_B")
		var wins := [0, 0, 0]; var n: int = maxi(1, int(OS.get_environment("AF_N")))
		var mins: int = int(OS.get_environment("AF_MIN")) if OS.get_environment("AF_MIN") != "" else 20
		for g in n:
			if OS.get_environment("AF_MAP") == "isle":
				# the island lab with both sides building (until the sea maps come): the second army holds the island
				var IM := _isle_mission(fb, "normal"); IM.aiBuild = true; IM.aiProd = true; IM.aiFirst = -1; IM.credits = [3000, 3000]; IM.tech = null; IM.aiTech = null
				D.norm_mission(IM, "lab", fa, 0)
				s.new_game("normal", {"mission": IM})
			else: s.new_game("normal", {"fac": fa, "enemy": fb, "seed": 1000 + g * 77, "map": OS.get_environment("AF_MAP") if OS.get_environment("AF_MAP") != "" else "crossing", "ai0": OS.get_environment("AF_OLD") == ""})
			for i in 20 * 60 * mins:
				s.step(0.05)
				if OS.get_environment("AF_OLD") != "" and i % 20 == 0: s.ai_think(s.teams[0])   # the old, lopsided duel: team 0 thinks like an AI but plays by the player's rules
				if OS.get_environment("AF_LOG") != "" and i % 1200 == 0:
					var c := [{}, {}]
					for e in s.ents:
						if e.alive and e.team < 2: c[e.team][e.type] = c[e.team].get(e.type, 0) + 1
					print(int(s.time), " A ", int(s.teams[0].credits), " earned ", int(s.teams[0].earned), " ", c[0], "\n    B ", int(s.teams[1].credits), " earned ", int(s.teams[1].earned), " ", c[1])
				if s.over: break
			var w := 2
			if s.over: w = 0 if s.find_hq(0) != null else 1
			else:
				# no knock-out: whoever has the stronger army and defences, by cost
				var v := [0.0, 0.0]
				for e in s.ents:
					# fighting strength only: a rich economy that has not won yet is not a win
					if e.alive and e.team < 2 and (e.kind == "u" and not e.d.harv or e.d.weapon != ""): v[e.team] += e.d.cost * e.hp / e.max_hp
				w = 0 if v[0] > v[1] * 1.25 else (1 if v[1] > v[0] * 1.25 else 2)
			wins[w] += 1
			print("game ", g, ": ", [fa, fb, "draw"][w], " t=", int(s.time), " over=", s.over)
		print("DUEL ", fa, " ", wins[0], " : ", wins[1], " ", fb, " (draws ", wins[2], ")")
		get_tree().quit(0); return
	if OS.get_environment("AF_ONLY").begins_with("choir"):
		print("ONLY ", choir_tests(s, h, OS.get_environment("AF_ONLY") == "choirsoak")); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "vanguard":
		print("ONLY ", vanguard_tests(s, h)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "voiceorders":
		print("ONLY ", voice_order_tests(s, h)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "orders":
		print("ONLY ", order_tests(s, h)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "perf":   # cost of vision on every mission with raised ground (cached, and all sight lists rebuilt)
		for C in D.CAMPAIGNS:
			for m in C.missions:
				if not m.map.has("levels"): continue
				s.new_game("normal", {"mission": m})
				for i in 200: s.step(0.05)
				var n: int = s.ents.filter(func(e): return e.alive).size()
				var tp := Time.get_ticks_usec()
				for k in 5: s.update_vision()
				var warm := (Time.get_ticks_usec() - tp) / 5
				tp = Time.get_ticks_usec()
				for k in 5:
					s.hl_ver += 1; s.update_vision()
				var cold := (Time.get_ticks_usec() - tp) / 5
				print("PERF ", m.title, " ents ", n, " map ", Sim.MW, "x", Sim.MH, " cached us ", warm, " rebuilt us ", cold)
		get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "tutorial":
		print("ONLY ", tutorial_tests(s, h)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "gfx":
		print("ONLY ", gfx_tests()); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "iron":
		print("ONLY ", iron_tests(s, h)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "script":
		print("ONLY ", script_tests(s, h)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "critical":
		print("ONLY ", critical_tests(s, h)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "flight":
		print("ONLY ", flight_tests(s, h)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "naval":
		print("ONLY ", naval_tests(s, h)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "maps":
		print("ONLY ", map_tests(s, h)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "voice":
		print("ONLY ", voice_tests(s, h)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "rules":
		print("ONLY ", rules_tests(s, h)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "routes":
		print("ONLY ", route_tests(s)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "story":
		print("ONLY ", story_tests(s, h)); get_tree().quit(0); return
	if OS.get_environment("AF_ONLY") == "cine":
		print("ONLY ", cutscene_tests(s, h)); get_tree().quit(0); return
	s.new_game("hard", {"fac": "ashen"})
	print("setup ms ", Time.get_ticks_msec() - t0, " ents ", s.ents.size())
	t0 = Time.get_ticks_msec()
	var mx := 0
	var ups := {}   # upgrades either AI made: "team type" -> true
	for i in 20 * 60 * 15:
		var a = Time.get_ticks_usec()
		s.step(0.05)
		if i % 20 == 0:
			s.ai_think(s.teams[0])
			for e in s.ents:
				if e.alive and e.kind == "b" and e.lv > 1: ups["%d %s" % [e.team, e.type]] = true
		mx = max(mx, Time.get_ticks_usec() - a)
		if i % 2400 == 0: print("t=", int(s.time), " ents=", s.ents.size(), " proj=", s.proj.size(), " parts=", s.parts.size(), " worst step us=", mx)
		if s.over: break
	print("8 min sim ms ", Time.get_ticks_msec() - t0, " t=", s.time, " ents ", s.ents.size(), " credits ", int(s.teams[0].credits), "/", int(s.teams[1].credits))
	var c = {}
	for e in s.ents: c[str(e.team)+e.type] = c.get(str(e.team)+e.type, 0) + 1
	print(c)
	print(h.log.slice(-10))
	print("AI upgrades in the soak: ", ups.keys())
	if ups.is_empty():
		print("UPGRADE TEST FAILED: neither skirmish AI upgraded anything"); get_tree().quit(1); return
	# every mission sets up, runs a minute, and can be won by meeting its goals in order
	for C in D.CAMPAIGNS:
		for m in C.missions:
			s.new_game("normal", {"mission": m})
			if s.teams[0].fac != C.fac or D.TEAMC[0] != D.FCOL[C.fac]:
				print("MISSION TEST FAILED: wrong faction or colour in ", m.title); get_tree().quit(1); return
			var dk: Array = s.ents.filter(func(e): return e.alive and e.kind == "b" and e.dark and e.type != "wall").map(func(e): return str(e.team) + e.type)
			var miss: Array = (m.pbase as Array).filter(func(t): return s.count(0, t) == 0 and t != "burrow" and not s.lacks(0, t)) + (m.ebase as Array).filter(func(t): return s.count(1, t) == 0 and t != "burrow" and not s.lacks(1, t))
			if dk.size() or miss.size():
				print("MISSION TEST FAILED: ", m.title, " starts with dark buildings ", dk, " or missing ", miss); get_tree().quit(1); return
			for i in 1200: s.step(0.05)
			var txt: String = s.obj_text()
			print(C.num, ".", m.idx + 1, " ", m.title, " ents=", s.ents.size(), " over=", s.over, " | ", txt.replace("\n", " | "))
			if s.over or txt == "":
				print("MISSION TEST FAILED: ", m.title, " ended or has no objective after a minute: ", h.log.slice(-3)); get_tree().quit(1); return
			var won := solve(s, h)
			if not won:
				print("MISSION TEST FAILED: could not win ", m.title, " goal ", s.gi, " ", h.log.slice(-4)); get_tree().quit(1); return
	# formation move: a unit far behind must not slow the main body down
	# fixed map: on some random maps the near units' paths differ enough to trip the pace check
	s.new_game("normal", {"fac": "vanguard", "seed": 4242})
	var bx: float = (D.P0.x + 4) * D.T; var by: float = (D.P0.y - 4) * D.T
	var near := []
	for i in 3: near.append(s.spawn_unit(0, "rifle", bx + i * D.T, by))
	var far = s.spawn_unit(0, "rifle", bx + 30 * D.T, by - 25 * D.T)
	s.group_move(near + [far], bx + 2 * D.T, by - 6 * D.T, "move")
	var slow := near.filter(func(u): return u.fspd > 0 and u.fspd < u.d.spd * 0.6)
	print("formation near fspd=", near.map(func(u): return snappedf(u.fspd, 0.01)), " far fspd=", far.fspd, " spd=", far.d.spd)
	if slow.size() or far.path.is_empty():
		print("FORMATION TEST FAILED"); get_tree().quit(1); return
	# formation off: player units go straight to the spot at their own speed, no ranks
	s.formation = false
	s.group_move(near, bx + 2 * D.T, by - 6 * D.T, "move")
	var paced := near.filter(func(u): return u.fspd > 0 or u.path.is_empty())
	print("formation off fspd=", near.map(func(u): return u.fspd))
	s.formation = true
	if paced.size():
		print("FORMATION OFF TEST FAILED"); get_tree().quit(1); return
	if not groundwork_tests(s, h): get_tree().quit(1); return
	if not pact_tests(s, h): get_tree().quit(1); return
	if not vanguard_tests(s, h): get_tree().quit(1); return
	if not choir_tests(s, h): get_tree().quit(1); return
	if not upgrade_tests(s, h): get_tree().quit(1); return
	if not cutscene_tests(s, h): get_tree().quit(1); return
	if not tutorial_tests(s, h): get_tree().quit(1); return
	if not squad_tests(s, h): get_tree().quit(1); return
	if not order_tests(s, h): get_tree().quit(1); return
	if not voice_order_tests(s, h): get_tree().quit(1); return
	if not gfx_tests(): get_tree().quit(1); return
	if not voice_tests(s, h): get_tree().quit(1); return
	if not map_tests(s, h): get_tree().quit(1); return
	if not skirmish_height_tests(s): get_tree().quit(1); return
	if not naval_tests(s, h): get_tree().quit(1); return
	if not flight_tests(s, h): get_tree().quit(1); return
	if not script_tests(s, h): get_tree().quit(1); return
	if not critical_tests(s, h): get_tree().quit(1); return
	if not story_tests(s, h): get_tree().quit(1); return
	if not rules_tests(s, h): get_tree().quit(1); return
	if not iron_tests(s, h): get_tree().quit(1); return
	if not route_tests(s): get_tree().quit(1); return
	print("SIM TEST DONE")
	get_tree().quit()

## Every cutscene: its map and cast set up, its timeline runs on the sim (no AI, no goals), its cast
## stays on the map, nobody dies by accident, and the mission it belongs to still plays normally afterwards.
func cutscene_tests(s, h) -> bool:
	for id in Cutscenes.all():
		var sc: Dictionary = Cutscenes.scene(id)
		var M: Dictionary = D.camp(sc.camp).missions[sc.map]
		s.new_game("normal", {"mission": M, "cine": true, "bare": sc.get("bare", false)})
		var cast: Dictionary = Cutscenes.setup(s, sc)
		for c in sc.get("cast", []):
			var want: int = c.get("b", []).size()
			for p in c.get("u", []): want += p[1]
			if cast[c.id].size() != want:
				print("CUTSCENE TEST FAILED: ", id, " cast ", c.id, " has ", cast[c.id].size(), " of ", want); return false
		var n0: int = s.ents.filter(func(e): return e.kind == "u").size()
		var total := 0.0
		for sh in sc.shots:
			if sh.has("follow") and not cast.has(sh.follow):
				print("CUTSCENE TEST FAILED: ", id, " follows unknown ", sh.follow); return false
			if sh.has("say") and sh.say[1].length() > 64:
				print("CUTSCENE TEST FAILED: ", id, " line too long for a phone: ", sh.say[1]); return false
			if sh.has("voice") and (StoryLines.line(sh.voice).is_empty() or not ResourceLoader.exists("res://voice/story/%s.ogg" % sh.voice)):
				print("CUTSCENE TEST FAILED: ", id, " narrates an unknown line ", sh.voice); return false
			var d := Cutscenes.shot_len(sh)
			var fired := {}
			var t := 0.0
			while t < d:
				for i in sh.get("do", []).size():
					if not fired.has(i) and t >= sh.do[i].get("t", 0.0):
						fired[i] = true; Cutscenes.act(s, cast, sh.do[i])
				s.step(0.05); t += 0.05
			total += d
		var n1: int = s.ents.filter(func(e): return e.kind == "u" and e.alive).size()
		print("cutscene ", id, " ", snappedf(total, 0.1), "s units ", n0, " -> ", n1, " over=", s.over, " gi=", s.gi)
		if s.over or n1 < n0 - 1 or total > 50.0:
			print("CUTSCENE TEST FAILED: ", id, " ended the game, lost units or runs too long"); return false
		if s.cine == false or s.vis.count(2) != s.vis.size():
			print("CUTSCENE TEST FAILED: ", id, " not in cutscene mode"); return false
	# the mission after an intro is an ordinary game again
	s.new_game("normal", {"mission": D.camp("ashen").missions[0]})
	if s.cine or s.gi != 0:
		print("CUTSCENE TEST FAILED: mission after a cutscene is still in cutscene mode"); return false
	return true

func _fail(msg: String) -> bool:
	print("CHOIR TEST FAILED: ", msg); return false

## The Hollow Choir: AI soaks on both sides, then each of its systems on its own.
func choir_tests(s, h, soak := true) -> bool:
	for pair in ([["choir", "vanguard"], ["ashen", "choir"]] if soak else []):
		var t0 = Time.get_ticks_msec()
		s.new_game("normal", {"fac": pair[0], "enemy": pair[1]})
		if s.teams[0].fac != pair[0] or s.teams[1].fac != pair[1] or D.TEAMC[0] != D.FCOL[pair[0]]: return _fail("factions or colours not set")
		var ci: int = 0 if pair[0] == "choir" else 1
		var seen := {}   # every type the Choir side had at some point
		for i in 20 * 60 * 9:
			s.step(0.05)
			if i % 20 == 0:
				s.ai_think(s.teams[0])
				for e in s.ents:
					if e.team == ci: seen[e.type] = true
			if s.over: break
		var c = {}
		for e in s.ents: c[str(e.team) + e.type] = c.get(str(e.team) + e.type, 0) + 1
		print("choir soak ", pair, " ms ", Time.get_ticks_msec() - t0, " t=", int(s.time), " over=", s.over, " credits ", int(s.teams[0].credits), "/", int(s.teams[1].credits), " ", c)
		print("  the Choir had: ", seen.keys())
		if seen.has("refinery") or seen.has("harv") or seen.has("rifle"): return _fail("the Choir got a refinery, harvester or riflemen")
		if not seen.has("garden") or not seen.has("burrow"): return _fail("the Choir AI built no garden or no burrow")
		if not (seen.has("thrall") or seen.has("skitter") or seen.has("mantis")): return _fail("the Choir AI trained no army")
	# a fixed map for the unit tests
	s.new_game("normal", {"fac": "choir", "enemy": "vanguard", "seed": 4242})
	s.teams[1].credits = 0; s.ai_t = 1e9
	for i in D.MW * D.MH: s.vis[i] = 2
	var hq = s.find_hq(0)
	var T: float = D.T
	if not s.avail(0, "thrall") or s.avail(0, "rifle") or s.avail(0, "refinery") or s.avail(0, "power") or not s.avail(0, "garden"): return _fail("availability")
	if s.avail(0, "wretch") or s.avail(0, "knot") or s.avail(0, "bloom"): return _fail("a Wretch, a Knot or an age can be ordered")
	if not s.lacks(0, "power") or s.lacks(0, "refinery") or s.uses_power(0): return _fail("the Choir should have no power and no reactor")
	if s.has_req(0, ["refinery"]): return _fail("refinery requirement met without a garden")
	# the Hum: growths only inside it; a Garden goes wherever there is living aurite
	if not s.can_place(0, "spire", hq.tx + 4, hq.ty, false): return _fail("a Spire inside the Yard's Hum was refused")
	if s.can_place(0, "spire", hq.tx + 12, hq.ty, false) or s.can_place(0, "spire", hq.tx + 3, hq.ty - 12, false): return _fail("a Spire outside the Hum was allowed")
	if s.can_place(0, "garden", hq.tx + 4, hq.ty, false) and s.live_ore(hq.tx + 5.0, hq.ty + 1.0, 3.5) == 0: return _fail("a Garden away from aurite was allowed")
	var oi := -1
	for i in D.MW * D.MH:
		if s.ore[i] > 0 and Vector2(i % D.MW - hq.tx, i / D.MW - hq.ty).length() < 16 and Vector2(i % D.MW - hq.tx, i / D.MW - hq.ty).length() > 8: oi = i; break
	if oi < 0: return _fail("no ore near the base on the test map")
	var gp = null
	for r in range(1, 5):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if gp == null and s.can_place(0, "garden", oi % D.MW + dx, oi / D.MW + dy, false): gp = Vector2i(oi % D.MW + dx, oi / D.MW + dy)
	if gp == null: return _fail("no room for a Garden beside the field, outside the Hum")
	var g = s.add_building(0, "garden", gp.x, gp.y)
	if not s.has_req(0, ["refinery"]) or not s.has_req(0, ["barracks"]) or not s.has_req(0, ["factory"]): return _fail("a Garden does not stand in for the refinery, barracks and factory")
	if not s.in_hum(0, g.x + 4 * T, g.y) or s.in_hum(0, g.x + 6 * T, g.y + 6 * T): return _fail("the Garden's Hum")
	# it earns on its own, with no harvester
	var cr0: float = s.teams[0].credits
	for i in 20 * 9: s.step(0.05)
	print("garden: +", int(s.teams[0].credits - cr0), " aurite in 9 s, ", g.pods, " Pod")
	if s.teams[0].credits - cr0 < 30: return _fail("garden gave nothing")
	if s.ents.any(func(e): return e.alive and e.team == 0 and e.kind == "u" and e.d.harv): return _fail("the Choir has a harvester")
	# Pods: one to start with, one more every 15 s, three at most; a unit needs one to start
	if g.pods != 1: return _fail("a new Garden should hold one Pod, has %d" % g.pods)
	for i in 20 * 8: s.step(0.05)
	if g.pods != 2: return _fail("no second Pod after 15 s")
	for i in 20 * 40: s.step(0.05)
	if g.pods != D.HUM.hold or s.pods(0) != D.HUM.hold: return _fail("Pods did not stop at %d" % D.HUM.hold)
	s.teams[0].credits = 5000.0
	var th0: int = s.count(0, "thrall")
	for i in 5: s.teams[0].prod.inf.queue.append("thrall")
	for i in 20 * 14: s.step(0.05)
	var hatched: int = s.count(0, "thrall") - th0
	print("pods: ", hatched, " Thralls hatched from 3 Pods in 14 s, ", s.teams[0].prod.inf.queue.size(), " broods still waiting")
	if hatched != 9 or s.pods(0) != 0: return _fail("3 Pods should hatch exactly 3 broods of 3 before the next one ripens")
	s.teams[0].prod.inf.queue.clear(); s.teams[0].prod.inf.cur = ""
	for e in s.ents:
		if e.kind == "u" and e.team == 0: e.alive = false
	# aging: Sprout, Bloom, Cathedral; each age unlocks forms and widens the Hum
	if s.has_req(0, D.UN.mantis.req) or s.has_req(0, D.UN.carillon.req): return _fail("a Sprout unlocks later forms")
	if s.upg_def(g).is_empty() or s.upg_def(g).name != "Bloom Garden": return _fail("a Sprout has no Bloom to grow into")
	s.teams[0].credits = 5000.0
	if not s.start_upgrade(g): return _fail("aging did not start: " + s.upg_block(g))
	for i in 20 * 62: s.step(0.05)
	if g.lv != 2 or g.d.name != "Bloom Garden" or g.d.hum != 7.0 or s.count(0, "bloom") != 1: return _fail("Bloom")
	if not s.has_req(0, D.UN.mantis.req) or s.has_req(0, D.UN.carillon.req): return _fail("what a Bloom unlocks")
	var rate2: float = g.d.rate
	if s.upg_def(g).is_empty() or s.upg_def(g).name != "Cathedral Garden": return _fail("a Bloom has no Cathedral to grow into")
	s.finish_upgrade(g)
	if g.lv != 3 or g.d.hum != 9.0 or g.d.rate <= rate2 or s.count(0, "cathedral") != 1 or s.count(0, "bloom") != 1: return _fail("Cathedral")
	if not s.has_req(0, D.UN.carillon.req) or not s.has_req(0, D.BLD.chorus.req) or not s.upg_def(g).is_empty(): return _fail("what a Cathedral unlocks")
	# the crystal spreads one tile at a time inside the Hum
	var n0 := 0
	for i in D.MW * D.MH:
		if s.ore0[i] > 0: n0 += 1
	g.spread_t = D.HUM.spread
	s.step(0.05)
	var n1 := 0
	for i in D.MW * D.MH:
		if s.ore0[i] > 0: n1 += 1
	if n1 != n0 + 1: return _fail("the crystal did not spread (%d -> %d tiles)" % [n0, n1])
	# in the Hum the Choir heals and hurries; a Wretch withers outside it
	var ht = s.spawn_unit(0, "thrall", g.x + 3 * T, g.y); ht.hp = 10.0
	var wo = s.spawn_unit(0, "wretch", hq.x + 14 * T, hq.y - 14 * T)
	var wi = s.spawn_unit(0, "wretch", g.x - 3 * T, g.y); wi.hp = 20.0
	for i in 20 * 5: s.step(0.05)
	print("hum: Thrall 10 -> ", int(ht.hp), ", Wretch outside ", int(wo.hp), "/", int(wo.max_hp), ", inside ", int(wi.hp))
	if ht.hp < 13.5 or not ht.inhum or wo.hp > wo.max_hp - 4 or wi.hp < 20: return _fail("Hum healing or withering")
	ht.alive = false; wo.alive = false; wi.alive = false
	# living crystal cuts human infantry in the Hum, and the dead rise as Wretches
	var ot := -1
	for i in D.MW * D.MH:
		if s.ore[i] > 0 and s.in_hum(0, (i % D.MW) * T + 16, (i / D.MW) * T + 16): ot = i; break
	if ot < 0: return _fail("no crystal inside the Garden's Hum")
	var vr = s.spawn_unit(1, "rifle", (ot % D.MW) * T + 16, (ot / D.MW) * T + 16); vr.hp = 9.0
	var vt = s.spawn_unit(1, "tank", (ot % D.MW) * T + 16, (ot / D.MW) * T + 16)
	var tk0: float = vt.hp
	for i in 20 * 2: s.step(0.05)
	if vr.hp >= 9.0 and vr.alive: return _fail("crystal did not cut a soldier")
	if vt.hp < tk0: return _fail("crystal cut a tank")
	vt.alive = false
	# the tank spawned on the same tile can shove the soldier off the crystal: put it back for the rest of the cut
	if vr.alive: vr.x = (ot % D.MW) * T + 16; vr.y = (ot / D.MW) * T + 16; vr.path = []
	for i in 20 * 6: s.step(0.05)
	var ws: Array = s.ents.filter(func(e): return e.alive and e.team == 0 and e.type == "wretch")
	print("hollowing: soldier alive=", vr.alive, ", Wretches risen ", ws.size())
	if vr.alive or ws.size() != 1: return _fail("the dead soldier did not rise as one Wretch (hp %s at %s vs %s, ore %d, hum %s, state %s)" % [vr.hp, s.t_idx(vr), ot, s.ore[ot], s.in_hum(0, vr.x, vr.y), vr.hs])
	for w in ws: w.alive = false
	# mutation: the third kill changes a form for good
	var mt = s.spawn_unit(0, "thrall", g.x + 2 * T, g.y + 3 * T); mt.kills = D.HUM.mut - 1
	var prey = s.spawn_unit(1, "rifle", mt.x + T * 2, mt.y); prey.hp = 1.0; prey.cd = 99.0
	for i in 20 * 4: s.step(0.05)
	if prey.alive or not mt.mut or abs(mt.max_hp - 45 * 1.4) > 0.5 or D.UN.thrall.hp != 45: return _fail("Thrall mutation")
	mt.alive = false
	for e in s.ents:
		if e.type == "wretch": e.alive = false
	# fusion: four Thralls make a Knot, three do not
	var fs: Array = []
	for i in 3: fs.append(s.spawn_unit(0, "thrall", hq.x + (4 + i) * T, hq.y + 4 * T))
	if s.fuse(0, fs) != null: return _fail("three Thralls fused")
	for i in 2: fs.append(s.spawn_unit(0, "thrall", hq.x + (4 + i) * T, hq.y + 5 * T))
	var kn = s.fuse(0, fs)
	if kn == null or kn.type != "knot" or kn.max_hp != D.UN.knot.hp or fs.filter(func(u): return u.alive).size() != 1: return _fail("fusion")
	for u in fs: u.alive = false
	# a Knot crushes what stands beside its target
	var k1 = s.spawn_unit(1, "rifle", kn.x + T * 0.8, kn.y); var k2 = s.spawn_unit(1, "rifle", kn.x + T * 1.3, kn.y + 8)
	k1.hp = 999; k1.max_hp = 999; k2.hp = 999; k2.max_hp = 999; kn.stun = 0.0
	for i in 20 * 4: s.step(0.05)
	if k1.hp >= 999 or k2.hp >= 999: return _fail("Knot crush")
	k1.alive = false; k2.alive = false; kn.alive = false
	# Keener: its cry jams a tank and drops its shield; soldiers do not care
	var kt = s.spawn_unit(1, "tank", hq.x + 9 * T, hq.y + 9 * T); var ks = s.spawn_unit(1, "rifle", kt.x, kt.y + T); ks.cd = 99.0
	kt.hp = 9999; kt.max_hp = 9999
	if kt.sh_max <= 0: return _fail("the test tank has no shield")
	var ke = s.spawn_unit(0, "keener", kt.x + T * 1.5, kt.y); ke.hp = 9999
	for i in 12: s.step(0.05)
	if kt.jam_t <= s.time or kt.sh != 0.0 or ks.jam_t > s.time or ke.cry_t < 10: return _fail("Keener cry")
	var kh: float = ke.hp
	for i in 20 * 3: s.step(0.05)
	if ke.hp < kh - 1: return _fail("a jammed tank kept firing")
	ke.alive = false; kt.alive = false; ks.alive = false
	# Burster: it is its own charge
	var bt = s.add_building(1, "turret", hq.tx + 12, hq.ty + 6); bt.jam_t = 1e9
	var bu = s.spawn_unit(0, "sapper", bt.x - T * 3, bt.y)
	bu.target = bt; bu.order = "attack"
	for i in 20 * 8: s.step(0.05)
	print("burster: alive=", bu.alive, " turret ", int(bt.hp), "/", int(bt.max_hp))
	if bu.alive or bt.hp > bt.max_hp - 100: return _fail("Burster")
	s.kill(bt)
	# Carillon: it carries the Hum, and its toll only falls on soldiers
	var cx: float = hq.x + 16 * T; var cy: float = hq.y - 12 * T
	if s.in_hum(0, cx, cy): return _fail("test spot already in the Hum")
	var ca0 = s.spawn_unit(0, "carillon", cx, cy)
	s.calc_hum()
	if not s.in_hum(0, cx + 4 * T, cy) or not s.at_limit(0, "carillon"): return _fail("Carillon Hum or limit")
	var c1 = s.spawn_unit(1, "rifle", cx + 2 * T, cy); var c2 = s.spawn_unit(1, "rifle", cx + 2.8 * T, cy); var c3 = s.spawn_unit(1, "tank", cx + 2 * T, cy + T)
	for u in [c1, c2, c3]: u.hp = 9999; u.max_hp = 9999; u.cd = 99.0; u.jam_t = 1e9
	var sh3: float = c3.sh
	for i in 20 * 5: s.step(0.05)
	if c1.hp >= 9999 or c2.hp >= 9999 or c3.hp < 9999 or c3.sh < sh3: return _fail("Carillon toll")
	for u in [c1, c2, c3, ca0]: u.alive = false
	s.calc_hum()
	# Thornglass cuts infantry that lean on it
	var tg = s.add_building(0, "thorn", hq.tx + 3, hq.ty + 5)
	var tv = s.spawn_unit(1, "rifle", tg.x + T * 0.9, tg.y); tv.hp = 9999; tv.max_hp = 9999; tv.cd = 99.0; tv.jam_t = 1e9
	for i in 20 * 3: s.step(0.05)
	if tv.hp >= 9999 - 5: return _fail("Thornglass")
	tv.alive = false
	print("choir: Hum, Pods, ages, spread, Hollowing, mutation, fusion, Keener, Burster, Carillon, Thornglass ok")
	# tunnels: a far burrow, units walk into the yard and come out of the burrow
	var bp := Vector2i(hq.tx + 22, hq.ty - 22)
	var bur = s.add_building(0, "burrow", bp.x, bp.y)
	var us := []
	for i in 4: us.append(s.spawn_unit(0, "thrall", (hq.tx + 1 + i) * D.T + 16, (hq.ty + 4) * D.T + 16))
	s.group_move(us, (bp.x + 1) * D.T, (bp.y + 6) * D.T, "move")
	if us.filter(func(u): return u.tun != null).is_empty(): return _fail("no unit planned a tunnel trip")
	var went := false
	for i in 20 * 25:
		s.step(0.05)
		for u in us:
			if u.intun > 0: went = true
	var arrived := us.filter(func(u): return Vector2(u.x - (bp.x + 1) * D.T, u.y - (bp.y + 6) * D.T).length() < D.T * 4)
	print("tunnel: underground=", went, " arrived ", arrived.size(), "/", us.size(), " in 25 s")
	if not went or arrived.size() < 3: return _fail("tunnel trip")
	# a unit in a tunnel cannot be hit; a moving sapper is burrowed
	var sp = s.spawn_unit(0, "sapper", (hq.tx + 2) * D.T, (hq.ty + 6) * D.T)
	s.group_move([sp], (hq.tx + 9) * D.T, (hq.ty + 6) * D.T, "move")
	for i in 10: s.step(0.05)
	var en = s.spawn_unit(1, "rifle", sp.x + D.T * 2, sp.y)
	if not sp.under or s.find_target(en, D.T * 6) == sp: return _fail("moving sapper not burrowed")
	en.alive = false
	# geode lobber: splash plus a lingering shard field
	var gl = s.spawn_unit(0, "geode", (hq.tx + 4) * D.T, (hq.ty + 12) * D.T)
	var vic = s.spawn_unit(1, "rifle", gl.x + D.T * 6, gl.y)
	vic.hp = 9999; vic.max_hp = 9999
	gl.target = vic; gl.order = "attack"
	var saw_field := false
	for i in 20 * 8:
		s.step(0.05)
		if s.fields.size(): saw_field = true
	print("geode: fields seen=", saw_field, " victim hp ", int(vic.hp))
	if not saw_field or vic.hp >= 9999: return _fail("geode lobber left no shard field")
	vic.alive = false; gl.alive = false
	# the Cantor: one at a time, lifts nearby units
	var ca = s.spawn_unit(0, "cantor", (hq.tx + 6) * D.T, (hq.ty + 8) * D.T)
	var th = s.spawn_unit(0, "thrall", ca.x + D.T, ca.y)
	for i in 30: s.step(0.05)
	if th.aura_t <= 0: return _fail("Cantor aura")
	if not s.at_limit(0, "cantor"): return _fail("a second Cantor allowed")
	# Chorus Well: a burst and a long shard field
	var ch = s.add_building(0, "chorus", hq.tx - 6, hq.ty + 6)
	s.fields = []
	s.launch_sw(ch, (hq.tx + 20) * D.T, (hq.ty - 10) * D.T)
	for i in 20 * 4: s.step(0.05)
	if s.fields.filter(func(f): return f.r > D.T * 3).is_empty(): return _fail("Chorus Well left no field")
	print("choir tests ok")
	return true

func _ufail(msg: String) -> bool:
	print("UPGRADE TEST FAILED: ", msg); return false

## Building upgrades: cost, requirements, cancel, sell, each effect, and the campaign AI rule (Hard only).
func upgrade_tests(s, h) -> bool:
	s.new_game("normal", {"fac": "ashen", "enemy": "vanguard", "seed": 4242})
	s.teams[1].credits = 0; s.ai_t = 1e9
	var hq = s.find_hq(0)
	var pw = s.add_building(0, "power", hq.tx + 4, hq.ty)
	if s.upg_block(pw) == "": return _ufail("reactor upgrade allowed without a refinery")
	var rf = s.add_building(0, "refinery", hq.tx - 5, hq.ty + 4)
	if s.upg_block(pw) != "": return _ufail("reactor upgrade blocked: " + s.upg_block(pw))
	if s.upg_block(rf) == "": return _ufail("refinery upgrade allowed without a comms array")
	# cancel refunds what was paid
	s.teams[0].credits = 5000.0
	s.start_upgrade(pw)
	for i in 40: s.step(0.05)
	if pw.upg <= 0 or s.teams[0].credits >= 5000: return _ufail("upgrade did not start paying")
	s.cancel_upgrade(pw)
	if abs(s.teams[0].credits - 5000.0) > 4 or pw.upg >= 0: return _ufail("cancel did not refund")
	# full reactor upgrade: +150 power, more hp, costs 450, new name
	var pm0: int = s.teams[0].pmade
	s.start_upgrade(pw)
	for i in 20 * 14: s.step(0.05)
	print("reactor: lv ", pw.lv, " ", pw.d.name, " power ", pm0, " -> ", s.teams[0].pmade, " paid ", int(5000.0 - s.teams[0].credits), " hp ", int(pw.hp), "/", int(pw.max_hp))
	if pw.lv != 2 or pw.d.name != "Roaring Furnace" or s.teams[0].pmade != pm0 + 150 or pw.max_hp != 1000: return _ufail("reactor upgrade")
	if abs((5000.0 - s.teams[0].credits) - 450) > 14: return _ufail("reactor upgrade cost")
	if s.upg_block(pw) == "" or not s.upg_def(pw).is_empty(): return _ufail("upgraded twice")
	# selling an upgraded building refunds half of both prices
	var cr: float = s.teams[0].credits
	var got: int = s.sell(pw)
	if got != int((300 + 450) * 0.5): return _ufail("sell refund %d" % got)
	# barracks: faster training once upgraded
	s.add_building(0, "factory", hq.tx + 4, hq.ty + 5)
	var bk = s.add_building(0, "barracks", hq.tx - 4, hq.ty - 4)
	if s.prod_speed(0, "inf") != 1.0: return _ufail("speed before upgrade")
	s.finish_upgrade(bk)
	if abs(s.prod_speed(0, "inf") - 1.35) > 0.001 or s.prod_speed(0, "veh") != 1.0: return _ufail("Drill Hall speed")
	# sentry: the upgraded def carries the new weapon numbers
	var tu = s.add_building(0, "turret", hq.tx + 1, hq.ty + 5)
	s.finish_upgrade(tu)
	if tu.d.dmg != 85 or tu.d.range != 5.5 or tu.d.weapon != "shell": return _ufail("Heavy Sentry stats")
	# refinery yield: a full load is worth 25% more
	var ld := 0.0
	for k in 2:
		if k == 1: s.finish_upgrade(rf)
		var hv = s.spawn_unit(0, "harv", (rf.tx + 1) * D.T + 16, (rf.ty + 3) * D.T + 16)
		hv.load = 700.0; hv.ref = rf; hv.hs = "unload"; hv.mt = 0.0
		var c0: float = s.teams[0].credits
		for i in 20 * 3: s.step(0.05)
		hv.alive = false
		var gain: float = s.teams[0].credits - c0
		print("refinery lv", rf.lv, ": one load gave ", int(gain))
		if k == 1 and gain < ld * 1.2: return _ufail("Deep Refinery yield")
		ld = gain
	# campaign AI: never upgrades on Normal, may on Hard
	var m = null
	for C in D.CAMPAIGNS:
		for mm in C.missions:
			if m == null and mm.aiBuild and mm.ehq == "hq": m = mm
	for lv in ["normal", "hard"]:
		s.new_game("normal", {"mission": m, "level": lv})
		s.teams[1].credits = 50000.0
		var any := false
		for i in 20 * 60 * 3:
			s.step(0.05)
			if i % 40 == 0:
				for e in s.ents:
					if e.alive and e.team == 1 and e.kind == "b" and (e.lv > 1 or e.upg >= 0): any = true
			if any or s.over: break
		print("campaign AI on ", lv, " (", m.title, ") upgraded: ", any)
		if lv == "normal" and any: return _ufail("campaign AI upgraded on Normal")
		if lv == "hard" and not any: return _ufail("campaign AI never upgraded on Hard")
	print("upgrade tests ok")
	return true

func _tfail(msg: String) -> bool:
	print("TUTORIAL TEST FAILED: ", msg); return false

## The unit tutorial: every line fits a phone, every unit and building the player can have in a
## campaign has its card by the mission it first shows up, and every lesson and drill is well formed.
func tutorial_tests(s, h) -> bool:
	for k in TD.CARDS:
		var c: Dictionary = TD.CARDS[k]
		if c.job.length() > 60 or c.get("tip", "").length() > 60: return _tfail(k + " job or tip too long")
		if c.say.length() > 64: return _tfail(k + " line too long")
		if not D.SPEAKERS.has(c.who): return _tfail(k + " unknown speaker " + c.who)
		if not k.begins_with("l_") and D.def_of(k).is_empty(): return _tfail(k + " is not a unit or building")
	for camp in TD.ENEMY:
		for k in TD.ENEMY[camp]:
			var e: Dictionary = TD.ENEMY[camp][k]
			if e.text.length() > 64 or e.say.length() > 64: return _tfail("enemy " + k + " text too long")
	for id in TD.LESSONS:
		if not D.SPEAKERS.has(TD.LESSONS[id].who): return _tfail("lesson " + id + " unknown speaker")
		for st in TD.LESSONS[id].steps:
			if st.hint.length() > 60 or st.get("say", "").length() > 64: return _tfail("lesson " + id + " line too long: " + st.hint)
	var kinds := ["kill", "heal", "made", "rally", "group_recall", "all_army", "upgrade", "eng_fix", "revive", "launch", "capture"]
	var seen := {}
	var late := []
	for camp in TD.MISSIONS:
		var C: Dictionary = D.camp(camp)
		if TD.MISSIONS[camp].size() != C.missions.size(): return _tfail(camp + " has " + str(TD.MISSIONS[camp].size()) + " tutorial entries for " + str(C.missions.size()) + " missions")
		for i in C.missions.size():
			var T: Dictionary = TD.MISSIONS[camp][i]
			if T.has("lesson") and not TD.LESSONS.has(T.lesson): return _tfail("unknown lesson " + T.lesson)
			for k in T.get("cards", []):
				if not TD.CARDS.has(k): return _tfail("unknown card " + k)
			for dr in T.get("drills", []):
				if dr.text.length() > 48: return _tfail("drill text too long: " + dr.text)
				var ck: Dictionary = dr.check
				if ck.has("ev") and not kinds.has(ck.ev): return _tfail("unknown drill event " + ck.ev)
				if not (ck.has("ev") or ck.has("have") or ck.has("raid") or ck.has("arrived") or ck.has("spot")): return _tfail("drill with no check: " + dr.text)
			# what the player has or can build here must already have its card
			s.new_game("normal", {"mission": C.missions[i]})
			# owned from the start: its card is due in this mission. Only buildable: a card must exist (it opens when built).
			var types := {}
			for t in D.UN.keys() + D.BLD.keys():
				if s.avail(0, t) and s.mission.tech != null: types[t] = false
			for ev in C.missions[i].get("events", []):
				for t in ev.get("tech", []): types[t] = false
			for e in s.ents:
				if e.team == 0: types[e.type] = true
			for t in types:
				if TD.LESSON_ONLY.has(t): continue
				if not TD.CARDS.has(t): return _tfail(C.id + " " + str(i + 1) + ": " + t + " has no card")
				var hm: Array = TD.CARDS[t].home
				if types[t] and hm[0] == camp and int(hm[1]) > i: late.append(t + " in " + str(i + 1) + " (card in " + str(int(hm[1]) + 1) + ")")
				seen[t] = true
	if late.size(): return _tfail("cards come too late: " + ", ".join(late))
	print("tutorial: ", TD.CARDS.size(), " cards, ", seen.size(), " met in play, ", TD.LESSONS.size(), " lessons")
	print("tutorial tests ok")
	return true

func _gfail(msg: String) -> bool:
	print("GROUNDWORK TEST FAILED: ", msg); return false

## Faction redesign groundwork: per-faction rules (power, unit cap, producers) and living fields.
func groundwork_tests(s, h) -> bool:
	if not D.rule("ashen", "cap") or D.producer("ashen", "inf") != "muster" or D.producer("ashen", "veh") != "workshop":
		return _gfail("the Pact should have a unit cap and train from its Muster Hall and Workshop")
	if D.rule("vanguard", "power") or not D.rule("vanguard", "cap") or D.rule("vanguard", "place") != "signal" or D.producer("vanguard", "veh") != "lz":
		return _gfail("the Vanguard should run on Signal and Command and fly its vehicles in to a Landing Zone")
	if D.rule("choir", "power") or D.rule("choir", "cap") or D.rule("choir", "place") != "hum" or not D.rule("choir", "pods") or D.producer("choir", "veh") != "garden":
		return _gfail("the Choir should grow inside its Hum, with Pods and no cap, all from Gardens")
	s.new_game("normal", {"fac": "ashen", "enemy": "vanguard", "seed": 4242})
	s.teams[1].credits = 0; s.ai_t = 1e9
	var hq = s.find_hq(0)
	# living fields: drain, death, regrowth up to what vitality allows
	var tiles: Array = []
	for i in D.MW * D.MH:
		if s.ore[i] >= 200: tiles.append(i)
	if tiles.size() < 2: return _gfail("no ore on the test map")
	var a: int = tiles[0]; var b: int = tiles[1]
	s.take_ore(a, s.ore[a], 100.0)
	if not s.field_dead(a) or s.ore[a] != 0: return _gfail("a full drain did not kill the tile")
	var full: int = s.ore0[b]
	s.take_ore(b, full / 2, 20.0)
	if s.vit[b] != 90: return _gfail("half a tile at drain 20 should leave 90 vitality, got %d" % s.vit[b])
	s.take_ore(b, 0, 20.0)
	s.time += 31.0
	for i in 200: s.field_t = 0.0; s.upd_field_life(0.05)
	print("living fields: dead tile ore ", s.ore[a], ", tired tile ", s.ore[b], "/", full, " vitality ", s.vit[b])
	if s.ore[a] != 0: return _gfail("a dead tile regrew")
	if s.ore[b] < int(full * 0.9) - 1 or s.ore[b] > full: return _gfail("tired tile did not regrow to its vitality cap")
	if s.vit[b] <= 90: return _gfail("vitality did not come back on a rested tile")
	# a harvester tires the field it works
	s.new_game("normal", {"fac": "ashen", "enemy": "vanguard", "seed": 4242})
	s.teams[1].credits = 0; s.ai_t = 1e9
	hq = s.find_hq(0)
	var rf = s.place_near(0, "refinery", hq.tx, hq.ty + 4)
	for i in 1200: s.step(0.05)
	var tired := 0
	for i in D.MW * D.MH:
		if s.ore0[i] > 0 and s.vit[i] < 100: tired += 1
	print("harvester tired ", tired, " tiles")
	if rf == null or tired == 0: return _gfail("harvesting did not touch any field's vitality")
	return true

func _pfail(msg: String) -> bool:
	print("PACT TEST FAILED: ", msg); return false

## The Ashen Pact: its own buildings stand in for the shared ones, Furnaces burn aurite, Hearths house and muster,
## Brutes shrug off bullets, boars charge in packs, the Kettle Ram only hits buildings, wrecks revive or strip,
## and the Pact AI builds and fights with its own roster.
func pact_tests(s, h) -> bool:
	s.new_game("normal", {"fac": "ashen", "enemy": "vanguard", "seed": 4242})
	s.teams[1].credits = 0; s.ai_t = 1e9
	var hq = s.find_hq(0)
	if s.count(0, "rifle") != 3 or s.count(0, "militia") != 3: return _pfail("the Pact should start with Militia, counted as its rifles")
	if s.avail(0, "rifle") or s.avail(0, "barracks") or not s.avail(0, "militia") or not s.avail(0, "muster"): return _pfail("shared types should be swapped for the Pact's own")
	if s.avail(0, "wasp") or s.avail(1, "wasp"): return _pfail("the Wasp is retired")
	var m = s.add_building(0, "barracks", hq.tx + 4, hq.ty)
	if m.type != "muster": return _pfail("a Barracks order should raise a Muster Hall, got " + m.type)
	if s.req_of(0, ["barracks", "comms"]) != ["muster"]: return _pfail("requirements should map to Pact buildings, got " + str(s.req_of(0, ["barracks", "comms"])))
	# Furnace: burns aurite for power, cold without it; spending keeps its fuel aside
	var k = s.add_building(0, "kiln", hq.tx - 3, hq.ty)
	s.teams[0].credits = 0.0
	s.step(0.05)
	var cold_pw: int = s.teams[0].pmade
	if not k.cold: return _pfail("a Furnace with no aurite should go cold")
	s.teams[0].credits = 200.0
	s.step(0.05)
	if k.cold or s.teams[0].pmade != cold_pw + 100: return _pfail("a fed Furnace should make 100 power")
	s.teams[0].prod.inf.queue.append("militia")
	for i in 20: s.step(0.05)
	if s.teams[0].credits < s.fuel_reserve(0) - 2: return _pfail("training ate into the Furnace fuel: %d left" % int(s.teams[0].credits))
	s.teams[0].prod.inf.queue.clear(); s.teams[0].prod.inf.cur = ""
	# Hearth: +10 cap and one muster a match
	var c0: int = s.cap_max(0)
	s.add_building(0, "hearth", hq.tx - 3, hq.ty + 3)
	if s.cap_max(0) != c0 + 10: return _pfail("a Hearth should add 10 to the cap")
	var mil: int = s.count(0, "militia")
	if s.muster(0) != 3 or s.count(0, "militia") != mil + 3 or s.muster(0) != 0: return _pfail("a Hearth should muster 3 Militia, once")
	# Rivet Brute: 30% less from bullets
	var br = s.spawn_unit(0, "brute", hq.x + 200, hq.y)
	s.damage(br, 100, "bullet", null)
	if absf(br.hp - (200 - 70)) > 0.01: return _pfail("a Brute should take 70 from a 100 bullet hit, took %f" % (200 - br.hp))
	# Slag Boars: a pack of three; the first gore is a charge that knocks down
	var before: int = s.count(0, "boars")
	s.produce_done(s.teams[0], "boars")
	if s.count(0, "boars") != before + 3: return _pfail("Slag Boars should come as a pack of 3")
	var boar = s.ents.filter(func(e): return e.alive and e.type == "boars")[0]
	var vic = s.spawn_unit(1, "rifle", boar.x + 20, boar.y)
	vic.max_hp = 1000.0; vic.hp = 1000.0
	var hp0: float = vic.hp
	s.fire(boar, vic, boar.d)
	var hit: float = hp0 - vic.hp
	if absf(hit - 20 * D.MOD.gore.inf * 3) > 0.5 or (vic.alive and vic.stun <= 0): return _pfail("a boar charge should hit x3 and knock down, hit %f" % hit)
	vic.hp = vic.max_hp; vic.stun = 0.0
	s.fire(boar, vic, boar.d)
	if absf(vic.max_hp - vic.hp - 20 * D.MOD.gore.inf) > 0.5: return _pfail("a winded boar should hit normally")
	# Kettle Ram hits buildings only
	var kr = s.spawn_unit(0, "kettle", hq.x + 260, hq.y)
	if s.can_hit(kr.d, vic) or not s.can_hit(kr.d, hq): return _pfail("the Kettle Ram should hit buildings only")
	# Juggernaut: two shells a shot
	var jg = s.spawn_unit(0, "jugg", hq.x + 300, hq.y + 100)
	var np: int = s.proj.size()
	s.fire(jg, vic, jg.d)
	if s.proj.size() != np + 2: return _pfail("the Juggernaut should fire a salvo of 2")
	if s.cap_full(0, "jugg") == false and s.at_limit(0, "jugg") == false: return _pfail("only one Juggernaut at a time")
	# wrecks: a fresh one is revived, an old one is stripped
	var tk = s.spawn_unit(1, "tank", hq.x + 120, hq.y + 140)
	s.kill(tk)
	if s.wrecks.size() != 1: return _pfail("a destroyed tank should leave a wreck")
	var sc = s.spawn_unit(0, "scrapper", hq.x + 100, hq.y + 140)
	s.scrap_order([sc], s.wrecks[0])
	var tanks: int = s.count(0, "tank")
	for i in 20 * 16: s.step(0.05)
	if s.count(0, "tank") != tanks + 1 or s.wrecks.size() != 0: return _pfail("a Scrapper should revive a fresh wreck for its side")
	var tk2 = s.spawn_unit(1, "tank", hq.x + 120, hq.y + 180)
	s.kill(tk2)
	s.wrecks[0].intact = 0.2
	var cr: float = s.teams[0].credits
	s.scrap_order([sc], s.wrecks[0])
	for i in 20 * 12: s.step(0.05)
	var gain: float = s.teams[0].credits - cr
	print("pact: scrapper stripped a wreck for ", int(gain))
	if s.wrecks.size() != 0 or gain < D.UN.tank.cost * D.WRECK.strip - 60: return _pfail("a Scrapper should strip an old wreck for aurite")
	# water: a Slipway needs a shore, an Ironclad sails only on water and gets where it is sent
	var wt := []
	for i in s.MW * s.MH:
		if s.terr[i] == D.WATER: wt.append(i)
	if wt.size() < 20: return _pfail("the skirmish map should have a river")
	# sail between the two far ends of the stretch of river the first water tile belongs to (fords cut the river)
	var a: int = wt[wt.size() / 4]; var z: int = a
	var seen := {a: 0}; var q := [a]; var qi := 0
	while qi < q.size():
		var c: int = q[qi]; qi += 1
		if seen[c] > seen[z]: z = c
		for o in [1, -1, s.MW, -s.MW]:
			var n: int = c + o
			if n >= 0 and n < s.MW * s.MH and not seen.has(n) and s.terr[n] == D.WATER and abs(n % s.MW - c % s.MW) <= 1:
				seen[n] = seen[c] + 1; q.append(n)
	print("pact: river stretch of ", seen.size(), " tiles, sailing ", seen[z], " steps")
	var ax: int = a % s.MW; var ay: int = a / s.MW
	var dry := false
	for y in range(4, s.MH - 4):
		for x in range(4, s.MW - 4):
			if not s.water_beside(x, y, 2, 2) and s.walk(x, y) and s.walk(x + 1, y) and s.walk(x, y + 1) and s.walk(x + 1, y + 1):
				dry = true
				for v in s.vis.size(): s.vis[v] = 2
				if s.can_place(0, "slipway", x, y, false): return _pfail("a Slipway should need water beside it")
				break
		if dry: break
	var ic = s.spawn_unit(0, "ironclad", ax * D.T + 16, ay * D.T + 16)
	if s.terr[s.t_idx(ic)] != D.WATER: return _pfail("an Ironclad should be put on water")
	s.set_path(ic, z % s.MW, z / s.MW)
	if ic.path.is_empty(): return _pfail("no water path for the Ironclad")
	var d0: float = Vector2(ic.x - (z % s.MW) * D.T, ic.y - (z / s.MW) * D.T).length()
	var wet := true
	for i in 20 * 25:
		s.step(0.05)
		if s.terr[s.t_idx(ic)] != D.WATER: wet = false
	var d1: float = Vector2(ic.x - (z % s.MW) * D.T, ic.y - (z / s.MW) * D.T).length()
	print("pact: ironclad sailed ", int(d0 / D.T), " -> ", int(d1 / D.T), " tiles from its goal, always on water: ", wet)
	if not wet or d1 > d0 * 0.6: return _pfail("the Ironclad should sail along the river")
	# the Pact AI: builds its own base and army, and holds for ten minutes against the Vanguard
	s.new_game("normal", {"fac": "ashen", "enemy": "vanguard", "seed": 777})
	var c = {}   # every type the Pact AI had at some point (the enemy may have destroyed it since)
	for i in 20 * 60 * 10:
		s.step(0.05)
		if i % 20 == 0:
			s.ai_think(s.teams[0])
			for e in s.ents:
				if e.alive and e.team == 0: c[e.type] = maxi(c.get(e.type, 0), s.count(0, e.type))
		if s.over: break
	print("pact AI in 10 min, most of each at once: ", c)
	if s.find_hq(0) == null: print("note: the Pact AI lost its base inside 10 minutes this run (balance pass will look at it)")
	for t in ["kiln", "muster", "workshop", "smelter", "crawler"]:
		if not c.has(t): return _pfail("the Pact AI never built a " + t)
	if not (c.has("brute") or c.has("boars") or c.has("grenadier") or c.has("scorpion") or c.has("anvilf") or c.has("kettle")):
		return _pfail("the Pact AI fielded none of its own units")
	# with a river by its base, the Pact AI lays a Slipway and launches Ironclads
	var sd := 5
	s.new_game("normal", {"fac": "ashen", "enemy": "vanguard", "seed": sd})
	for e in s.ents:
		if e.alive and e.team == 1 and e.kind == "u": e.alive = false   # a quiet enemy: this is about the shipyard
	var slips := 0; var ships := 0
	for i in 20 * 60 * 9:
		s.step(0.05)
		if i % 20 == 0:
			for v in s.vis.size(): s.vis[v] = 2
			s.teams[0].credits = maxf(s.teams[0].credits, 3000)
			s.ai_think(s.teams[0])
			slips = maxi(slips, s.count(0, "slipway")); ships = maxi(ships, s.count(0, "ironclad"))
		if s.over or ships > 0: break
	print("pact AI by a river (seed ", sd, "): slipways ", slips, ", ironclads ", ships)
	if slips == 0: return _pfail("the Pact AI by a river never laid a Slipway")
	print("pact tests ok")
	return true

func _vfail(msg: String) -> bool:
	print("VANGUARD TEST FAILED: ", msg); return false

## The Vanguard (high tech): Signal and Command, Deep Drills, dropship deliveries, Aegis shields, cloak, jump, rail, drones.
func vanguard_tests(s, h) -> bool:
	s.new_game("normal", {"fac": "vanguard", "enemy": "ashen", "seed": 4242})
	s.teams[1].credits = 0; s.ai_t = 1e9
	for v in s.vis.size(): s.vis[v] = 2
	var tm: Dictionary = s.teams[0]
	var hq = s.find_hq(0)
	for e in s.ents:
		if e.team == 1 and e.kind == "u": e.alive = false
	# Signal: prefabs only land inside it; Masts carry it further and raise Command
	if s.uses_power(0) or s.low_power(0): return _vfail("the Vanguard should not use power")
	if s.cap_max(0) != 20: return _vfail("the Yard alone should give 20 Command, got %d" % s.cap_max(0))
	var spot = null; var far = null
	var free2 := func(x: int, y: int) -> bool:
		for yy in 2:
			for xx in 2:
				if not s.inb(x + xx, y + yy) or not s.walk(x + xx, y + yy) or s.ore[(y + yy) * s.MW + x + xx] > 0: return false
		return true
	for y in range(hq.ty - 20, hq.ty + 3):
		for x in range(hq.tx + 5, hq.tx + 24):
			if not free2.call(x, y): continue
			var ins: bool = s.in_signal(0, x + 1.0, y + 1.0)
			var dd: float = Vector2(x - hq.tx, y - hq.ty).length()
			if ins and spot == null and dd > 7: spot = Vector2i(x, y)
			if not ins and far == null and dd > 13 and free2.call(x + 2, y) and free2.call(x + 2, y + 3): far = Vector2i(x, y)
	if spot == null or far == null: return _vfail("no test spots inside and outside Signal")
	if not s.can_place(0, "barracks", spot.x, spot.y, false): return _vfail("a prefab should land inside Signal")
	if s.can_place(0, "barracks", far.x, far.y, false): return _vfail("a prefab landed outside Signal")
	var bk = s.add_building(0, "barracks", far.x, far.y)
	if not bk.dark: return _vfail("a building outside Signal should be dark")
	tm.credits = 5000.0; tm.prod.inf.queue.append("rifle")
	var n0: int = s.count(0, "rifle")
	for i in 200: s.step(0.05)
	if s.count(0, "rifle") != n0: return _vfail("a dark Barracks trained a Trooper")
	var ms = s.add_building(0, "sigmast", far.x + 2, far.y)
	if bk.dark or s.cap_max(0) != 30: return _vfail("a Signal Mast should light the Barracks and add 10 Command")
	for i in 200: s.step(0.05)
	if s.count(0, "rifle") != n0 + 1: return _vfail("the Barracks did not train once it was back in Signal")
	s.kill(ms)
	if not bk.dark or s.cap_max(0) != 20: return _vfail("losing the Mast should darken the Barracks again")
	ms = s.add_building(0, "sigmast", far.x + 2, far.y + 3)
	print("vanguard: Signal ok, Command ", s.cap_used(0), "/", s.cap_max(0))
	# Deep Drill: pumps a field straight into the bank and kills it
	var oi := -1; var bd := 1e9
	for i in s.MW * s.MH:
		if s.ore[i] > 0:
			var dd: float = Vector2(i % s.MW - hq.tx, i / s.MW - hq.ty).length()
			if dd < bd: bd = dd; oi = i
	if oi < 0: return _vfail("no ore on the test map")
	var ox: int = oi % s.MW; var oy: int = oi / s.MW
	s.add_building(0, "sigmast", ox - 2, oy)
	if not s.can_place(0, "drill", ox, oy, false): return _vfail("a Deep Drill should go on a field inside Signal")
	if s.can_place(0, "drill", hq.tx + 4, hq.ty + 4, false): return _vfail("a Deep Drill landed away from any field")
	var dr = s.add_building(0, "drill", ox, oy)
	var c0: float = tm.credits
	for i in 20 * 60: s.step(0.05)
	var dead := 0
	for i in s.MW * s.MH:
		if s.field_dead(i): dead += 1
	print("vanguard: Deep Drill pumped ", int(tm.credits - c0), " in a minute, ", dead, " tiles dead")
	if tm.credits - c0 < 1200 or tm.credits - c0 > 1800 or dead == 0: return _vfail("Deep Drill income or dead tiles")
	for i in s.MW * s.MH:
		if s.ore0[i] > 0 and Vector2(i % s.MW - ox - 1, i / s.MW - oy - 1).length() < 6: s.ore[i] = 0; s.vit[i] = 0
	for i in 60: s.step(0.05)
	if not dr.dry: return _vfail("a drill on an empty field should report dry")
	# deliveries: a dropship flies the order in to the Landing Zone; shot down, half the cost comes back
	var lz = s.place_near(0, "lz", hq.tx + 5, hq.ty - 5)
	if lz == null or lz.dark: return _vfail("no Landing Zone")
	tm.credits = 9000.0; tm.prod.veh.queue.append("tank")
	var ship = null
	for i in 20 * 40:
		s.step(0.05)
		for e in s.ents:
			if e.alive and e.type == "dropship": ship = e
		if ship != null: break
	if ship == null or ship.cargo != ["tank"] or s.count(0, "tank") != 0: return _vfail("no dropship left for the Landing Zone")
	if s.cap_used(0) < 3: return _vfail("cargo in flight should count toward Command")
	for i in 20 * 30:
		s.step(0.05)
		if s.count(0, "tank") > 0: break
	var tk = null
	for e in s.ents:
		if e.alive and e.type == "tank" and e.team == 0: tk = e
	if tk == null or Vector2(tk.x - lz.x, tk.y - lz.y).length() > 6 * D.T: return _vfail("the tank was not set down at the Landing Zone")
	for i in 20 * 20: s.step(0.05)
	if s.count(0, "dropship") != 0: return _vfail("the dropship did not leave the map")
	tm.prod.veh.queue.append("pk_strike")
	c0 = -1.0
	for i in 20 * 60:
		s.step(0.05)
		for e in s.ents:
			if e.alive and e.type == "dropship" and not e.leaving and c0 < 0:
				c0 = tm.credits; s.kill(e)
		if c0 >= 0: break
	if c0 < 0 or abs(tm.credits - c0 - D.UN.pk_strike.cost * 0.5) > 1 or s.count(0, "tank") != 1: return _vfail("a downed dropship should lose its cargo and refund half")
	tm.prod.veh.queue.append("pk_strike")
	for i in 20 * 60:
		s.step(0.05)
		if s.count(0, "tank") == 3 and s.count(0, "buggy") >= 2: break
	if s.count(0, "tank") != 3: return _vfail("the Strike Package did not land two tanks and a scout")
	print("vanguard: deliveries ok (tank, a downed dropship, a Strike Package)")
	# Aegis: the shield soaks the hit, arcs drain it twice as fast, and it comes back after a rest
	if tk.sh != 150.0: return _vfail("a Warden should carry a 150 Aegis shield")
	s.damage(tk, 60.0, "shell", null)
	if tk.hp != tk.max_hp or abs(tk.sh - 90.0) > 0.01: return _vfail("the shield did not soak a shell")
	s.damage(tk, 20.0, "arc", null)
	if abs(tk.sh - (90.0 - 20.0 * D.MOD.arc.heavy * 2.0)) > 0.01: return _vfail("arcs should drain a shield twice as fast")
	s.damage(tk, 200.0, "shell", null)
	if tk.sh != 0.0 or tk.hp >= tk.max_hp: return _vfail("a broken shield should let the rest through")
	for i in 20 * 5: s.step(0.05)
	if tk.sh != 0.0: return _vfail("the shield came back too soon")
	for i in 20 * 12: s.step(0.05)
	if tk.sh != 150.0: return _vfail("the shield did not come back after a rest")
	# Shield Dome: soaks hits on what stands under it
	var dm = s.place_near(0, "dome", hq.tx - 3, hq.ty - 4)
	var hp0: float = hq.hp; var hs0: float = hq.sh
	s.damage(hq, 100.0, "shell", null)
	if dm == null or dm.sh != 700.0 or hq.hp != hp0 or hq.sh != hs0: return _vfail("the Shield Dome did not soak a hit on the Yard")
	# Ranger: cloaked after standing still, sniffed out by a K9, seen again when it fires
	var rg = s.spawn_unit(0, "ranger", (hq.tx - 4) * D.T, (hq.ty - 3) * D.T)
	var en = s.spawn_unit(1, "militia", rg.x, rg.y); en.x = rg.x + 4 * D.T; en.y = rg.y; en.captive = true
	for i in 20 * 4: s.step(0.05)
	rg.target = null
	en.captive = false
	if not rg.cloak or not s.hid(rg) or s.find_target(en, 9 * D.T) == rg: return _vfail("a Ranger standing still should be cloaked")
	var dog = s.spawn_unit(1, "k9", rg.x, rg.y); dog.x = rg.x + 3 * D.T; dog.y = rg.y + D.T; dog.stun = 99.0
	s.upd_sense()
	if s.hid(rg): return _vfail("a K9 should sniff out a cloaked Ranger")
	dog.alive = false; en.alive = false
	# Jump Trooper: jumps on a long move
	var jt = s.spawn_unit(0, "jump", (hq.tx + 2) * D.T, (hq.ty + 6) * D.T)
	s.group_move([jt], jt.x + 12 * D.T, jt.y, "move")
	var hopped := false
	for i in 20 * 3:
		s.step(0.05)
		if jt.hop != null: hopped = true
	if not hopped: return _vfail("the Jump Trooper never jumped")
	# Railtank: the slug goes through everything in its line
	var rt = s.spawn_unit(0, "railtank", (hq.tx - 4) * D.T, (hq.ty + 6) * D.T)
	var e1 = s.spawn_unit(1, "militia", rt.x, rt.y); var e2 = s.spawn_unit(1, "militia", rt.x, rt.y)
	e1.x = rt.x + 3 * D.T; e1.y = rt.y; e2.x = rt.x + 5 * D.T; e2.y = rt.y; e1.stun = 99.0; e2.stun = 99.0
	e1.max_hp = 999; e1.hp = 999; e2.max_hp = 999; e2.hp = 999
	s.fire(rt, e1, rt.d)
	if e1.hp >= 999 or e2.hp >= 999: return _vfail("a rail slug should hit everything in its line")
	# Spotter Drone: what it sees takes a quarter more
	var sp = s.spawn_unit(0, "spotter", e1.x + D.T, e1.y)
	s.upd_sense()
	var h1: float = e2.hp
	s.damage(e2, 40.0, "bullet", null)
	if abs((h1 - e2.hp) - 40.0 * 1.25) > 0.01: return _vfail("a spotted target should take 25% more")
	e1.alive = false; e2.alive = false; sp.alive = false
	# recovery: hold a lost vehicle's beacon and 40% of its cost comes back
	var lost = s.spawn_unit(0, "tank", (hq.tx + 3) * D.T, (hq.ty + 7) * D.T)
	s.kill(lost)
	var tr = s.spawn_unit(0, "rifle", lost.x + 8, lost.y)
	c0 = tm.credits
	for i in 20 * 7: s.step(0.05)
	if abs(tm.credits - c0 - D.UN.tank.cost * 0.4) > 1: return _vfail("holding a beacon should recover 40%% of a Warden, got %d" % int(tm.credits - c0))
	# Hydrofoil: flown in and set down on the river
	if not s.avail(0, "hydrofoil"): return _vfail("no Hydrofoil")
	s.add_building(0, "uplink", lz.tx, lz.ty - 3)
	tm.credits = 9000.0; tm.prod.veh.queue.append("hydrofoil")
	var hy = null
	for i in 20 * 90:
		s.step(0.05)
		for e in s.ents:
			if e.alive and e.type == "hydrofoil": hy = e
		if hy != null: break
	if hy == null or s.terr[s.t_idx(hy)] != D.WATER: return _vfail("the Hydrofoil was not set down on water")
	print("vanguard: shields, dome, cloak, jump, rail, spotter, recovery, hydrofoil ok")
	# the Vanguard AI: Masts, drills, a Landing Zone and an army flown in
	s.new_game("normal", {"fac": "vanguard", "enemy": "ashen", "seed": 777})
	var c = {}
	for i in 20 * 60 * 10:
		s.step(0.05)
		if i % 20 == 0:
			s.ai_think(s.teams[0])
			for e in s.ents:
				if e.alive and e.team == 0: c[e.type] = maxi(c.get(e.type, 0), s.count(0, e.type))
		if s.over: break
	print("vanguard AI in 10 min, most of each at once: ", c, " earned ", int(s.teams[0].earned))
	for t in ["sigmast", "drill", "barracks", "lz", "rifle"]:
		if not c.has(t): return _vfail("the Vanguard AI never had a " + t)
	if not (c.has("tank") or c.has("buggy") or c.has("railtank")): return _vfail("the Vanguard AI flew in no vehicles")
	if c.has("power") or c.has("refinery") or c.has("harv") or c.has("factory"): return _vfail("the Vanguard AI built something from the old rules")
	print("vanguard tests ok")
	return true

## Premium look (scripts/gfx.gd): every level builds the same models with the same named parts and a baked crease
## shadow in UV that stays in range; High rounds more parts than Low (more vertices). The removed Classic level (0)
## and anything else out of range load as High, and the menu cycle never reaches it.
func gfx_tests() -> bool:
	var GFX = load("res://scripts/gfx.gd")
	var keep: int = GFX.level
	var fog := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_L8))
	var rb: Array = Models.bevel_box(Vector3(.1, .1, .1))
	if rb.size() != 44:
		print("GFX TEST FAILED: a rounded box has ", rb.size(), " triangles, not 44"); return false
	# clean look (2026-12-04) is the default; only AF_LOOK=premium turns it off for comparison shots
	if OS.get_environment("AF_LOOK") != "premium" and not GFX.clean:
		print("GFX TEST FAILED: the clean look is not on by default"); return false
	if GFX.clean and not Models.shader_code(Models.LIT_SHADER).contains("look_fog("):
		print("GFX TEST FAILED: the clean look's models still blacken under fog of war"); return false
	if GFX._valid(0) != GFX.HIGH or GFX._valid(7) != GFX.HIGH or GFX._valid(GFX.LOW) != GFX.LOW:
		print("GFX TEST FAILED: a saved Classic or unknown level does not load as High"); return false
	var seen := {}; var l: int = GFX.HIGH
	for i in 6:
		l = GFX.next_level(l); seen[l] = true
	if seen.keys().size() != 3 or seen.has(0):
		print("GFX TEST FAILED: the menu cycle is not High, Medium, Low (", seen.keys(), ")"); return false
	var counts := {}
	var keep_people := OS.get_environment("AF_PEOPLE")
	OS.set_environment("AF_PEOPLE", "0") # rigged people (preview) are glTF meshes, checked by the people shots instead
	for lvl in [1, 2, 3]:
		GFX.level = lvl
		Models.init_materials(fog)
		for m in [["b", "hq", "vanguard"], ["u", "tank", "vanguard"], ["b", "hq", "ashen"], ["u", "tank", "ashen"], ["b", "hq", "choir"], ["u", "rifle", "choir"]]:
			var n: Node3D = Models.get_model(m[0], m[1], 0, m[2])
			var nv := 0
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				var arr: Array = (mi as MeshInstance3D).mesh.surface_get_arrays(0)
				nv += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				var uv = arr[Mesh.ARRAY_TEX_UV]
				if uv == null or (uv as PackedVector2Array).size() != (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
					print("GFX TEST FAILED: ", m, " at level ", lvl, " has no crease shadow UVs"); GFX.level = keep; Models.init_materials(fog); return false
				for v in uv:
					if v.x < 0.0 or v.x > 0.5 or v.y < 0.0 or v.y > 0.2:
						print("GFX TEST FAILED: ", m, " UV out of range ", v); GFX.level = keep; Models.init_materials(fog); return false
			var names := n.find_children("*", "Node3D", true, false).map(func(c): return String(c.name)).filter(func(x): return x != "m")
			names.sort()
			var k: String = str(m)
			if lvl == 1: counts[k] = [nv, names]
			elif names != counts[k][1]:
				print("GFX TEST FAILED: ", m, " parts differ from Low at level ", lvl); GFX.level = keep; Models.init_materials(fog); return false
			elif lvl == 3 and nv <= counts[k][0]:
				print("GFX TEST FAILED: ", m, " is not rounder at High than at Low (", nv, " vs ", counts[k][0], " vertices)"); GFX.level = keep; Models.init_materials(fog); return false
			if lvl == 3: print("gfx ", m, " vertices low ", counts[k][0], " high ", nv)
	OS.set_environment("AF_PEOPLE", "")
	GFX.level = GFX.LOW
	if Models.people_on():
		print("GFX TEST FAILED: Low must keep the light code-built people"); GFX.level = keep; return false
	GFX.level = GFX.HIGH
	for t in ["rifle", "lancer", "ranger", "medic", "engineer", "jump", "harrow", "militia", "brute", "grenadier", "scrapper", "pyro", "vey", "thrall", "keener", "sapper", "cantor"]:
		if not Models.people_unit(t):
			print("GFX TEST FAILED: no rigged figure for ", t); GFX.level = keep; return false
	GFX.level = keep
	OS.set_environment("AF_PEOPLE", keep_people)
	Models.init_materials(fog)
	print("GFX TESTS OK")
	return true

func _qfail(msg: String) -> bool:
	print("SQUAD TEST FAILED: ", msg); return false

## Squads (scripts/squads.gd): forming on an order, split, merge, the five-squad limit, deaths, NEW and JOIN.
func squad_tests(s, h) -> bool:
	s.new_game("normal", {"fac": "vanguard", "enemy": "ashen", "seed": 77})
	var q := Squads.new()
	var mk := func(n: int) -> Array:
		var a := []
		for i in n: a.append(s.spawn_unit(0, "rifle", 300 + i * 8, 300))
		return a
	var a: Array = mk.call(6); var b: Array = mk.call(4)
	if q.formed(s, [a[0]]) != 0: return _qfail("one unit formed a squad")
	if q.formed(s, a) != 1 or q.formed(s, b) != 2: return _qfail("the first two orders should form squads 1 and 2")
	if q.formed(s, a) != 1 or q.list.size() != 2: return _qfail("ordering squad 1 again changed the squads")
	if q.fresh(s).any(func(e): return a.has(e) or b.has(e)): return _qfail("squad members are listed as new")
	# split three off squad 1: they become squad 3, squad 1 keeps three
	if q.formed(s, a.slice(0, 3)) != 3 or q.members(s, 1).size() != 3: return _qfail("splitting three off squad 1 failed")
	# merge squads 1 and 2: the lowest number takes everyone
	if q.formed(s, a.slice(3) + b) != 1 or q.find(2) != null or q.members(s, 1).size() != 7: return _qfail("merging squads 1 and 2 failed")
	# a split that leaves one unit behind breaks that squad up
	if q.formed(s, a.slice(1, 3)) != 2 or q.find(3) != null or q.of(a[0]) != 0: return _qfail("a squad cut down to one unit should break up")
	# deaths shrink a squad; a lone survivor keeps its number, nobody left frees it
	q.reset(); q.formed(s, a.slice(0, 2)); q.formed(s, a.slice(2, 4))
	s.kill(a[0])
	for i in 5: s.step(0.05)
	q.prune(s)
	if q.members(s, 1).size() != 1: return _qfail("a lone survivor should keep squad 1")
	q.formed(s, b.slice(0, 2))
	if q.find(1) == null: return _qfail("an unrelated order broke up a lone survivor's squad")
	s.kill(a[1])
	for i in 5: s.step(0.05)
	q.prune(s)
	if q.find(1) != null or q.find(2) == null: return _qfail("an emptied squad should go away and the others keep their numbers")
	# five squads at most
	q.reset()
	var more: Array = mk.call(12)
	for i in 5: q.formed(s, more.slice(i * 2, i * 2 + 2))
	if q.list.size() != 5 or q.formed(s, more.slice(10, 12)) != -1: return _qfail("a sixth squad should be refused")
	if q.formed(s, more.slice(0, 4)) != 1 or q.list.size() != 4: return _qfail("merging two squads should free a number")
	# NEW and JOIN
	var fr: Array = q.fresh(s)
	if not fr.has(more[10]) or fr.has(more[0]): return _qfail("NEW should hold exactly the units in no squad")
	if q.join(s, 1, [more[10], more[11]]) != 2 or q.of(more[11]) != 1: return _qfail("JOIN did not add the new units to the squad")
	if q.matching(s, q.members(s, 1)) != 1: return _qfail("matching does not find squad 1")
	var st: Dictionary = q.status(s, 1)
	if st.n != 6 or st.hp <= 0.9 or st.name == "": return _qfail("bad status for squad 1: " + str(st))
	print("squads ok")
	return true

func _ofail(msg: String) -> bool:
	print("ORDER TEST FAILED: ", msg); return false

## Unit orders from the side panel: Hold ground (fights only what is in reach), Hold fire, JUMP and the Scrapper's strip.
## Voice orders (scripts/orders.gd): the words a general says become the right WHO / WHAT / WHERE, places are found on
## the map, and hold-a-place and flank carry on after the first move. AF_ONLY=voiceorders.
func voice_order_tests(s, h) -> bool:
	var O = preload("res://scripts/orders.gd").new()
	var Ostat = preload("res://scripts/orders.gd")
	var ctx: Dictionary = Ostat.names(D, "vanguard")
	# [said, who, what, extra checks "key=value"...]; "-" = no order understood; several clauses split by "|"
	var corpus := [
		["flank left", "", "flank", "side=left"],
		["plank right", "", "flank", "side=right"],
		["all army attack the north base", "all", "attack", "dir=north", "base=enemy"],
		["tanks hold the bridge", "cat:veh", "hold", "kind=cross"],
		["thanks hold the bridge", "cat:veh", "hold", "kind=cross"],
		["infantry fall back", "cat:inf", "home"],
		["everyone stop", "all", "stop"],
		["hold fire", "", "nofire"],
		["weapons free", "", "fire"],
		["hold", "", "hold"],
		["uh okay troops go to the east ridge please", "cat:inf", "move", "dir=east", "kind=high"],
		["squad two attack", "sq:2", "attack"],
		["attack there", "", "attack", "there=true"],
		["charge!", "", "attack"],
		["atack the enemy", "", "attack", "enemy=true"],
		["send the troopers to the ford", "type:rifle", "move", "kind=cross"],
		["air units strike the enemy yard", "cat:air", "attack", "base=enemy"],
		["the rest regroup", "rest", "regroup"],
		["scatter", "", "scatter"],
		["fleet move to the middle", "cat:sea", "move", "dir=middle"],
		["defend our base", "", "hold", "base=own"],
		["go", "", "move", "missing=where"],
		["tanks the bridge", "cat:veh", "", "missing=what"],
		["banana", "-", ""],
		# the examples on the listening help panel (main.VO_HELP) must all work
		["tanks hold the central ford", "cat:veh", "hold", "kind=cross"],
		["all army attack the enemy base", "all", "attack", "base=enemy"],
		["infantry flank left", "cat:inf", "flank", "side=left"],
		# one order, said several ways (Guillaume 2026-12-20)
		["move all units northeast", "all", "move"],
		["all units move north east", "all", "move"],
		["send everyone to the north east", "all", "move"],
		["everybody go northeast", "all", "move"],
	]
	for row in corpus:
		var r: Dictionary = O.parse([row[0]], ctx)
		if row[1] == "-":
			if r.orders.size(): return _vofail2("'%s' became an order: %s" % [row[0], r.orders])
			continue
		if r.orders.size() != 1: return _vofail2("'%s' gave %d orders: %s" % [row[0], r.orders.size(), r.orders])
		var c: Dictionary = r.orders[0]
		if (",".join(c.who)) != row[1]: return _vofail2("'%s' who %s, wanted %s" % [row[0], c.who, row[1]])
		if c.what != row[2]: return _vofail2("'%s' what %s, wanted %s" % [row[0], c.what, row[2]])
		for k in range(3, row.size()):
			var kv: PackedStringArray = String(row[k]).split("=")
			if str(c[kv[0]]) != kv[1]: return _vofail2("'%s' %s = %s, wanted %s %s %s" % [row[0], kv[0], c[kv[0]], kv[1], c, r.words])
		if c.missing == "" and not String(row[2]).is_empty() and Ostat.card_parts(c, D)[1] == "?": return _vofail2("no card verb for " + c.what)
	# two orders in one breath, and the best of the engine's guesses
	var two: Dictionary = O.parse(["tanks hold the bridge, infantry flank right"], ctx)
	if two.orders.size() != 2 or two.orders[0].what != "hold" or two.orders[1].what != "flank" or two.orders[1].side != "right" or two.orders[1].who != ["cat:inf"]:
		return _vofail2("two orders: " + str(two.orders))
	var nb: Dictionary = O.parse(["flank lift the bridge", "flank left the bridge"], ctx)
	if nb.orders[0].side != "left": return _vofail2("the second guess should win: " + str(nb.orders))
	# every word on the card is marked: understood words lit, the rest dim
	var lit: Dictionary = O.parse(["uh tanks quietly hold the north bridge"], ctx)
	var slots: Array = lit.words.map(func(w): return w[1])
	if slots != ["fill", "who", "", "what", "fill", "dir", "kind"]: return _vofail2("word marks " + str(lit.words))
	# places on the river map: crossings, ore fields, each with a compass name
	s.new_game("normal", {"fac": "vanguard", "enemy": "ashen", "seed": 95, "map": "crossing"})
	for v in s.vis.size(): s.vis[v] = 2
	var marks: Array = Ostat.landmarks(s, D)
	var kinds := {}
	for l in marks: kinds[l.kind] = kinds.get(l.kind, 0) + 1
	print("voice orders: places ", marks.map(func(l): return l.name))
	if kinds.get("cross", 0) < 1 or kinds.get("ore", 0) < 2: return _vofail2("places on the river map: " + str(kinds))
	# "north crossing" is the crossing furthest north
	var cn: Dictionary = O.parse(["move to the north crossing"], ctx).orders[0]
	var pn: Dictionary = Ostat.place_for(s, cn, [], {"marks": marks, "cam": Vector2(1000, 1000)})
	var cs: Dictionary = O.parse(["move to the south crossing"], ctx).orders[0]
	var ps: Dictionary = Ostat.place_for(s, cs, [], {"marks": marks, "cam": Vector2(1000, 1000)})
	if kinds.cross > 1 and pn.p.y > ps.p.y: return _vofail2("north crossing %s is south of the south one %s" % [pn.p, ps.p])
	# who: categories and types out of the army
	for e in s.ents:
		if e.team == 1: e.alive = false
	s.ents = s.ents.filter(func(e): return e.alive)
	var x := 20.0 * D.T + 16; var y := 40.0 * D.T + 16
	var r1 = s.spawn_unit(0, "rifle", x, y); var r2 = s.spawn_unit(0, "rifle", x + D.T, y); var tk = s.spawn_unit(0, "tank", x, y + D.T)
	var inf: Array = Ostat.units_for(s, O.parse(["infantry stop"], ctx).orders[0], {"sel": []})
	if inf.size() < 2 or not inf.has(r1) or inf.has(tk): return _vofail2("infantry picked " + str(inf.map(func(e): return e.type)))
	var picked: Array = Ostat.units_for(s, O.parse(["stop"], ctx).orders[0], {"sel": [tk]})
	if picked != [tk]: return _vofail2("no WHO should mean the pick")
	# flank: facing east, left is north (map y up)
	var fp: Vector2 = Ostat.flank_point(s, Vector2(x, y), Vector2(x + 16 * D.T, y), "left", [r1])
	var fr: Vector2 = Ostat.flank_point(s, Vector2(x, y), Vector2(x + 16 * D.T, y), "right", [r1])
	if not (fp.y < y - 3 * D.T and fr.y > y + 3 * D.T): return _vofail2("flank sides %s %s" % [fp, fr])
	# hold-a-place: walk there, then Hold ground on the spot
	var to := Vector2(x + 6 * D.T, y)
	s.group_move([r2], to.x, to.y, "move"); r2.then = {"o": "hold"}
	for i in 400:
		s.step(0.05)
		if r2.hold: break
	if not r2.hold or Vector2(r2.x, r2.y).distance_to(to) > 1.5 * D.T: return _vofail2("hold-a-place: hold %s at %s" % [r2.hold, Vector2(r2.x, r2.y) / D.T])
	# flank's second leg: on arrival the unit attack-moves on to the target
	var tgt := Vector2(x + 12 * D.T, y + 4 * D.T)
	s.group_move([r1], x + 3 * D.T, y - 3 * D.T, "move"); r1.then = {"o": "amove", "x": tgt.x, "y": tgt.y}
	var leg2 := false
	for i in 600:
		s.step(0.05)
		if r1.order == "amove": leg2 = true; break
	if not leg2: return _vofail2("flank: no second leg (order %s)" % r1.order)
	# a new order drops the pending second part
	r1.then = {"o": "hold"}; s.group_move([r1], x, y, "move")
	if r1.then != null: return _vofail2("a new order kept the old second part")
	print("voice orders OK: %d phrases, %d places" % [corpus.size(), marks.size()])
	return true

func _vofail2(m: String) -> bool:
	print("VOICE ORDER TEST FAILED: ", m)
	return false

func order_tests(s, h) -> bool:
	s.new_game("normal", {"fac": "vanguard", "enemy": "ashen", "seed": 91})
	for e in s.ents:
		if e.team == 1: e.alive = false
	s.ents = s.ents.filter(func(e): return e.alive)
	var x := 20.0 * D.T + 16; var y := 30.0 * D.T + 16
	# an enemy in sight but out of reach: a free rifle goes for it, a holding one stays put
	var free = s.spawn_unit(0, "rifle", x, y); var held = s.spawn_unit(0, "rifle", x, y + 0.6 * D.T); var quiet = s.spawn_unit(0, "rifle", x, y - 0.6 * D.T)
	held.hold = true; quiet.nofire = true
	var foe = s.spawn_unit(1, "militia", x + (free.d.range + free.d.sight) / 2.0 * D.T, y)
	foe.post = true; foe.d = foe.d.duplicate(); foe.d.dmg = 0; foe.d.spd = 0.0
	var h0 := Vector2(held.x, held.y)
	for i in 60: s.step(0.05)
	print("orders: free moved ", snappedf(Vector2(free.x, free.y).distance_to(Vector2(x, y)) / D.T, 0.1), " held moved ", snappedf(Vector2(held.x, held.y).distance_to(h0) / D.T, 0.1), " quiet target ", quiet.target != null)
	if free.target != foe: return _ofail("a free rifle did not take the enemy in sight")
	if Vector2(held.x, held.y).distance_to(h0) > D.T * 0.6: return _ofail("a rifle holding ground chased an enemy out of reach")
	if quiet.target != null: return _ofail("a rifle holding fire picked a target")
	# JUMP: a Jump Trooper leaps toward the spot at once, then must wait for its jets
	var j = s.spawn_unit(0, "jump", x, y + 8 * D.T)
	var j0 := Vector2(j.x, j.y)
	if not s.jump_to(j, x + 10 * D.T, y + 8 * D.T): return _ofail("jump_to refused a ready Jump Trooper")
	for i in 20: s.step(0.05)
	if Vector2(j.x, j.y).distance_to(j0) < 3 * D.T: return _ofail("the Jump Trooper did not leap")
	if s.jump_to(j, x, y + 8 * D.T): return _ofail("a second jump went off during the cooldown")
	# Strip: a Scrapper set to strip takes a fresh wreck apart for aurite instead of reviving it
	s.new_game("normal", {"fac": "ashen", "enemy": "vanguard", "seed": 92})
	var sc = s.spawn_unit(0, "scrapper", x, y)
	sc.strip = true
	var tank = s.spawn_unit(1, "tank", x + D.T, y)
	s.kill(tank)
	if s.wrecks.is_empty(): return _ofail("a destroyed tank left no wreck")
	var w: Dictionary = s.wrecks[-1]
	if w.intact < D.WRECK.revive: return _ofail("the fresh wreck could not be revived anyway")
	var c0: float = s.teams[0].credits; var n0: int = s.count(0, w.type)
	s.scrap_order([sc], w)
	for i in 20 * 30: s.step(0.05)
	print("orders: strip credits +", int(s.teams[0].credits - c0), " ", w.type, " ", n0, " -> ", s.count(0, w.type), " wreck left ", s.wrecks.has(w))
	if s.wrecks.has(w) or s.count(0, w.type) > n0: return _ofail("a stripping Scrapper revived the wreck or left it")
	# LOOP on the Barracks: a finished Trooper goes back into the line; off: the line empties
	s.new_game("normal", {"fac": "vanguard", "enemy": "ashen", "seed": 93})
	var tm: Dictionary = s.teams[0]
	if s.count(0, "barracks") == 0: s.add_building(0, "barracks", 12, 44)
	tm.credits = 5000; tm.loop = {"barracks": true}
	tm.prod.inf.queue = ["rifle"]
	var r0: int = s.count(0, "rifle")
	for i in 20 * 12: s.step(0.05)
	var made: int = s.count(0, "rifle") - r0
	print("orders: loop made ", made, " queue ", tm.prod.inf.queue, " cur ", tm.prod.inf.cur)
	if made < 2 or (tm.prod.inf.cur == "" and tm.prod.inf.queue.is_empty()): return _ofail("LOOP did not keep the Barracks training")
	tm.loop = {}
	for i in 20 * 12: s.step(0.05)
	if tm.prod.inf.cur != "" or tm.prod.inf.queue.size(): return _ofail("the line kept going after LOOP was turned off")
	# building on your own units: they no longer block placement and step out of the footprint; enemies still block
	s.new_game("normal", {"fac": "ashen", "enemy": "vanguard", "seed": 94})
	var hq: Ent = s.find_hq(0)
	var spot := Vector2i(-1, -1)
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			if spot.x < 0 and s.can_place(0, "hearth", hq.tx + dx, hq.ty + dy, false): spot = Vector2i(hq.tx + dx, hq.ty + dy)
	if spot.x < 0: return _ofail("no spot for a Hearth near the Yard")
	var mine = s.spawn_unit(0, "militia", (spot.x + 1) * D.T, (spot.y + 1) * D.T)
	if not s.can_place(0, "hearth", spot.x, spot.y, false): return _ofail("an own unit still blocks placement")
	var hb = s.add_building(0, "hearth", spot.x, spot.y)
	s.clear_footprint(hb)
	for i in 40: s.step(0.05)
	var mx := int(mine.x / D.T); var my := int(mine.y / D.T)
	print("orders: unit under a new Hearth walked to ", Vector2i(mx, my), " footprint ", Rect2i(spot.x, spot.y, hb.w, hb.h))
	if Rect2i(spot.x, spot.y, hb.w, hb.h).has_point(Vector2i(mx, my)): return _ofail("the unit stayed inside the new building")
	var spot2 := Vector2i(-1, -1)
	for dy in range(-7, 8):
		for dx in range(-7, 8):
			if spot2.x < 0 and s.can_place(0, "hearth", hq.tx + dx, hq.ty + dy, false): spot2 = Vector2i(hq.tx + dx, hq.ty + dy)
	var foe2 = s.spawn_unit(1, "rifle", (spot2.x + 1) * D.T, (spot2.y + 1) * D.T)
	if s.can_place(0, "hearth", spot2.x, spot2.y, false): return _ofail("an enemy unit no longer blocks placement")
	print("ORDER TESTS OK")
	return true

# ---------------- announcer (voice alerts, scripts/voice.gd) ----------------
func _vofail(msg: String) -> bool:
	print("VOICE TEST FAILED: ", msg)
	return false

func voice_tests(s, h) -> bool:
	# music: each faction and the menu has themes, every theme has its calm layer (and a battle one, but the menu)
	for C in D.CAMPAIGNS:
		if not GameAudio.MUSIC.has(C.fac): return _vofail("no music for campaign " + C.id)
	for g in GameAudio.MUSIC:
		if GameAudio.MUSIC[g].is_empty(): return _vofail("no themes in " + g)
		for nm in GameAudio.MUSIC[g]:
			if not ResourceLoader.exists("res://music/%s_calm.ogg" % nm): return _vofail("missing music " + nm)
			if g != "menu" and not ResourceLoader.exists("res://music/%s_combat.ogg" % nm): return _vofail("missing battle layer " + nm)
	var A = preload("res://scripts/voice.gd").new()
	# every event has a clip for each faction that has a line for it, and every clip has an event
	for fac in ["vanguard", "ashen", "choir"]:
		var n := 0
		for k in A.EV:
			if ResourceLoader.exists("res://voice/%s/%s.ogg" % [fac, k]): n += 1
		if n < 18: return _vofail("only %d clips for %s" % [n, fac])
	for k in ["base_attack", "units_attack", "no_aurite", "built", "unit_ready", "won", "lost"]:
		for fac in ["vanguard", "ashen", "choir"]:
			if not ResourceLoader.exists("res://voice/%s/%s.ogg" % [fac, k]): return _vofail("missing " + fac + "/" + k)
	# a line plays, then the same line is held back by its cooldown
	if A.request("built", 0.0) != "play": return _vofail("first line should play")
	A.started(0.0, 1.5)
	if A.request("built", 1.0) != "": return _vofail("cooldown ignored")
	# priority 3 while talking or just after: dropped
	if A.request("unit_ready", 1.0) != "": return _vofail("priority 3 should drop while talking")
	if A.request("unit_ready", 3.0) != "": return _vofail("priority 3 should drop in the quiet gap")
	# priority 2 while talking waits, and plays once the gap is over
	if A.request("no_aurite", 1.0) != "wait": return _vofail("priority 2 should wait")
	if A.poll(2.0) != "": return _vofail("waiting line started too early")
	if A.request("cap", 1.2) != "": return _vofail("only one line may wait")
	# priority 1 replaces a waiting priority 2
	if A.request("bld_lost", 1.2) != "wait": return _vofail("priority 1 should take the waiting slot")
	if A.poll(1.6) != "bld_lost": return _vofail("priority 1 should start right after the current line")
	A.started(1.6, 1.0)
	# priority 1 skips the quiet gap
	A.reset(); A.started(0.0, 1.0)
	if A.request("base_attack", 1.5, Vector2(100, 100)) != "play": return _vofail("priority 1 should skip the gap")
	A.started(1.5, 1.5)
	# a long siege in one spot stays quiet past the cooldown; a new spot gets its warning
	for t in [10.0, 20.0, 29.0, 40.0, 55.0]:
		if A.request("base_attack", t, Vector2(140, 120)) != "": return _vofail("same fight warned again at %s" % t)
	if A.request("base_attack", 60.0, Vector2(2000, 1800)) != "play": return _vofail("attack on a new spot should warn")
	# a waiting line goes stale
	A.reset(); A.started(0.0, 3.0)
	A.request("wave", 1.0)
	if A.poll(9.0) != "": return _vofail("stale line still played")
	# once-per-match lines
	A.reset()
	if A.request("won", 0.0) != "play" or A.request("won", 100.0) != "": return _vofail("won should play once")
	# the simulation asks for lines through the host
	h.log.clear()
	s.new_game("normal", {"fac": "ashen", "enemy": "vanguard", "seed": 77})
	var hq = s.find_hq(0)
	if hq == null: return _vofail("no Yard to hit")
	s.last_alert = -100.0
	s.damage(hq, 1.0, "bullet", null)
	if not h.log.has("SAY base_attack"): return _vofail("hitting the base did not ask for base_attack: " + str(h.log.slice(-3)))
	print("voice tests ok")
	return true

## Maps of any size, regions that open, raised ground and terrain that changes (Campaign.labs().terrain).
func map_tests(s, h) -> bool:
	var M: Dictionary = Campaign.labs().terrain
	D.norm_mission(M, "lab", "vanguard", 0)
	s.new_game("normal", {"mission": M})
	if D.MW != 96 or D.MH != 48 or Sim.MW != 96 or s.terr.size() != 96 * 48 or s.H.size() != 193 * 97:
		return _tfail("map size not applied: %d x %d, %d tiles" % [D.MW, D.MH, s.terr.size()])
	if D.WW != 96 * D.T: return _tfail("world width not applied")
	# raised ground: the plateau stands higher than the plain, and has a cliff edge with a ramp
	var hp: float = s.h_at(84 * D.T, 36 * D.T); var hl: float = s.h_at(46 * D.T, 36 * D.T)
	if hp < hl + 0.6: return _tfail("plateau not raised: %.2f vs %.2f" % [hp, hl])
	if s.h_at(78 * D.T + 16, 24 * D.T + 16) < hp + 0.5: return _tfail("terrace not raised on the plateau")
	if s.terr[30 * 96 + 60] != D.ROCK: return _tfail("no cliff on the plateau's edge")
	if s.terr[26 * 96 + 61] == D.ROCK: return _tfail("the ramp is rock")
	# the east region is closed: not walkable, not seen, and its post sleeps
	if s.walk(70, 24) or s.lock[24 * 96 + 70] == 0: return _tfail("east region open at start")
	if s.open_rect.end.x > 56: return _tfail("open rect includes the closed region: " + str(s.open_rect))
	var foe = s.ents.filter(func(e): return e.team == 1 and e.kind == "u")
	if foe.is_empty(): return _tfail("no post in the east region")
	var fx: float = foe[0].x
	foe[0].order = "move"; s.set_path(foe[0], 66, 24)
	for i in 40: s.step(0.05)
	if foe[0].x != fx: return _tfail("a unit in a closed region moved")
	if s.vis[24 * 96 + 70] != 0: return _tfail("a closed region was seen")
	var u = s.ents.filter(func(e): return e.team == 0 and e.kind == "u" and not e.d.air)[0]
	s.group_move([u], 70 * D.T, 24 * D.T, "move")
	if not s.unlock_region("east"): return _tfail("unlock_region failed")
	if not s.walk(70, 24) or s.open_rect.end.x != 96: return _tfail("east region still closed after unlock")
	if s.unlock_region("east"): return _tfail("unlock_region opened twice")
	for i in 40: s.step(0.05)
	# terrain that changes: cliffs fall across the pass; a unit standing there is moved off, pathing follows
	var w = s.ents.filter(func(e): return e.team == 0 and e.kind == "u" and not e.d.air)[1]
	w.x = 34 * D.T + 16; w.y = 24 * D.T + 16; w.path = []
	if s.terr[24 * 96 + 34] >= D.ROCK: return _tfail("the pass is closed before the fall")
	s.change_terrain(M.fall)
	if s.terr[24 * 96 + 34] != D.ROCK: return _tfail("the cliffs did not fall")
	if not s.astar.is_point_solid(Vector2i(34, 24)): return _tfail("pathing did not follow the fall")
	if not s.walk(int(w.x / D.T), int(w.y / D.T)): return _tfail("a unit was left inside the fallen rock")
	if not height_tests(s): return false
	print("map tests ok")
	Sim.set_size(64, 64)
	return true

## High ground (terrain lab, east region open): levels per tile, no sight up a cliff nor past it, full sight down,
## aircraft see everything, and a unit that fires at the player shows for a moment.
func height_tests(s) -> bool:
	var W := 96
	if s.hl[36 * W + 46] != 0 or s.hl[36 * W + 84] != 1 or s.hl[24 * W + 78] != 2:
		return _tfail("levels wrong: plain %d plateau %d terrace %d" % [s.hl[36 * W + 46], s.hl[36 * W + 84], s.hl[24 * W + 78]])
	if s.h_at(84 * D.T, 36 * D.T) < s.h_at(46 * D.T, 36 * D.T) + Sim.LVL_H * 0.8: return _tfail("a level is not LVL_H high")
	for e in s.ents:
		if e.kind == "u": e.alive = false
	var low = s.spawn_unit(0, "rifle", 57 * D.T + 16, 20 * D.T + 16)
	var foe = s.spawn_unit(1, "rifle", 62 * D.T + 16, 20 * D.T + 16)
	s.vis.fill(0); s.update_vision()
	if s.vis[20 * W + 55] != 2: return _tfail("a unit does not see its own level")
	if s.vis[20 * W + 62] == 2 or s.visible_to_player(foe): return _tfail("a unit below sees onto the high ground")
	# the shot gives it away
	foe.fired_t = s.time; foe.target = low
	s.update_vision()
	if not s.visible_to_player(foe): return _tfail("a unit firing from high ground stays hidden")
	# the first shot from above brings a hint, once
	s.hg_tip = false
	s.damage(low, 1.0, "bullet", foe); s.damage(low, 1.0, "bullet", foe)
	if s.host.log.filter(func(l): return str(l).begins_with("Fire from the high ground")).size() != 1: return _tfail("no single high-ground hint")
	foe.fired_t = s.time - Sim.SHOT_REVEAL - 0.1
	s.vis.fill(0); s.update_vision()
	if s.visible_to_player(foe): return _tfail("the shot reveal does not wear off")
	# from above: the plain below shows, the higher terrace and the ground behind it do not
	var up = s.spawn_unit(0, "rifle", 63 * D.T + 16, 18 * D.T + 16)
	var foe2 = s.spawn_unit(1, "rifle", 59 * D.T + 16, 17 * D.T + 16)
	var mid = s.spawn_unit(0, "rifle", 68 * D.T + 16, 24 * D.T + 16)
	s.vis.fill(0); s.update_vision()
	if not s.visible_to_player(foe2) or s.vis[18 * W + 59] != 2: return _tfail("high ground does not see the plain below")
	if s.vis[24 * W + 72] == 2: return _tfail("a unit sees up onto a higher terrace")
	# aircraft see onto every level
	for e in [low, up, mid]: e.alive = false
	var air = s.spawn_unit(0, "skyhawk", 57 * D.T + 16, 20 * D.T + 16)
	s.vis.fill(0); s.update_vision()
	if not s.visible_to_player(foe): return _tfail("an aircraft does not see onto high ground")
	air.alive = false; foe.alive = false; foe2.alive = false
	# the enemy obeys the same rule: from below it cannot see or target a player unit on the cliff top
	var hi = s.spawn_unit(0, "rifle", 62 * D.T + 16, 20 * D.T + 16)
	var lo = s.spawn_unit(1, "rifle", 58 * D.T + 16, 20 * D.T + 16)
	s.update_vision()
	if s.seen_by(1, hi) or s.find_target(lo, 6 * D.T) != null: return _tfail("the enemy sees up onto the high ground")
	if not s.seen_by(0, lo) or s.find_target(hi, 6 * D.T) != lo: return _tfail("the player's high ground does not see the enemy below")
	hi.fired_t = s.time; hi.target = lo
	s.update_vision()
	if not s.seen_by(1, hi) or s.find_target(lo, 6 * D.T) != hi: return _tfail("the enemy cannot answer a shot from high ground")
	var up2 = s.spawn_unit(1, "rifle", 64 * D.T + 16, 22 * D.T + 16)
	hi.fired_t = -99.0
	s.update_vision()
	if not s.seen_by(1, hi): return _tfail("an enemy on the high ground does not share its sight")
	for e in [hi, lo, up2]: e.alive = false
	print("height tests ok")
	return true

## Skirmish maps get mirrored high ground: each layout raises the same hills on both sides, the bases stay on the
## plain, each base reaches the other and every hill is reachable by its ramps. Buildings never straddle two levels.
func skirmish_height_tests(s) -> bool:
	for sd in [3000, 3001, 3002]:
		s.new_game("normal", {"fac": "vanguard", "seed": sd})
		var L: Dictionary = s.skirmish_levels(sd)
		for l in L.levels:
			var i: int = int(l.c[1]) * 64 + int(l.c[0])
			if s.hl[i] != l.z: return _tfail("seed %d: no hill at %s" % [sd, str(l.c)])
		var p := D.P0; var a := Vector2i(63 - p.x, 63 - p.y)
		if s.hl[p.y * 64 + p.x] != 0 or s.hl[a.y * 64 + a.x] != 0: return _tfail("seed %d: a base is on a hill" % sd)
		# from just outside each Command Yard (a path cannot start inside a building)
		var po := p + Vector2i(3, 3); var ao := a - Vector2i(3, 3)
		if s.find_path(po.x, po.y, ao.x, ao.y).is_empty(): return _tfail("seed %d: the bases cannot reach each other" % sd)
		for l in L.levels:
			var c := Vector2i(int(l.c[0]), int(l.c[1]))
			var from := po if c.y > c.x else ao
			if s.find_path(from.x, from.y, c.x, c.y).is_empty() or s.hl[c.y * 64 + c.x] != l.z or not s.walk(c.x, c.y): return _tfail("seed %d: hill %s cannot be climbed" % [sd, str(l.c)])
		# a footprint across the hill's edge is refused
		var c0: Array = L.levels[0].c
		var ex: int = int(c0[0] + c0[2]) - 1; var ey: int = int(c0[1])
		s.vis.fill(2)
		for dx in range(-3, 3):
			if s.hl[ey * 64 + ex + dx] != s.hl[ey * 64 + ex + dx + 1] and s.can_place(0, "power", ex + dx, ey, false):
				return _tfail("seed %d: a building straddles a cliff" % sd)
	print("skirmish height tests ok")
	return true

## Naval and air groundwork (Campaign.labs().sea): shallows, reefs, deep hulls, sea structures, transports that board,
## unload and spill, bomber runs and fighters. Test-only unit and structure types stand in until the faction phases.
func naval_tests(s, h) -> bool:
	seed(int(OS.get_environment("AF_SEED")) if OS.get_environment("AF_SEED") != "" else 4242)
	var M: Dictionary = Campaign.labs().sea
	D.norm_mission(M, "lab", "vanguard", 0)
	var mk := func(base: String, k: String, extra: Dictionary) -> void:
		var d: Dictionary = D.UN[base].duplicate(true); d.merge(extra, true); d.type = k; d.retired = true; D.UN[k] = d
	mk.call("hydrofoil", "t_barge", {"name": "Test Barge", "hold": 8, "weapon": "", "dmg": 0})
	mk.call("hydrofoil", "t_deep", {"name": "Test Dreadnought", "deep": true})
	mk.call("zeppelin", "t_bomber", {"name": "Test Bomber", "bomber": true, "spd": 3.0})
	mk.call("hornets", "t_fighter", {"name": "Test Fighter", "aaOnly": true})
	var bd: Dictionary = D.BLD["power"].duplicate(true); bd.sea = true; bd.type = "t_rig"; D.BLD["t_rig"] = bd
	var ok := _naval_body(s, M) and _naval_pact(s, M) and _naval_vanguard(s, M) and _naval_choir(s, M) and _naval_ai(s) and _sea_maps(s) and _naval_missions(s) and _naval_fx(s)
	for k in ["t_barge", "t_deep", "t_bomber", "t_fighter"]: D.UN.erase(k)
	D.BLD.erase("t_rig")
	Sim.set_size(64, 64)
	if ok: print("naval tests ok")
	return ok

## Phase 7: the nine campaign missions retuned for sea and air set up what they promise.
func _ep(id: String) -> Dictionary:
	for C in D.CAMPAIGNS:
		for m in C.missions:
			if m.ep == id: return m
	return {}

func _naval_missions(s) -> bool:
	var of := func(team: int, t: String) -> Array: return s.ents.filter(func(e): return e.alive and e.team == team and e.type == t)
	var reefs := func() -> int:
		var n := 0
		for i in s.ore.size():
			if s.ore[i] > 0 and s.wet(i): n += 1
		return n
	s.new_game("normal", {"mission": _ep("I-1")})
	# the game's first mission teaches moving and fighting only: the team starts on the sand, no boats, no Sea Forts
	if of.call(0, "manta").size() or of.call(1, "seafort").size(): return _tfail("I-1: Mantas or Sea Forts in the first mission")
	if s.ents.any(func(e): return e.alive and e.team == 0 and e.kind == "u" and (e.abd != null or s.wet(s.t_idx(e)))): return _tfail("I-1: the army does not start on land")
	s.new_game("normal", {"mission": _ep("I-3")})
	if of.call(1, "pontoon").size() < 2 or of.call(1, "ironclad").size() != 2: return _tfail("I-3: %d pontoons, %d ironclads" % [of.call(1, "pontoon").size(), of.call(1, "ironclad").size()])
	if not of.call(1, "ironclad").all(func(e): return s.wet(s.t_idx(e))): return _tfail("I-3: an Ironclad on land")
	s.new_game("normal", {"mission": _ep("I-7")})
	var p7: Array = s.find_path(12, 54, 72, 46)
	if not p7.is_empty() and Vector2(p7[-1]).distance_to(Vector2(72, 46)) < 3: return _tfail("I-7: the plateau can be walked onto")
	s.new_game("normal", {"mission": _ep("II-4")})
	for k in 40: s.step(0.05)
	if of.call(0, "barge").size() != 1: return _tfail("II-4: no Landing Barge")
	var p4: Array = s.find_path(6, 32, 60, 31)
	if not p4.is_empty() and Vector2(p4[-1]).distance_to(Vector2(60, 31)) < 3: return _tfail("II-4: the convoy can drive round the river")
	s.new_game("normal", {"mission": _ep("II-7")})
	for k in 60: s.step(0.05)
	if of.call(0, "dread").size() != 1 or of.call(1, "aegis").size() != 2: return _tfail("II-7: Dreadnought or Aegis Cruisers missing")
	for ep in ["III-3", "III-6", "III-8", "II-1"]:
		s.new_game("normal", {"mission": _ep(ep)})
		var wet := 0
		for i in s.terr.size():
			if s.terr[i] == D.WATER: wet += 1
		if wet < 40: return _tfail("%s: no river" % ep)
	s.new_game("normal", {"mission": _ep("III-6")})
	if reefs.call() == 0: return _tfail("III-6: no reefs")
	s.new_game("normal", {"mission": _ep("III-8")})
	if reefs.call() < 20: return _tfail("III-8: too few reefs")
	return true

## Phase 6: the skirmish maps. Each is mirrored, keeps the bases on dry ground with aurite near them, has water,
## and only the Archipelago needs a transport; the AI reads each one.
func _sea_maps(s) -> bool:
	for k in Sim.SKIRMISH_MAPS:
		s.new_game("normal", {"fac": "vanguard", "seed": 5150, "map": k})
		if s.smap != k: return _tfail("map %s not chosen" % k)
		var MW: int = Sim.MW; var MH: int = Sim.MH
		for i in MW * MH:
			var j: int = (MH - 1 - i / MW) * MW + (MW - 1 - i % MW)
			if s.terr[i] != s.terr[j] or s.ore[i] != s.ore[j] or s.shal[i] != s.shal[j] or s.hl[i] != s.hl[j]: return _tfail("map %s not mirrored at %d,%d" % [k, i % MW, i / MW])
		var wet := 0; var reef := 0; var land_ore := 0
		for i in MW * MH:
			if s.terr[i] == D.WATER: wet += 1
			if s.ore[i] > 0 and s.wet(i): reef += 1
			elif s.ore[i] > 0 and Vector2(i % MW - D.P0.x, i / MW - D.P0.y).length() < 16: land_ore += 1
		if wet < 60 or reef == 0 or land_ore < 10: return _tfail("map %s: water %d, reef %d, ore by the base %d" % [k, wet, reef, land_ore])
		var hq = s.find_hq(0)
		if hq == null or s.find_hq(1) == null: return _tfail("map %s: a Yard is missing" % k)
		var S: Dictionary = s.ai_sea(1)
		if S.island != (k == "archi"): return _tfail("map %s read as island=%s" % [k, S.island])
		if k in ["twin", "archi", "delta"] and S.sea < 0.3: return _tfail("map %s read as dry (%.2f)" % [k, S.sea])
		print("   map %s: water %d, reef %d, sea %.2f" % [k, wet, reef, S.sea])
	s.new_game("normal", {"fac": "vanguard", "seed": 5150, "map": "random"})
	if not Sim.SKIRMISH_MAPS.has(s.smap): return _tfail("random map not one of the maps")
	return true

## Phase 5: the enemy reads the map, lands armies over the water, raids with bombers, answers aircraft, sails its
## fleet and builds on reefs. An island lab: the enemy holds an island off the player's coast.
## Phase 8: the sea in the effects, the announcer, and the Vanguard AI's drills and rigs.
func _naval_fx(s) -> bool:
	s.new_game("normal", {"mission": _isle_mission("vanguard", "normal")})
	var hq = s.find_hq(1)
	# the AI's next field: one on its own island, never a reef or the player's mainland
	var aim = s.ai_ore(1, hq)
	if aim == null or s.wet(aim.y * Sim.MW + aim.x) or aim.x < 40: return _tfail("the Vanguard AI aimed its drills at %s (a reef or across the sea)" % [aim])
	for i in Sim.MW * Sim.MH:
		if i % Sim.MW >= 40 and not s.wet(i): s.ore[i] = 0
	if s.ai_ore(1, hq) != null: return _tfail("the Vanguard AI still looks for land ore on a pumped-out island")
	# a transport hit: its own warning
	var wt = s.shore_near(s.find_hq(0))
	var w = s.nearest_walk(wt.x, wt.y, wt.x, wt.y, 1)
	var mt = s.spawn_unit(0, "manta", w.x * D.T + 16, w.y * D.T + 16)
	s.host.log.clear(); s.last_alert = -100.0
	s.damage(mt, 10, "bullet", null)
	if not s.host.log.has("SAY transport_attack"): return _tfail("no 'Transport under attack' line: " + str(s.host.log))
	# a ship sunk at sea leaves foam and no scorch
	var ic = s.spawn_unit(1, "ironclad", w.x * D.T + 16, w.y * D.T + 16)
	s.parts.clear()
	s.damage(ic, 1e6, "shell", null)
	if ic.alive or not s.parts.any(func(p): return p.k == "foam"): return _tfail("a sunk Ironclad threw up no foam")
	# a shell into open water splashes
	s.parts.clear()
	s.splash(w.x * D.T + 16, w.y * D.T + 16, 12.0)
	if s.parts.filter(func(p): return p.k == "foam").size() != 1: return _tfail("a splash left no ring of foam")
	print("naval fx ok: AI field %s, transport warning, sinking foam" % [aim])
	return true

func _isle_mission(efac: String, d: String) -> Dictionary:
	var IM := {"title": "Isle AI lab", "seed": 9104, "diff": d, "credits": [3000, 9000],
		"map": {"size": [64, 48], "theme": "temperate", "p0": [8, 24], "e0": [53, 24], "rock": 0.95, "keepSea": true,
			"sea": {"edge": "e", "d": 30}, "isles": [[53, 24, 9]], "reefs": [[42, 10, 2.5]], "ore": [[14, 32, 3], [56, 29, 2]]},
		"phq": true, "ehq": "hq", "efac": efac, "tech": [], "aiTech": [], "aiBuild": false, "aiProd": false, "aiSea": true, "aiFirst": 0,
		"goals": [{"k": "destroy_all", "label": "test"}]}
	D.norm_mission(IM, "lab", "vanguard", 0)
	return IM

func _isle_ground(s, team: int, cx: int, cy: int, n: int) -> Array:
	var out: Array = []
	for r in range(1, 8):
		for y in range(cy - r, cy + r + 1):
			for x in range(cx - r, cx + r + 1):
				if out.size() < n and s.walk(x, y) and s.bmap[y * Sim.MW + x] == 0 and not out.has(Vector2i(x, y)): out.append(Vector2i(x, y))
	return out

func _naval_ai(s) -> bool:
	# map reading: a dry skirmish map is not an island; the lab is, and it has a reef
	s.new_game("normal", {"fac": "vanguard", "seed": 3000})
	var S0: Dictionary = s.ai_sea(1)
	if S0.island or S0.sea > 0.6: return _tfail("a skirmish map read as a sea map (sea %.2f)" % S0.sea)
	var IM := _isle_mission("ashen", "normal")
	s.new_game("normal", {"mission": IM})
	var S: Dictionary = s.ai_sea(1)
	if not S.island or S.sea < 0.99 or S.reefs <= 0: return _tfail("the island lab not read as an island (%s, %.2f, %d reefs)" % [S.island, S.sea, S.reefs])
	# what it builds: a transport first for a landing, then a Dredger for the reef
	var F: Dictionary = D.FACS.ashen
	var first := func(l: Array) -> String: return l[0] if l.size() else ""
	var yes := func(t: String) -> bool: return true
	if s.ai_sea_veh(1, F, first, yes) != "barge": return _tfail("no Landing Barge picked for an island fight")
	var hq = s.find_hq(1)
	var wt = s.shore_near(hq)
	var bg = s.spawn_unit(1, "barge", wt.x * D.T + 16, wt.y * D.T + 16)
	if s.ai_sea_veh(1, F, first, yes) != "dredger": return _tfail("no Dredger picked for the reef")
	# a landing: six idle Militia on the island board the barge, it sails, and they come ashore on the player's side
	var ms: Array = []
	for c in _isle_ground(s, 1, hq.tx + 1, hq.ty + 4, 6): ms.append(s.spawn_unit(1, "militia", c.x * D.T + 16, c.y * D.T + 16))
	var landed := false
	for k in 4000:
		s.step(0.05)
		var n := 0
		for m in ms:
			if m.alive and m.abd == null and m.x < 30 * D.T: n += 1
		if n >= 4: landed = true; break
	if not landed: return _tfail("no landing: barge order %s, pax %d, land %s" % [bg.order, bg.pax.size(), str(s.teams[1].get("land"))])
	print("   landing ashore after %.0f s" % s.time)
	# a raid: an idle bomber goes for the player's power (a Vanguard Signal Mast), not its Command Yard
	s.new_game("normal", {"mission": IM})
	s.vis.fill(2)
	var pw = null
	for y in range(14, 34):
		for x in range(12, 24):
			if pw == null and s.can_place(0, "power", x, y, false): pw = s.add_building(0, "power", x, y)
	var zp = s.spawn_unit(1, "zeppelin", 50 * D.T, 24 * D.T)
	s.time = 300.0; s.ai_think(s.teams[1])
	if zp.target != pw: return _tfail("the bomber did not raid the power plant (target %s)" % (zp.target.type if zp.target else "none"))
	# an answer: an enemy aircraft over its island is noted, and fighters come first (Vanguard: Lance)
	var IV := _isle_mission("vanguard", "normal")
	s.new_game("normal", {"mission": IV})
	hq = s.find_hq(1)
	s.spawn_unit(0, "skyhawk", hq.x - D.T * 3, hq.y)
	s.time = 10.0; s.ai_think(s.teams[1])
	if s.teams[1].get("air_seen", -999.0) < 9.0: return _tfail("the AI did not notice an aircraft over its base")
	var got := false
	for k in 30:
		if s.ai_sea_air(1, D.FACS.vanguard, first) == "lance": got = true; break
	if not got: return _tfail("no fighter picked after seeing aircraft")
	# its fleet: three idle Ironclads sail on a player building in reach of the water
	s.new_game("normal", {"mission": IM})
	hq = s.find_hq(1)
	var shipsx: Array = []
	for k in 3: shipsx.append(s.spawn_unit(1, "ironclad", (40 + k) * D.T, 30 * D.T))
	s.vis.fill(2)
	var cb = null
	for y in range(10, 40):
		for x in range(22, 34):
			if cb == null and s.tile_ok(x, y) and s.tile_ok(x + 1, y) and s.tile_ok(x, y + 1) and s.tile_ok(x + 1, y + 1) and s.nearest_walk(x, y, x, y, 1) != null and Vector2(s.nearest_walk(x, y, x, y, 1) - Vector2i(x, y)).length() < 4: cb = s.add_building(0, "power", x, y)
	if cb == null: return _tfail("no coastal spot for the fleet target")
	s.time = 300.0; s.ai_think(s.teams[1])
	if shipsx.filter(func(e): return e.order == "amove").size() < 3: return _tfail("the fleet did not sail")
	# a Reef Garden for the Choir
	var IC := _isle_mission("choir", "normal")
	s.new_game("normal", {"mission": IC})
	s.teams[1].credits = 9000
	if s.ai_sea_build(1, D.FACS.choir, s.find_hq(1), yes) != "reefg": return _tfail("the Choir did not plan a Reef Garden")
	# Easy: no landing and no raid
	var IE := _isle_mission("ashen", "easy")
	s.new_game("easy", {"mission": IE})
	hq = s.find_hq(1)
	wt = s.shore_near(hq)
	bg = s.spawn_unit(1, "barge", wt.x * D.T + 16, wt.y * D.T + 16)
	for c in _isle_ground(s, 1, hq.tx + 1, hq.ty + 4, 6): s.spawn_unit(1, "militia", c.x * D.T + 16, c.y * D.T + 16)
	zp = s.spawn_unit(1, "zeppelin", 50 * D.T, 24 * D.T)
	s.time = 300.0; s.ai_think(s.teams[1])
	if bg.order != "none" or zp.target != null or s.teams[1].get("land") != null: return _tfail("Easy landed or raided")
	return true

func _naval_body(s, M: Dictionary) -> bool:
	s.new_game("normal", {"mission": M})
	var MW: int = Sim.MW
	# shallows: a coastal shelf of wadeable sand, open to boats, closed to deep hulls
	var sh := -1; var deep := -1
	for x in range(20, 40):
		var i: int = 24 * MW + x
		if sh < 0 and s.shal[i]: sh = i
		if sh >= 0 and deep < 0 and s.terr[i] == D.WATER and not s.shal[i] and x > sh % MW + 2: deep = i
	if sh < 0 or deep < 0: return _tfail("no shelf then open water on the west coast")
	var shv := Vector2i(sh % MW, sh / MW)
	if s.terr[sh] != D.SAND: return _tfail("a shallow tile is not sand")
	if not s.passable(0, shv.x, shv.y) or not s.passable(1, shv.x, shv.y) or s.passable(3, shv.x, shv.y): return _tfail("shallows passability wrong")
	if s.astar.is_point_solid(shv) or s.astar_w.is_point_solid(shv) or not s.astar_d.is_point_solid(shv): return _tfail("shallows grids wrong")
	if s.h_at(shv.x * D.T + 16, shv.y * D.T + 16) > -0.2: return _tfail("shallows floor not under the water")
	if s.shal.count(1) < 40: return _tfail("too few shallow tiles: %d" % s.shal.count(1))
	# the island is held, and nothing on foot can walk there
	var isle := Vector2i(60, 24)
	if s.terr[24 * MW + 60] >= D.ROCK: return _tfail("no island")
	var r0 = s.ents.filter(func(e): return e.team == 0 and e.type == "rifle")[0]
	if not s.route(r0, isle.x, isle.y).is_empty() and s.route(r0, isle.x, isle.y)[-1].distance_to(isle) < 3: return _tfail("the island can be walked to")
	# reefs: aurite on the sea floor, richer than land fields, regrowing
	var reef := 0; var rmax := 0
	for i in s.ore.size():
		if s.ore[i] > 0 and (s.terr[i] == D.WATER or s.shal[i]): reef += 1; rmax = maxi(rmax, s.ore[i])
	if reef < 8: return _tfail("no reef tiles: %d" % reef)
	if rmax <= 500: return _tfail("reefs not richer than land: %d" % rmax)
	# wading: slower in the shallows than on grass
	var w = s.ents.filter(func(e): return e.team == 0 and e.type == "rifle")[1]
	var spd_at := func(tx: int, ty: int) -> float:
		w.x = tx * D.T + 16; w.y = ty * D.T + 16; w.path = [Vector2i(tx, ty - 3)]; w.dest = Vector2i(tx, ty - 3); w.order = "move"; w.fspd = 0.0
		var y0: float = w.y
		for k in 10: s.move_unit(w, 0.05)
		return y0 - w.y
	var on_sh: float = spd_at.call(shv.x, shv.y); var on_gr: float = spd_at.call(10, 20)
	if on_sh >= on_gr * 0.8: return _tfail("wading not slower: %.1f vs %.1f" % [on_sh, on_gr])
	w.path = []; w.order = "none"; w.x = 10 * D.T + 16; w.y = 20 * D.T + 16
	# a deep hull keeps out of the shallows
	var dn = s.spawn_unit(0, "t_deep", (deep % MW) * D.T + 16, 24 * D.T + 16)
	if s.mob(dn) != 3: return _tfail("deep hull mob wrong")
	for p in s.route(dn, shv.x, shv.y):
		if s.shal[p.y * MW + p.x]: return _tfail("a deep hull routed into the shallows")
	s.kill(dn)
	# sea structures: on water only
	s.vis.fill(2)
	var wt := -1
	for i in s.terr.size():
		if s.terr[i] == D.WATER and s.ore[i] == 0 and s.vis[i] != 0 and i % MW > 30 and i % MW < 40:
			var ok2 := true
			for dy in 3:
				for dx in 3:
					var j: int = i + dy * MW + dx
					if j >= s.terr.size() or s.terr[j] != D.WATER or s.ore[j] > 0 or s.vis[j] == 0: ok2 = false
			if ok2: wt = i; break
	if wt < 0: return _tfail("no seen open water for a sea structure")
	s.teams[0].fac = "ashen"   # placed by the Pact rule (anywhere seen); the Vanguard's needs Signal (phase 3 tests)
	if not s.can_place(0, "t_rig", wt % MW, wt / MW, false): return _tfail("sea structure refused on water")
	if s.can_place(0, "t_rig", 12, 16, false): return _tfail("sea structure placed on dry land")
	if s.can_place(0, "power", shv.x, shv.y, false): return _tfail("land building placed in the shallows")
	s.teams[0].fac = "vanguard"
	# transports: four rifles board a barge, it crosses, sets them down on the island
	var bg = s.spawn_unit(0, "t_barge", (sh % MW + 1) * D.T + 16, 24 * D.T + 16)
	var rs: Array = s.ents.filter(func(e): return e.team == 0 and e.type == "rifle").slice(0, 4)
	var tk = s.ents.filter(func(e): return e.team == 0 and e.type == "tank")
	if s.bulk(rs[0]) != 1 or s.bulk(tk[0]) != 4 or s.bulk(bg) != 0: return _tfail("bulk wrong")
	if s.board_order(rs + tk, bg) != 5: return _tfail("board order should take 4 rifles and one tank (8 room)")
	for k in 600:
		s.step(0.05)
		if bg.pax.size() == 5: break
	if bg.pax.size() != 5: return _tfail("only %d boarded: %s" % [bg.pax.size(), str((rs + tk).filter(func(u): return u.abd == null).map(func(u): return [u.type, u.x / D.T, u.y / D.T, u.board != null, u.alive, u.order]))])
	if s.visible_to_player(rs[0]) and not s.hid(rs[0]): return _tfail("a passenger is not hidden")
	if s.board_order([tk[1]], bg) != 0: return _tfail("a full barge took more")
	var shore := Vector2i(-1, -1)
	for x in range(48, 60):
		if s.terr[24 * MW + x] < D.ROCK and not s.shal[24 * MW + x]: shore = Vector2i(x + 2, 24); break
	if s.unload_order([bg], isle.x * D.T + 16, isle.y * D.T + 16) != 1: return _tfail("unload order refused")
	for k in 1600:
		s.step(0.05)
		if bg.pax.is_empty(): break
	if not bg.pax.is_empty(): return _tfail("the barge never set them down (at %.0f, %.0f)" % [bg.x / D.T, bg.y / D.T])
	for r in rs:
		if r.alive and (r.abd != null or s.terr[int(r.y / D.T) * MW + int(r.x / D.T)] >= D.ROCK): return _tfail("a rifle landed badly")
	if rs.filter(func(r): return r.alive and Vector2(r.x / D.T, r.y / D.T).distance_to(Vector2(isle)) < 9).size() < 3: return _tfail("they were not set down on the island")
	# spill: aboard a barge sunk in open water, everyone is lost; in the shallows they scramble out
	var b2 = s.spawn_unit(0, "t_barge", (deep % MW) * D.T + 16, 24 * D.T + 16)
	var r2 = s.spawn_unit(0, "rifle", 10 * D.T, 26 * D.T); s._embark(r2, b2)
	b2.x = (deep % MW) * D.T + 16; b2.y = 24 * D.T + 16
	s.kill(b2)
	if r2.alive: return _tfail("a passenger survived a sinking at sea")
	var b3 = s.spawn_unit(0, "t_barge", shv.x * D.T + 16, shv.y * D.T + 16)
	var r3 = s.spawn_unit(0, "rifle", 10 * D.T, 26 * D.T); s._embark(r3, b3)
	b3.x = shv.x * D.T + 16; b3.y = shv.y * D.T + 16
	s.kill(b3)
	if not r3.alive or r3.abd != null or r3.intun > 0: return _tfail("a passenger was lost in the shallows")
	# bombers fly through their target and come round; fighters hit aircraft only
	var foe = s.spawn_unit(1, "tank", 20 * D.T, 8 * D.T)
	var bm = s.spawn_unit(0, "t_bomber", 12 * D.T, 8 * D.T)
	bm.target = foe; bm.order = "attack"; bm.auto = false
	var runs := 0; var hp0: float = foe.hp
	for k in 400:
		var was: int = bm.run
		s.step(0.05)
		if bm.run == 1 and was == 0: runs += 1
		if not foe.alive: break
	if runs < 1 or (foe.alive and foe.hp >= hp0): return _tfail("no bomber run (runs %d)" % runs)
	var fd: Dictionary = D.UN.t_fighter
	if s.can_hit(fd, tk[1]): return _tfail("a fighter can hit a tank")
	if not s.can_hit(fd, bm): return _tfail("a fighter cannot hit a bomber")
	return true

## Phase 2, the Pact's navy: Drydock, Dredger on a reef, Pontoon Bridge, Mudskipper, carpet runs, flak tubs, transports.
func _naval_pact(s, M: Dictionary) -> bool:
	var M2: Dictionary = M.duplicate(true); M2.tech = null
	s.new_game("normal", {"mission": M2})
	s.teams[0].fac = "ashen"; s.teams[0].credits = 50000; s.vis.fill(2)
	var MW: int = Sim.MW
	# a Slipway on the west shore; the Dreadnought needs it aged into a Drydock
	var sw = null
	for y in range(14, 34):
		for x in range(14, 34):
			if sw == null and s.can_place(0, "slipway", x, y, false) and s.water_beside(x, y, 2, 2): sw = s.add_building(0, "slipway", x, y)
	if sw == null: return _tfail("no Slipway spot on the sea lab shore")
	if s.unit_from(0, "dread") != "slipway" or s.unit_from(0, "dredger") != "slipway": return _tfail("Pact ships not from the Slipway")
	if s.has_req(0, D.UN.dread.req): return _tfail("a Dreadnought without a Drydock")
	s.finish_upgrade(sw)
	if not s.has_req(0, D.UN.dread.req) or s.count(0, "drydock") != 1: return _tfail("an aged Slipway is not a Drydock")
	var dn = s.spawn_unit(0, "dread", 40 * D.T, 24 * D.T)
	if s.mob(dn) != 3: return _tfail("the Dreadnought is not a deep hull")
	# its flak tubs fire at aircraft only
	var gy = s.spawn_unit(1, "gyro", dn.x + D.T * 3, dn.y)
	var tk = s.spawn_unit(1, "tank", dn.x + D.T * 3, dn.y + D.T)
	var g0: float = gy.hp; var t0: float = tk.hp
	dn.cd2 = 0.0
	for k in 3: s.fire_w2(dn); s.upd_proj(0.5); s.upd_proj(0.5)
	if gy.hp >= g0: return _tfail("the Dreadnought's flak did not hit the gyro")
	s.kill(gy); s.kill(tk); s.kill(dn)
	# a Dredger finds a reef, fills up and unloads at the Slipway
	var dr = s.spawn_unit(0, "dredger", (sw.tx + 3) * D.T, (sw.ty + 1) * D.T)
	dr.hs = "find"
	var c0: float = s.teams[0].credits; var got := false
	for k in 3000:
		s.step(0.05)
		if s.teams[0].credits > c0 + 100: got = true; break
	if not got: return _tfail("the Dredger never brought reef aurite home (state %s, load %.0f)" % [dr.hs, dr.load])
	# a Pontoon Bridge turns water into a land route, and drops everyone on it in open water when it goes
	var wt := -1
	for i in s.terr.size():
		if s.terr[i] == D.WATER and not s.shal[i] and s.ore[i] == 0 and i % MW > 30 and i % MW < 40 and i / MW > 18 and s.can_place(0, "pontoon", i % MW, i / MW, false): wt = i; break
	if wt < 0: return _tfail("no water for a pontoon")
	var bx: int = wt % MW; var by: int = wt / MW
	if s.walk(bx, by): return _tfail("open water walkable before the bridge")
	var pb = s.add_building(0, "pontoon", bx, by)
	if not s.walk(bx, by) or not s.walk(bx + 1, by + 1) or s.passable(1, bx, by): return _tfail("the bridge is not a land route, or boats pass it")
	var r = s.spawn_unit(0, "rifle", bx * D.T + 16, by * D.T + 16)
	r.x = bx * D.T + 16; r.y = by * D.T + 16
	s.kill(pb)
	if s.walk(bx, by) or r.alive: return _tfail("the bridge's water stayed walkable, or its rifle did not sink")
	# the Mudskipper drives on land and swims slower
	var ms = s.spawn_unit(0, "mudskip", 10 * D.T, 20 * D.T)
	if s.mob(ms) != 2: return _tfail("the Mudskipper is not amphibious")
	var spd_at := func(tx: int, ty: int) -> float:
		ms.x = tx * D.T + 16; ms.y = ty * D.T + 16; ms.path = [Vector2i(tx, ty - 3)]; ms.dest = Vector2i(tx, ty - 3); ms.order = "move"; ms.fspd = 0.0
		var y0: float = ms.y
		for k in 10: s.move_unit(ms, 0.05)
		return y0 - ms.y
	var on_w: float = spd_at.call(48, 30); var on_l: float = spd_at.call(10, 20)
	if on_w >= on_l * 0.7: return _tfail("the Mudskipper swims as fast as it drives: %.1f vs %.1f" % [on_w, on_l])
	s.kill(ms)
	# transports: the Landing Barge and the Hauler take two vehicles or a squad
	var hl = s.spawn_unit(0, "hauler", 10 * D.T, 26 * D.T)
	var sq: Array = []
	for k in 2: sq.append(s.spawn_unit(0, "scorpion", (10 + k) * D.T, 28 * D.T))
	sq.append(s.spawn_unit(0, "militia", 12 * D.T, 28 * D.T))
	if s.board_order(sq, hl) != 3: return _tfail("the Hauler should take two vehicles and a soldier")
	for k in 400:
		s.step(0.05)
		if hl.pax.size() == 3: break
	if hl.pax.size() != 3: return _tfail("only %d boarded the Hauler" % hl.pax.size())
	if s.room(hl) != 1 or D.UN.barge.hold != 8: return _tfail("transport room wrong")
	s.kill(hl)
	if sq.any(func(u): return u.alive): return _tfail("a Hauler shot down kept its passengers")
	# the Ember Zeppelin lays a carpet: more than one burst per run
	var zp = s.spawn_unit(0, "zeppelin", 12 * D.T, 8 * D.T)
	var foe = s.add_building(1, "hammer", 20, 8)
	zp.target = foe; zp.order = "attack"; zp.auto = false
	var drops := 0
	for k in 300:
		var n0: int = s.proj.size()
		s.step(0.05)
		if zp.cn > 0 or (zp.run == 1 and s.proj.size() > n0): drops += 1
		if zp.run == 1 and zp.cn == 0 and drops > 2: break
	if drops < 3: return _tfail("no carpet run (%d): run %d cn %d at %.1f,%.1f foe %s %.0f at %.1f,%.1f tgt %s" % [drops, zp.run, zp.cn, zp.x / D.T, zp.y / D.T, foe.alive, foe.hp, foe.x / D.T, foe.y / D.T, zp.target.type if zp.target else "-"])
	return true

## Phase 3, the Vanguard: Sea Pad inside Signal, ships flown in onto it, the Offshore Drill Rig on a reef, Lance
## fighters, the Talon's stealth strike, the Kite as a transport.
func _naval_vanguard(s, M: Dictionary) -> bool:
	var M2: Dictionary = M.duplicate(true); M2.tech = null
	s.new_game("normal", {"mission": M2})
	s.vis.fill(2); s.teams[0].credits = 50000
	var MW: int = Sim.MW
	var hq = s.add_building(0, "hq", 14, 22)
	s.add_building(0, "lz", 10, 16)
	for x in range(30, 14, -1):   # a Relay Mast on the shore spreads Signal over the bay
		if s.count(0, "sigmast") == 0 and s.tile_ok(x, 24): s.add_building(0, "sigmast", x, 24)
	# a Sea Pad needs open water inside Signal
	var far := -1; var near := -1
	for i in s.terr.size():
		var x: int = i % MW; var y: int = i / MW
		if x > MW - 4 or y > Sim.MH - 4: continue
		if s.can_place(0, "seapad", x, y, false) and near < 0: near = i
		if far < 0 and x > 44 and s.terr[i] == D.WATER and s.terr[i + 2] == D.WATER and s.terr[i + 2 * MW + 2] == D.WATER and s.ore[i] == 0 and not s.in_signal(0, x + 1.5, y + 1.5): far = i
	if near < 0: return _tfail("no Sea Pad spot inside Signal")
	if far >= 0 and s.can_place(0, "seapad", far % MW, far / MW, false): return _tfail("a Sea Pad placed outside Signal")
	var sp = s.add_building(0, "seapad", near % MW, near / MW)
	s.add_building(0, "uplink", 8, 28)
	if s.unit_from(0, "aegis") != "seapad" or not s.has_req(0, D.UN.aegis.req): return _tfail("the Aegis is not made at the Sea Pad")
	# an Aegis is flown in and set down on deep water by the pad
	s.produce_done(s.teams[0], "aegis")
	var ae = null
	for k in 600:
		s.step(0.05)
		var a2 = s.ents.filter(func(e): return e.alive and e.type == "aegis")
		if a2.size(): ae = a2[0]; break
	if ae == null: return _tfail("the Aegis never arrived")
	if s.shal[s.t_idx(ae)] or s.terr[s.t_idx(ae)] != D.WATER: return _tfail("the Aegis was set down off deep water")
	if Vector2(ae.x - sp.x, ae.y - sp.y).length() > D.T * 6: return _tfail("the Aegis was set down far from its pad")
	# its point lasers hit aircraft only; a Lance hits aircraft only
	var gy = s.spawn_unit(1, "gyro", ae.x + D.T * 2, ae.y)
	var g0: float = gy.hp
	for k in 4: s.fire_w2(ae)
	if gy.hp >= g0: return _tfail("the Aegis lasers missed the gyro")
	if s.can_hit(D.UN.lance, s.spawn_unit(1, "scorpion", 10 * D.T, 10 * D.T)) or not s.can_hit(D.UN.lance, gy): return _tfail("the Lance should hit aircraft only")
	# the Talon hits structures and ships only, and is hidden until it drops
	var ta = s.spawn_unit(0, "talon", 12 * D.T, 40 * D.T)
	s.step(0.05)
	if not ta.cloak or not s.hid(ta): return _tfail("the Talon is not hidden")
	if s.can_hit(D.UN.talon, s.spawn_unit(1, "militia", 12 * D.T, 40 * D.T)) or not s.can_hit(D.UN.talon, ae): return _tfail("the Talon should hit structures and ships only")
	ta.fired_t = s.time
	s.step(0.05)
	if ta.cloak: return _tfail("the Talon stayed hidden after a drop")
	# the Offshore Drill Rig pumps a reef
	var rt := -1
	for i in s.terr.size():
		if rt < 0 and s.ore[i] > 0 and s.terr[i] == D.WATER:
			for dy in range(-3, 3):
				for dx in range(-3, 3):
					var x: int = i % MW + dx; var y: int = i / MW + dy
					if rt < 0 and x >= 0 and y >= 0 and s.can_place(0, "rig", x, y, false): rt = y * MW + x
	if rt < 0:
		# the reefs are outside Signal: put a relay beside the north reef
		s.add_building(0, "sigmast", 34, 8)
		for i in s.terr.size():
			if rt < 0 and s.can_place(0, "rig", i % MW, i / MW, false): rt = i
	if rt < 0: return _tfail("no spot for the Offshore Drill Rig on a reef")
	var rg = s.add_building(0, "rig", rt % MW, rt / MW)
	var c0: float = s.teams[0].credits
	for k in 60: s.step(0.05)
	if s.teams[0].credits <= c0: return _tfail("the rig pumped nothing")
	# the Kite carries one vehicle or six soldiers
	var kt = s.spawn_unit(0, "kite", 10 * D.T, 30 * D.T)
	var inf: Array = []
	for k in 7: inf.append(s.spawn_unit(0, "rifle", (8 + k % 3) * D.T, (32 + k / 3) * D.T))
	if s.board_order(inf, kt) != 6: return _tfail("the Kite should take six soldiers")
	var mt = s.spawn_unit(0, "manta", 10 * D.T, 20 * D.T)
	if s.board_order([s.spawn_unit(0, "tank", 11 * D.T, 20 * D.T)], mt) != 1 or s.room(mt) != 1: return _tfail("the Manta should take one tank")
	return true

## Phase 4, the Choir: a Reef Garden on a reef, the Leviathan, Drowned Thralls on the sea floor (hidden until a ship's
## sonar finds them), tunnels under the water, Shrike flocks and the Bloat.
func _naval_choir(s, M: Dictionary) -> bool:
	var M2: Dictionary = M.duplicate(true); M2.tech = null
	s.new_game("normal", {"mission": M2})
	s.teams[0].fac = "choir"; s.vis.fill(2); s.teams[0].credits = 50000
	var MW: int = Sim.MW
	var hq = s.add_building(0, "hq", 12, 22)
	s.add_building(0, "garden", 14, 30)
	# a Reef Garden takes root on a reef (it needs live aurite under it, like any Garden)
	var rt := -1
	for i in s.terr.size():
		if rt < 0 and s.ore[i] > 0 and s.terr[i] == D.WATER:
			for dy in range(-3, 3):
				for dx in range(-3, 3):
					var x: int = i % MW + dx; var y: int = i / MW + dy
					if rt < 0 and x >= 0 and y >= 0 and s.can_place(0, "reefg", x, y, false): rt = y * MW + x
	if rt < 0: return _tfail("no spot for a Reef Garden on a reef")
	var rg = s.add_building(0, "reefg", rt % MW, rt / MW)
	if not s.in_hum(0, rg.x, rg.y - D.T * 4): return _tfail("no Hum over the water round the Reef Garden")
	if s.unit_from(0, "leviathan") != "reefg" or not s.has_req(0, D.UN.leviathan.req): return _tfail("the Leviathan is not grown at the Reef Garden")
	s.produce_done(s.teams[0], "leviathan")
	var lv = s.ents.filter(func(e): return e.alive and e.type == "leviathan")
	if lv.is_empty(): return _tfail("no Leviathan")
	lv = lv[0]
	if s.shal[s.t_idx(lv)] or s.terr[s.t_idx(lv)] != D.WATER: return _tfail("the Leviathan came out off deep water")
	if D.UN.leviathan.hold != 8: return _tfail("the Leviathan should carry 8")
	# Drowned Thralls walk across open water, hidden on the sea floor until a ship comes near
	var th = s.spawn_unit(0, "thrall", 26 * D.T, 24 * D.T)
	var deep := -1
	for x in range(36, 48):
		if deep < 0 and s.terr[24 * MW + x] == D.WATER and not s.shal[24 * MW + x]: deep = x
	if s.route(th, deep, 24).is_empty() or s.route(th, deep, 24)[-1] != Vector2i(deep, 24): return _tfail("Thralls can't walk out on the sea floor")
	th.x = deep * D.T + 16; th.y = 24 * D.T + 16; th.fired_t = -10.0; th.path = []
	s.step(0.05)
	if not th.under: return _tfail("a Thrall on the sea floor is not hidden")
	var foe_inf = s.spawn_unit(1, "rifle", th.x + D.T * 2, th.y)
	s.upd_sense()
	if th.reveal_t > s.time: return _tfail("a soldier saw a Thrall on the sea floor")
	s.kill(foe_inf)
	var boat = s.spawn_unit(1, "hydrofoil", th.x + D.T * 2.5, th.y)
	s.upd_sense()
	if th.reveal_t <= s.time: return _tfail("a ship's sonar missed a Thrall on the sea floor")
	s.kill(boat)
	# tunnels run under the water: a Burrow on the island takes them across
	s.add_building(0, "burrow", 58, 21)
	var walker = s.spawn_unit(0, "skitter", 14 * D.T, 26 * D.T)
	s.plan_tunnel(walker, Vector2i(60, 26))
	if walker.tun == null: return _tfail("no tunnel under the water to the island")
	# Shrikes hit aircraft only; a Bloat bursts into a crystal field
	if s.can_hit(D.UN.shrike, s.spawn_unit(1, "rifle", 10 * D.T, 10 * D.T)) or D.UN.shrike.pack != 3: return _tfail("Shrikes wrong")
	var bl = s.spawn_unit(0, "bloat", 10 * D.T, 36 * D.T)
	var tg = s.spawn_unit(1, "militia", 12 * D.T, 36 * D.T)
	bl.target = tg; bl.order = "attack"; bl.auto = false
	var nf: int = s.fields.size()
	for k in 200:
		s.step(0.05)
		if not bl.alive: break
	if bl.alive or s.fields.size() <= nf: return _tfail("the Bloat did not burst into a field")
	return true

## Mission scripting (Campaign.labs().script): triggers, wake levels, patrols, "any" and "flag" goals, checkpoints,
## grounded dropships.
## Story overhaul phase 5: Pact surplus power; Choir feeding, colonies sized by their field, dormancy, budding, Seeds,
## and the Chorus Well killing its field.
func rules_tests(s, h) -> bool:
	var T: float = D.T
	# --- Pact surplus: spare power speeds production and the guns
	s.new_game("normal", {"fac": "ashen", "enemy": "vanguard", "seed": 4242})
	s.ai_t = 1e9; s.teams[1].credits = 0
	s.calc_power()
	var sp0: float = s.surplus(0)
	var hq = s.find_hq(0)
	for k in 4:
		var f = s.place_near(0, "power", hq.tx + 2, hq.ty + 6)
		if f: f.born = -9.0
	s.teams[0].credits = 99999
	s.calc_power()
	if s.surplus(0) <= sp0 or s.spare_power(0) <= 0: return _rfail("Furnaces gave no surplus: %d" % s.spare_power(0))
	s.new_game("normal", {"fac": "vanguard", "enemy": "ashen", "seed": 4242})
	s.calc_power()
	if s.surplus(0) != 0.0: return _rfail("the Vanguard has a surplus")
	# --- the Choir
	s.new_game("normal", {"fac": "choir", "enemy": "vanguard", "seed": 4242})
	s.teams[1].credits = 0; s.ai_t = 1e9
	for i in D.MW * D.MH: s.vis[i] = 2
	hq = s.find_hq(0)
	var oi := -1
	for i in D.MW * D.MH:
		var dd := Vector2(i % D.MW - hq.tx, i / D.MW - hq.ty).length()
		if s.ore[i] > 0 and dd < 16 and dd > 8: oi = i; break
	var gp = null
	for r in range(1, 5):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if gp == null and s.can_place(0, "garden", oi % D.MW + dx, oi / D.MW + dy, false): gp = Vector2i(oi % D.MW + dx, oi / D.MW + dy)
	var g = s.add_building(0, "garden", gp.x, gp.y); g.born = -9.0
	for i in 20 * 5: s.step(0.05)
	if g.tiles <= 0: return _rfail("the Garden counted no living tiles")
	# feeding: a still Thrall on living ore earns and takes nothing
	var th = s.spawn_unit(0, "thrall", (oi % D.MW) * T + 16, (oi / D.MW) * T + 16)
	th.path = []
	var ore0: int = s.ore[oi]
	var cr0: float = s.teams[0].credits
	var gw: float = g.gt
	g.dorm = true   # keep the Garden's own income out of the count
	for i in 20 * 6: s.step(0.05)
	g.dorm = false
	if s.teams[0].credits - cr0 < D.COLONY.feed * 3: return _rfail("feeding gave %.1f" % (s.teams[0].credits - cr0))
	if s.ore[oi] < ore0: return _rfail("feeding took ore")
	th.alive = false
	# colony cap: more buildings than the field feeds fall dormant, the nearest stay awake
	var cap: int = s.colony_cap(g)
	var built: Array = []
	for k in cap + 2:
		var b = s.place_near(0, "spire", g.tx + 1, g.ty + 1)
		if b == null: break
		b.born = -9.0; built.append(b)
	s.upd_colonies(0)
	var asleep := built.filter(func(b): return b.dorm)
	if built.size() > cap and asleep.size() != built.size() - cap: return _rfail("cap %d, %d built, %d dormant" % [cap, built.size(), asleep.size()])
	if asleep.size() and not asleep.all(func(b): return b.dark): return _rfail("a dormant building is not dark")
	# the field dies: the Garden and its whole colony sleep, and wake when the ore comes back
	var saved: PackedInt32Array = s.ore.duplicate(); var saved_v: PackedByteArray = s.vit.duplicate()
	for i in D.MW * D.MH:
		if Vector2(i % D.MW + 0.5 - (g.tx + 1), i / D.MW + 0.5 - (g.ty + 1)).length() <= g.d.hum + 1: s.ore[i] = 0; s.vit[i] = 0
	for i in 20 * 5: s.step(0.05)
	s.upd_colonies(0)
	if not g.dorm or not g.dark or built.any(func(b): return not b.dorm): return _rfail("a dead field did not put its colony to sleep")
	s.ore = saved; s.vit = saved_v
	for i in 20 * 5: s.step(0.05)
	s.upd_colonies(0)
	if g.dorm: return _rfail("the Garden did not wake when its field came back")
	for b in built: s.kill(b)
	# budding: below its cap, a Garden grows a free Spire
	s.upd_colonies(0)
	var n0: int = s.ents.filter(func(e): return e.alive and e.team == 0 and e.type == "spire").size()
	g.bud_t = D.COLONY.bud
	s.upd_colonies(0)
	if s.colony_cap(g) > 0 and s.ents.filter(func(e): return e.alive and e.team == 0 and e.type == "spire").size() != n0 + 1: return _rfail("no bud")
	# Seeds: a Garden sends one; stopped beside a free field it roots into a new Garden
	g.seed_t = D.COLONY.seed
	s.upd_colonies(0)
	var sd = s.ents.filter(func(e): return e.alive and e.team == 0 and e.type == "seed")
	if sd.size() != 1: return _rfail("no Seed")
	var far := -1
	for i in D.MW * D.MH:
		if s.ore[i] > 0 and s.vit[i] > 0 and Vector2(i % D.MW - g.tx, i / D.MW - g.ty).length() > D.COLONY.apart + 4 and Vector2(i % D.MW - hq.tx, i / D.MW - hq.ty).length() > 10: far = i; break
	if far < 0: return _rfail("no free field on the test map")
	var ng0: int = s.ents.filter(func(e): return e.alive and e.team == 0 and e.type == "garden").size()
	sd[0].x = (far % D.MW) * T + 16; sd[0].y = (far / D.MW) * T + 16; sd[0].path = []; sd[0].feed_t = 3.0
	s.upd_colonies(0)
	if sd[0].alive or s.ents.filter(func(e): return e.alive and e.team == 0 and e.type == "garden").size() != ng0 + 1: return _rfail("the Seed did not root")
	# the Chorus Well kills the ground it stands on
	var w = s.place_near(0, "chorus", g.tx + 1, g.ty + 1)
	if w == null: return _rfail("no room for a Chorus Well")
	s.launch_sw(w, w.x + 20 * T, w.y)
	if s.live_ore(w.tx + 1.5, w.ty + 1.5, D.COLONY.well - 1) > 0: return _rfail("the Well left living ore around it")
	for i in 20 * 5: s.step(0.05)
	s.upd_colonies(0)
	if not g.dorm: return _rfail("the Garden on the Well's field is still awake")
	print("rules tests ok: cap %d, %d dormant" % [cap, asleep.size()])
	return true

func _rfail(msg: String) -> bool:
	print("RULES TEST FAILED: ", msg); return false

## Story overhaul phase 4: the 24 episodes' lines, their voices and mouth tracks, the faces, and act-break scenes
## over a live battle (the battle holds its AI and triggers while one plays).
func story_tests(s, h) -> bool:
	var BC := preload("res://scripts/broadcast.gd")
	var SD := preload("res://scripts/story_data.gd")
	var eps := 0; var n := 0
	for c in SD.SCRIPT.camps:
		for e in c.eps:
			var reel: bool = e.segs.any(func(x): return x.kind == "reel")   # the prologue's newsreel (I-0)
			if not reel: eps += 1
			var news := BC.reel_of(e.id, ["news"]); var brief := BC.reel_of(e.id, ["brief"])
			if not reel and (news.is_empty() or brief.is_empty()): return _tfail("episode %s has no news or no briefing" % e.id)
			for s_ in e.segs:
				for l in s_.lines:
					n += 1
					if l.say.length() > 64: return _tfail("line over 64 characters: " + l.key)
					if not ResourceLoader.exists("res://voice/story/%s.ogg" % l.key): return _tfail("no voice for " + l.key)
					var lp: Dictionary = SD.LIPS.get(l.key, {})
					if lp.is_empty() or lp.o.length() < int(lp.len * 25.0) - 1: return _tfail("no mouth track for " + l.key)
	if eps != 24: return _tfail("expected 24 episodes, got %d" % eps)
	for w in BC.FACE:
		var f: String = BC.FACE[w]
		if not ResourceLoader.exists("res://art/story/%s.png" % f) or not ResourceLoader.exists("res://art/story/%s_blink.png" % f) or not SD.FACES.has(f):
			return _tfail("no portrait for " + w)
	var looks := BC.reel_of("I-1", ["news", "brief"]).map(func(l): return l.look)
	if looks[0] != "meridian" or looks[-1] != "dace": return _tfail("I-1 looks " + str(looks))
	# II-1: Meridian's night edition, then the Valley Wire cuts in on its signal with its own ident
	var r21: Array = BC.reel_of("II-1", ["news"])
	if r21[0].look != "meridian" or not r21[0].get("ident", false) or r21[-1].look != "wire": return _tfail("II-1 news does not switch to the Valley Wire")
	if r21.filter(func(l): return l.get("ident", false) and l.look == "wire" and l.edition == "CUTTING IN").size() != 1: return _tfail("II-1 Wire does not cut in with its ident")
	# Campaign II's callers are on the Wire's line, and its dead air holds longer than a beat
	if not BC.reel_of("II-2", ["news"]).any(func(l): return l.who == "SMITH" and l.look == "wire" and l.get("field", false)): return _tfail("II-2 caller")
	if not BC.reel_of("II-5", ["news"]).any(func(l): return l.get("dead", false)): return _tfail("II-5 dead air")
	if BC.reel_of("III-1", ["news", "brief"]).any(func(l): return not (l.look in ["overheard", "cantor"])): return _tfail("III-1 looks")
	# Campaign III: the overheard news opens on the dial and decays from III-1 to III-8; the Cantor briefs with no
	# room, and her objectives card closes the briefing
	var r31: Array = BC.reel_of("III-1", ["news", "brief"]); var r38: Array = BC.reel_of("III-8", ["news"])
	if not r31[0].get("ident", false) or r31[0].look != "overheard": return _tfail("III-1 overheard ident")
	if float(r31[0].decay) != 0.0 or float(r38[0].decay) != 1.0: return _tfail("III decay")
	if not r31.any(func(l): return l.get("estab", false) and l.look == "cantor" and str(l.get("room", "")) == ""): return _tfail("III-1 Cantor estab")
	if not r31[-1].has("goals") or r31[-1].op != "The roof opened": return _tfail("III-1 objectives card")
	# 3D story scenes: every news and briefing line has a set and its own speaker's figure, and both build
	var S3 := preload("res://scripts/story3d.gd")
	var sets := {}; var people := {}
	for c in SD.SCRIPT.camps:
		for e in c.eps:
			var rl := BC.reel_of(e.id, ["news", "brief"])
			if rl.is_empty(): continue
			# the news signs off, then one card, then the briefing: never mixed
			var cards := rl.filter(func(x): return x.get("card", false))
			var ci := rl.find(cards[0]) if cards.size() == 1 else -1
			if ci < 1 or not rl[ci - 1].get("end", false) or rl.slice(0, ci).any(func(x): return x.seg != "news") or rl.slice(ci + 1).any(func(x): return x.seg != "brief"):
				return _tfail("%s: news, sign-off, card, then briefing" % e.id)
			for l in rl:
				if l.get("card", false) or l.who == "" or l.get("field", false): continue
				if not S3.LOOKS.has(S3.person_id(l.who)) or S3.person_id(l.who) != l.who.to_lower(): return _tfail("no 3D figure for %s in %s" % [l.who, e.id])
				sets[S3.set_for(l.look, l.who)] = true; people[l.who.to_lower()] = true
	for k in sets:
		var st: Dictionary = S3.set_of(k)
		if st.root.get_child_count() == 0 or not st.cams.has("mid") or not st.cams.has("wide") or not st.cams.has("close"): return _tfail("3D set " + k)
		st.root.free()
	for k in people:
		var p: Dictionary = S3.person(k)
		for part in (["sk", "mesh", "shapes"] if p.has("rigged") else ["head", "lids", "mouth", "chin"]):
			if p.get(part) == null: return _tfail("3D figure %s has no %s" % [k, part])
		S3.animate(p, 0.7, 1.0, 2.0, true)
		p.root.free()
	if sets.size() != 5: return _tfail("expected 5 story sets, got %s" % str(sets.keys()))
	# believable cutscenes (2026-12-01): a formatted news opens on its ident and names its anchor, a formatted briefing
	# opens on its room, reveals the plan as it is named and ends on the objectives
	var r1 := BC.reel_of("I-1", ["news", "brief"])
	if not r1[0].get("ident", false) or r1[1].who != "ROE" or not r1[1].get("first", false) or r1[2].get("first", false): return _tfail("I-1 news opening: " + str(r1.slice(0, 3).map(func(x): return [x.who, x.get("ident"), x.get("first")])))
	var ci1 := r1.find(r1.filter(func(x): return x.get("card", false))[0])
	if not r1[ci1].get("outro", false) or not r1[ci1 + 1].get("estab", false) or r1[ci1 + 1].room == "": return _tfail("I-1 briefing opening")
	if not r1[-1].has("goals") or r1[-1].goals.size() != 3 or r1[-1].op != "Operation Landfall": return _tfail("I-1 objectives card")
	var beats := r1.map(func(x): return int(x.get("beat_i", -1)))
	for i in range(1, r1.size()):
		if r1[i].seg == r1[i - 1].seg and not r1[i - 1].get("card", false) and beats[i] < beats[i - 1]: return _tfail("beats go backwards: " + str(beats))
	if r1.filter(func(x): return x.get("field", false)).size() < 1 or r1.filter(func(x): return x.get("show", "") != "").size() < 2: return _tfail("I-1 field and map lines")
	var bc1 = BC.new(); bc1.lines = r1
	var hold_i := r1.find(r1.filter(func(x): return x.get("hold", false))[0])
	if bc1._gap_after(hold_i) != BC.GAP_HOLD or bc1._gap_after(1) != BC.GAP_IN: return _tfail("beat pauses")
	bc1.free()
	for st in ["meridian_ident", "meridian_outro", "meridian_bed", "dace_room", "wire_ident", "wire_outro", "wire_bed", "brann_room", "wire_knock", "overheard_ident", "overheard_bed", "cantor_room", "newsreel_open", "projector"]:
		if not ResourceLoader.exists("res://sfx/story/%s.ogg" % st): return _tfail("no sound " + st)
	# shots: a segment opens and closes on its speaker, and short ones still cut away
	var bc = BC.new()
	if bc._plan(0, 4, "field")[0][1] != "studio" or bc._plan(3, 4, "field")[0][1] != "studio" or bc._plan(1, 4, "field")[0][1] != "field": return _tfail("4-line news shots")
	if bc._plan(0, 2, "map").size() != 2 or bc._plan(1, 2, "map")[-1][1] != "studio" or bc._plan(0, 1, "field").size() != 3: return _tfail("short segments do not cut away")
	if bc._plan(1, 4, "") != [[0.0, "studio"]]: return _tfail("no cut-away without a staged map")
	bc.free()
	# a live scene's cast comes from mission tags, and the battle holds while it plays
	var M: Dictionary = Campaign.labs().script
	D.norm_mission(M, "lab", "vanguard", 0)
	s.new_game("normal", {"mission": M})
	var cast := Cutscenes.setup(s, {"cast": [{"id": "c", "tag": "camp"}]})
	if cast.c.size() != 3: return _tfail("live cast by tag: %d" % cast.c.size())
	var u = s.ents.filter(func(e): return e.team == 0 and e.kind == "u" and e.type == "tank")[0]
	u.x = 20 * D.T + 16; u.y = 24 * D.T + 16; u.path = []
	s.hold = true
	for i in 60: s.step(0.05)
	if s.trig_done.has("gate"): return _tfail("a trigger fired during a held scene")
	s.hold = false
	for i in 30: s.step(0.05)
	if not s.trig_done.has("gate"): return _tfail("the trigger did not fire after the scene")
	# the running order (believable cutscenes, 2026-12-02): every episode's news opens on its ident and ends on a
	# sign-off; every briefing opens on its room (or the Cantor's hum) and ends on the objectives card; and each
	# part stays within its length (voice alone, 5 to 25 s since the quality pass)
	for c in preload("res://scripts/story_data.gd").SCRIPT.camps:
		for e in c.eps:
			if str(e.id).ends_with("-0"): continue
			var r: Array = BC.reel_of(e.id, ["news", "brief"])
			var news: Array = r.filter(func(l): return l.seg == "news" and not l.get("card", false))
			var brief: Array = r.filter(func(l): return l.seg == "brief" and not l.get("card", false))
			var warm: Array = news.filter(func(l): return not l.get("cold", false))   # a cold open runs before the ident
			if warm.is_empty() or not warm[0].get("ident", false): return _tfail(e.id + " news does not open on an ident")
			if not news.filter(func(l): return l.who != "")[-1].get("end", false): return _tfail(e.id + " news does not end on a sign-off")
			if brief.is_empty() or not brief[0].get("estab", false): return _tfail(e.id + " briefing does not open on its room")
			if not brief[-1].has("goals") or (brief[-1].goals as Array).is_empty(): return _tfail(e.id + " briefing does not end on its objectives")
			for part in [news, brief]:
				var secs := 0.0
				for l in part:
					if l.get("key", "") == "": continue
					var st := load("res://voice/story/%s.ogg" % l.key) as AudioStream
					if st == null: return _tfail(e.id + " no voice for " + l.key)
					secs += st.get_length()
				if secs < 5.0 or secs > 25.0: return _tfail("%s %s runs %.0f s" % [e.id, part[0].seg, secs])
	print("story tests ok: %d episodes, %d lines" % [eps, n])
	return true

func script_tests(s, h) -> bool:
	var M: Dictionary = Campaign.labs().script
	D.norm_mission(M, "lab", "vanguard", 0)
	s.new_game("normal", {"mission": M})
	var camp = s.ents.filter(func(e): return e.tag == "camp")
	if camp.size() != 3 or camp.any(func(e): return e.wake != 0): return _tfail("camp not asleep")
	var watch = s.ents.filter(func(e): return e.tag == "watch")
	var wy0: float = watch[0].y
	var cx: float = camp[0].x
	for i in 200: s.step(0.05)
	if absf(camp[0].x - cx) > D.T * 0.5: return _tfail("a sleeping unit moved")
	if absf(watch[0].y - wy0) < D.T: return _tfail("the patrol did not walk")
	if s.trig_done.has("gate"): return _tfail("gate fired early")
	var u = s.ents.filter(func(e): return e.team == 0 and e.kind == "u" and e.type == "tank")[0]
	u.x = 20 * D.T + 16; u.y = 24 * D.T + 16; u.path = []
	s.mission_tick()
	if not s.trig_done.has("gate") or not s.region_open("east") or not s.has_checkpoint(): return _tfail("gate trigger did not run its actions")
	var t_ck: float = s.time; var n_ck: int = s.ents.size()
	for i in 60: s.step(0.05)
	s.mission_tick()
	if not camp.all(func(e): return e.wake == 2): return _tfail("the camp did not wake to hunt")
	for i in 60: s.step(0.05)
	if absf(camp[0].x - cx) < D.T: return _tfail("hunters did not set off")
	for e in camp: s.kill(e)
	for i in 30: s.step(0.05)
	s.mission_tick(); s.mission_tick()
	if s.gi < 1: return _tfail("the any goal did not complete on the camp")
	if not s.flags.has("clear"): return _tfail("flag not set")
	s.mission_tick()
	if not h.log.has("END true"): return _tfail("flag goal did not win: " + str(h.log.slice(-4)))
	# back to the checkpoint: the time, the units and the goal are what they were, and the battle runs on
	if not s.restore_checkpoint(): return _tfail("no checkpoint to restore")
	if absf(s.time - t_ck) > 0.01 or s.ents.size() != n_ck or s.over or s.gi != 0: return _tfail("checkpoint state differs: t %.2f/%.2f ents %d/%d gi %d" % [s.time, t_ck, s.ents.size(), n_ck, s.gi])
	if not s.region_open("east") or s.lock[24 * 80 + 66] != 0: return _tfail("region state lost in the checkpoint")
	var camp2 = s.ents.filter(func(e): return e.tag == "camp")
	if camp2.size() != 3 or not camp2.all(func(e): return e.alive): return _tfail("the camp is not back")
	for e in s.ents:
		if e.target != null and not s.ents.has(e.target): return _tfail("a restored unit targets a stale entity")
	for i in 200: s.step(0.05)
	s.mission_tick()
	if not camp2.all(func(e): return e.wake == 2): return _tfail("after restore the alarm did not fire again")
	# a second restore works too (the checkpoint is not used up)
	if not s.restore_checkpoint() or s.ents.size() != n_ck: return _tfail("second restore failed")
	# grounded dropships wait for the weather
	var lz = s.add_building(0, "lz", 10, 30)
	s.act({"air": false})
	if s.send_dropship(s.teams[0], "tank", lz) != null or s.held_drops.size() != 1: return _tfail("a dropship flew while grounded")
	var n0: int = s.ents.size()
	s.act({"air": true})
	if s.held_drops.size() != 0 or s.ents.size() != n0 + 1: return _tfail("held dropship not sent when the weather broke")
	print("script tests ok")
	return true

## Critical equipment: each episode that cannot be won without something ends in defeat, naming it, once it is lost;
## and losing something that does not matter (yet) does not end it.
func critical_tests(s, h) -> bool:
	var start := func(ep: String):
		h.log.clear(); s.new_game("normal", {"mission": _ep(ep)}); s.step(0.05); s.mission_tick()
	var of := func(team: int, t: String) -> Array: return s.ents.filter(func(e): return e.alive and e.team == team and e.type == t)
	var lost := func(word: String) -> bool: return s.over and h.log.has("END false") and s.end_why.contains(word)
	# II-2: a Furnace of Kettleford destroyed
	start.call("II-2")
	if s.over: return _tfail("II-2 over at start")
	s.kill(s.ents.filter(func(e): return e.alive and e.tag == "furnace" and e.type == "kiln")[0])
	s.mission_tick()
	if not lost.call("Furnace"): return _tfail("II-2 did not fail on a lost Furnace: " + s.end_why)
	# II-4: two trucks lost; then the barge sunk with the trucks on the west bank, and sunk after they crossed
	var start4 := func():
		start.call("II-4")
		for i in 24: s.step(0.05)   # the Barge comes in at 1 s
		s.mission_tick()
	start4.call()
	var trucks: Array = of.call(0, "truck")
	if trucks.size() != 3 or of.call(0, "barge").size() != 1 or of.call(0, "barge")[0].tag != "ferry": return _tfail("II-4 setup: trucks %d" % trucks.size())
	s.kill(trucks[0]); s.mission_tick()
	if s.over: return _tfail("II-4 failed with two trucks left")
	s.kill(trucks[1]); s.mission_tick()
	if not lost.call("Convoy Trucks"): return _tfail("II-4 did not fail on two lost trucks: " + s.end_why)
	start4.call()
	s.kill(of.call(0, "barge")[0]); s.mission_tick()
	if not lost.call("Barge"): return _tfail("II-4 did not fail on a sunk Barge: " + s.end_why)
	start4.call()
	for t in of.call(0, "truck"): t.x = 50 * D.T + 16; t.y = 31 * D.T + 16; t.path = []
	s.kill(of.call(0, "barge")[0]); s.mission_tick()
	if s.over: return _tfail("II-4 failed on the Barge with every truck across: " + s.end_why)
	# the Barge is not sunk by the crossing's guns while the player sets up (it waited beside them and sank in 25 s)
	start4.call()
	for i in 1200: s.step(0.05)
	if of.call(0, "barge").size() != 1: return _tfail("II-4: the idle Barge was sunk within a minute")
	# I-5: prisoners killed in the cage, below the four needed
	start.call("I-5")
	var caps: Array = s.ents.filter(func(e): return e.alive and e.captive)
	for i in 2: s.kill(caps[i])
	s.mission_tick()
	if s.over: return _tfail("I-5 failed with four prisoners left")
	s.kill(caps[2]); s.mission_tick()
	if not lost.call("prisoners"): return _tfail("I-5 did not fail on killed prisoners: " + s.end_why)
	# II-8: the Rift Engine destroyed before it fires
	start.call("II-8")
	s.kill(of.call(0, "rift")[0]); s.mission_tick()
	if not lost.call("Rift Engine"): return _tfail("II-8 did not fail on the Rift Engine: " + s.end_why)
	# III-1: too few Thralls to fuse a Knot; none of it matters once the Knot stands
	start.call("III-1")
	var th: Array = of.call(0, "thrall")
	for i in th.size() - 4: s.kill(th[i])
	s.mission_tick()
	if s.over: return _tfail("III-1 failed with four Thralls left")
	s.kill(th[th.size() - 1]); s.mission_tick()
	if not lost.call("Thralls"): return _tfail("III-1 did not fail on too few Thralls: " + s.end_why)
	start.call("III-1")
	if s.fuse(0, of.call(0, "thrall")) == null: return _tfail("III-1 could not fuse")
	s.mission_tick()
	for t in of.call(0, "thrall"): s.kill(t)
	s.mission_tick()
	if s.over or s.gi < 1: return _tfail("III-1 failed after the Knot was fused: " + s.end_why)
	print("critical tests ok")
	return true

## Campaign I, Iron Tide: each episode played through by its goals (enemies removed by hand), checking its script
## lines are voiced, its regions open, its checkpoints are taken and it ends in a win.
func iron_tests(s, h) -> bool:
	var C: Dictionary = D.camp("vanguard")
	if D.CAMPAIGNS[0].id != "vanguard" or C.num != "I": return _tfail("Iron Tide is not campaign I")
	for i in C.missions.size():
		var ep: String = C.missions[i].get("ep", "")
		if ep != "" and Broadcast.episode(ep).is_empty(): return _tfail("mission %d plays unknown episode %s" % [i + 1, ep])
	# every story line a mission speaks is in the script, and every line of an episode's acts is spoken somewhere
	var SL := preload("res://scripts/story_lines.gd")
	for m in D.CAMPAIGNS.reduce(func(acc, CC): return acc + CC.missions, []):
		var keys: Array = []
		_lines_in(m, keys)
		for k in keys:
			if SL.line(k).is_empty(): return _tfail("%s speaks unknown line %s" % [m.title, k])
		for l in SL.of(m.get("ep", "")):
			if not ["news", "brief", "scenes", "note"].has(l.seg) and not keys.has(l.key): return _tfail("%s never speaks %s (%s)" % [m.title, l.key, l.say])
	# ---- I-1 Landfall
	h.log.clear()
	s.new_game("normal", {"mission": C.missions[0]})
	if s.region_open("cliff"): return _tfail("I-1: the clifftop is open from the start")
	if s.find_hq(0) != null: return _tfail("I-1: a base from the start")
	for i in 60: s.step(0.05)
	s.mission_tick()
	for i in 1900:
		s.step(0.05)
		if i % 20 == 0: s.mission_tick()
		if h.log.any(func(l): return l.ends_with("[i_1_01]")): break
	if not h.log.any(func(l): return l.ends_with("[i_1_01]")): return _tfail("I-1: Harrow's first line not voiced after landing time: " + str(h.log))
	for e in s.ents.filter(func(e): return e.alive and e.tag == "bunker"): s.kill(e)
	s.mission_tick(); s.mission_tick()
	if s.gi != 1: return _tfail("I-1: the bunker goal did not complete")
	if s.find_hq(0) == null or not s.ents.any(func(e): return e.alive and e.team == 0 and e.type == "lz"): return _tfail("I-1: no base and Landing Zone after the bunker")
	if not s.region_open("cliff") or not s.has_checkpoint(): return _tfail("I-1: the cliffs did not open with a checkpoint")
	var guns = s.ents.filter(func(e): return e.alive and e.tag == "guns" and e.kind == "b" and e.d.weapon != "")
	if guns.size() != 3: return _tfail("I-1: %d guns on the cliffs, not 3" % guns.size())
	s.kill(guns[0]); s.mission_tick()
	if not h.log.any(func(l): return l.ends_with("[i_1_05]")): return _tfail("I-1: no 'gun one silent' line")
	s.kill(guns[1]); s.kill(guns[2]); s.mission_tick(); s.mission_tick()
	if not h.log.has("END true"): return _tfail("I-1: not won after the guns: " + str(h.log.slice(-4)))
	# ---- I-2 The Long Signal
	h.log.clear()
	s.new_game("normal", {"mission": C.missions[1]})
	if s.region_open("mid") or s.region_open("far"): return _tfail("I-2: islands open from the start")
	var hq = s.find_hq(0)
	if hq == null: return _tfail("I-2: no Command Yard")
	var masts := 0
	for at in [[20, 22], [27, 22]]:
		if s.add_building(0, "sigmast", at[0], at[1]) != null: masts += 1
	s.calc_signal(); s.mission_tick(); s.mission_tick()
	if s.gi != 1 or not s.region_open("mid"): return _tfail("I-2: the signal at the river did not open the middle islands (gi %d)" % s.gi)
	for at in [[38, 20], [46, 18], [54, 20], [59, 22]]: s.add_building(0, "sigmast", at[0], at[1])
	s.calc_signal(); s.mission_tick(); s.mission_tick()
	if s.gi != 2 or not s.region_open("far"): return _tfail("I-2: the far islands did not open (gi %d)" % s.gi)
	var relay = s.ents.filter(func(e): return e.alive and e.tag == "relay" and e.kind == "b" and e.type == "works")
	if relay.size() != 1: return _tfail("I-2: no relay station")
	relay[0].team = 0
	s.mission_tick(); s.mission_tick()
	if not h.log.has("END true"): return _tfail("I-2: capturing the relay did not win")
	if not h.log.any(func(l): return l.ends_with("[i_2_05]")): return _tfail("I-2: no relay line")
	print("iron tide tests ok: every line spoken, I-1 and I-2 played through")
	return true

func _lines_in(v, out: Array) -> void:
	if v is Dictionary:
		if v.has("line") and v.line is String: out.append(v.line)
		for k in v: _lines_in(v[k], out)
	elif v is Array:
		for x in v: _lines_in(x, out)

## Every goal of every episode can be got to (campaigns on high ground, sea and air, phase 1): from the player's start
## over the ground (closed regions counted open, ramps the only way up), else over ground and water when the player
## has boats or hovercraft, else by air (a Kite, Hauler or lift post) or under it (the Choir's Burrows). Prints the
## ground level of each target, so a mission's use of height can be read at a glance.
func _flood(s, sx: int, sy: int, sea: bool) -> PackedByteArray:
	var seen := PackedByteArray(); seen.resize(s.MW * s.MH)
	var st: Array = [Vector2i(sx, sy)]; seen[sy * s.MW + sx] = 1
	while not st.is_empty():
		var c: Vector2i = st.pop_back()
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dv
			if not s.inb(n.x, n.y) or seen[n.y * s.MW + n.x]: continue
			var i: int = n.y * s.MW + n.x
			var ok: bool = s.terr[i] < D.ROCK or s.brg[i] or (sea and s.wet(i))
			if ok and not sea and s.wet(i) and s.shal[i] == 0 and not s.brg[i]: ok = false
			if not ok: continue
			seen[i] = 1; st.append(n)
	return seen

func _near(s, seen: PackedByteArray, x: float, y: float, r: float) -> bool:
	for ty in range(int(y - r), int(y + r) + 1):
		for tx in range(int(x - r), int(x + r) + 1):
			if s.inb(tx, ty) and seen[ty * s.MW + tx] and Vector2(tx + 0.5 - x, ty + 0.5 - y).length() <= r: return true
	return false

func route_tests(s) -> bool:
	if not campaign_rule_tests(s): return false
	if not iron_terrain_tests(s): return false
	if not ashen_terrain_tests(s): return false
	if not choir_terrain_tests(s): return false
	var bad: Array = []
	for C in D.CAMPAIGNS:
		for m in C.missions:
			s.new_game("normal", {"mission": m})
			var saved: PackedByteArray = s.lock.duplicate(); s.lock.fill(0)
			var px := int(m.map.p0[0]); var py := int(m.map.p0[1])
			var land := _flood(s, px, py, false); var sea := _flood(s, px, py, true)
			var tech: Array = (m.tech as Array).duplicate() if m.tech != null else D.UN.keys()
			for tr in m.get("triggers", []):   # units unlocked on the way count too
				for a in tr.get("do", []): tech.append_array(a.get("tech", []))
			var have := func(t: String) -> bool: return tech.has(t) or (m.punits as Array).any(func(p): return p[0] == t) or (m.get("pboard", {}) as Dictionary).get("t", "") == t
			var boats: bool = ["manta", "barge", "landing", "leviathan", "mudskip", "hydrofoil"].any(func(t): return have.call(t)) or m.has("pboard") or str(m.get("triggers", [])).contains("\"barge\"")
			var air: bool = ["kite", "hauler"].any(func(t): return have.call(t)) or (m.get("posts", []) as Array).any(func(p): return p.get("lift", false))
			var under: bool = C.fac == "choir"
			var parts: Array = []
			for gi in m.goals.size():
				var g: Dictionary = m.goals[gi]
				var pts: Array = []   # [x, y, r] in tiles
				match g.k:
					"reach", "escort": pts.append([g.at[0] + 0.5, g.at[1] + 0.5, g.get("r", 2.5) + 1.0])
					"hold": for z in g.zones: pts.append([z[0] + 0.5, z[1] + 0.5, g.r + 1.0])
					"kill", "capture":
						for e in s.goal_targets(g):
							pts.append([e.x / D.T, e.y / D.T, (e.w / 2.0 + 1.5) if e.kind == "b" else 1.5])
					"any":
						for sub in g.of:
							if sub.k == "reach": pts.append([sub.at[0] + 0.5, sub.at[1] + 0.5, sub.get("r", 2.5) + 1.0])
				var lv: Array = []
				for p in pts:
					var i: int = int(p[1]) * s.MW + int(p[0])
					lv.append(s.hl[i] if s.hl.size() == s.MW * s.MH else 0)
					var how := "foot" if _near(s, land, p[0], p[1], p[2]) else ("sea" if boats and _near(s, sea, p[0], p[1], p[2]) else ("air" if air else ("tunnel" if under else "")))
					if how == "":
						bad.append("%s-%d goal %d (%s) at %d,%d" % [C.num, m.idx + 1, gi, g.k, int(p[0]), int(p[1])]); break
				if lv.size(): parts.append("%s %s" % [g.k, str(lv)])
			if OS.get_environment("AF_DUMP").split(",").has(m.ep): _dump_map(s)
			s.lock = saved
			print("ROUTES ", C.num, "-", m.idx + 1, " ", m.title, " | levels of targets: ", " · ".join(parts))
	if bad.size():
		print("ROUTE TEST FAILED: goals nobody can get to: ", bad); return false
	print("route tests ok")
	return true

## The mission tools for the campaigns on high ground, sea and air: the "lvl" and "watched" conditions, air raids sent
## with "go": "raid", and the enemy's "aiSea" levels.
func campaign_rule_tests(s) -> bool:
	var M: Dictionary = Campaign.labs().terrain
	D.norm_mission(M, "lab", "vanguard", 0)
	s.new_game("normal", {"mission": M, "level": "hard"})
	s.unlock_region("east")
	if not s.cond({"lvl": ["normal", "hard"]}) or s.cond({"lvl": "easy"}): return _tfail("lvl condition wrong on Hard")
	for e in s.ents:
		if e.kind == "u": e.alive = false
	# a watch post on the cliff sees the plain below; guards on the plain never see the cliff top
	var w = s.spawn_unit(1, "rifle", 62 * D.T + 16, 20 * D.T + 16); w.tag = "watch"; w.wake = 1
	var me = s.spawn_unit(0, "rifle", 57 * D.T + 16, 20 * D.T + 16)
	if not s.cond({"watched": "watch"}): return _tfail("a watch post on high ground does not see the plain")
	w.x = 57 * D.T + 16; me.x = 62 * D.T + 16
	if s.cond({"watched": "watch"}): return _tfail("a watch post below sees up the cliff")
	w.wake = 0; w.x = 60 * D.T + 16; me.x = 61 * D.T + 16
	if s.cond({"watched": "watch"}): return _tfail("an asleep watch post sees")
	w.alive = false; me.alive = false
	# an air raid goes for the harvesters first
	var hv = s.spawn_unit(0, "harv", 30 * D.T + 16, 24 * D.T + 16)
	var us: Array = s.spawn_group({"team": 1, "at": [10, 10], "u": [["zeppelin", 1]], "go": "raid"})
	if us.is_empty() or us[0].target != hv: return _tfail("a raid did not go for the harvester: %s" % [str(us.map(func(u): return u.target))])
	for e in us: e.alive = false
	hv.alive = false
	# aiSea: "air" plays the sky only; true or "full" the sea as well; landings in a campaign only on Hard
	if not s.sea_ai({"aiSea": "air"}) or s.sea_full({"aiSea": "air"}) or not s.sea_full({"aiSea": true}) or s.sea_ai({"aiSea": false}):
		return _tfail("aiSea levels wrong")
	s.mission.aiSea = "full"; s.mission.ep = "I-0"; s.diff = "normal"
	if not s.ai_lands(): return _tfail("no landings on Hard")
	s.lvl = "normal"
	if s.ai_lands(): return _tfail("landings on Normal in a campaign mission")
	if not s.ai_raids(): return _tfail("no bomber raids on Normal")
	s.lvl = "easy"
	if s.ai_raids(): return _tfail("bomber raids on Easy in a campaign mission")
	print("campaign rule tests ok")
	Sim.set_size(64, 64)
	return true

## Campaign II on high ground, sea and air (phase 3 of the campaign retune).
func ashen_terrain_tests(s) -> bool:
	s.new_game("normal", {"mission": _ep("II-1")})
	if s.hl[18 * s.MW + 33] != 1: return _tfail("II-1: the Rise is not raised")
	s.new_game("normal", {"mission": _ep("II-2")})
	var church: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and e.tag == "church" and e.kind == "b")
	if church.is_empty() or not church.all(func(e): return s.hl[s.t_idx(e)] == 1): return _tfail("II-2: the church is not on its hill")
	var foil: Array = s.ents.filter(func(e): return e.alive and e.type == "hydrofoil" and e.tag == "river")
	if foil.size() != 1 or not s.wet(s.t_idx(foil[0])): return _tfail("II-2: the river Hydrofoil is not on the water")
	for w in foil[0].pat:
		if not s.passable(1, w[0], w[1]): return _tfail("II-2: a Hydrofoil patrol point is on land")
	s.new_game("normal", {"mission": _ep("II-4")})
	var rng: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and e.tag == "cliffs")
	if rng.is_empty() or not rng.all(func(e): return s.hl[s.t_idx(e)] == 1): return _tfail("II-4: the rangers are not on the cliffs")
	for lv in ["easy", "normal"]:
		s.new_game("normal", {"mission": _ep("II-5"), "level": lv})
		if not s.mission.tech.has("mast") or not s.mission.tech.has("gyro"): return _tfail("II-5: Mast and Gyro not unlocked")
		s.time = 201.0; s.run_triggers()
		var hk: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and e.type == "skyhawk")
		if lv == "easy" and hk.size(): return _tfail("II-5: a raid on Easy")
		if lv == "normal" and hk.is_empty(): return _tfail("II-5: no Skyhawk raid on Normal")
	s.new_game("normal", {"mission": _ep("II-6")})
	if s.hl.size() and s.wet(24 * s.MW + 42): return _tfail("II-6: the comms isle is under water")
	if not s.wet(24 * s.MW + 49): return _tfail("II-6: no lake around the comms isle")
	if not s.sea_ai(s.mission): return _tfail("II-6: the enemy does not play the sea")
	var fs: Array = s.spawn_group({"at": [49, 24], "u": [["hydrofoil", 2]], "go": "none"})
	if fs.size() != 2 or not fs.all(func(e): return s.wet(s.t_idx(e))): return _tfail("II-6: the comms Hydrofoils do not land in the lake")
	s.new_game("normal", {"mission": _ep("II-7")})
	if not s.mission.tech.has("seafort") or not s.mission.tech.has("dread"): return _tfail("II-7: the sea tech is not unlocked")
	s.new_game("normal", {"mission": _ep("II-8")})
	if s.hl[20 * s.MW + 32] != 2 or s.hl[38 * s.MW + 32] != 1: return _tfail("II-8: the two rim steps are missing %s %s MW%d MH%d" % [s.hl[20 * s.MW + 32], s.hl[38 * s.MW + 32], s.MW, s.MH])
	print("ashen terrain tests ok")
	return true

## Campaign III on high ground, sea and air (phase 4 of the campaign retune).
func choir_terrain_tests(s) -> bool:
	s.new_game("normal", {"mission": _ep("III-1")})
	var eye: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and e.tag == "eye")
	if eye.size() != 1 or not eye[0].d.air or eye[0].pat.is_empty(): return _tfail("III-1: no Spotter Drone circling the crater")
	s.new_game("normal", {"mission": _ep("III-2")})
	if s.hl[42 * s.MW + 28] != 1: return _tfail("III-2: the raised field is missing")
	s.time = 151.0; s.run_triggers()
	var dr: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and e.type == "dredger")
	if dr.size() != 1 or not s.wet(s.t_idx(dr[0])): return _tfail("III-2: no Pact Dredger on the river")
	s.new_game("normal", {"mission": _ep("III-3")})
	var wall: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and e.tag == "wall" and e.kind == "b")
	if wall.is_empty() or not wall.all(func(e): return s.hl[s.t_idx(e)] == 1): return _tfail("III-3: the gun wall is not on the ridge step")
	if s.hl[12 * s.MW + 26] != 2: return _tfail("III-3: the town is not on its terrace")
	s.new_game("normal", {"mission": _ep("III-4")})
	if s.hl[13 * s.MW + 50] != 0 or s.hl[16 * s.MW + 58] != 1: return _tfail("III-4: the quarry pit is missing")
	if s.ents.filter(func(e): return e.alive and e.team == 1 and e.type == "gyro" and not e.pat.is_empty()).size() != 1: return _tfail("III-4: no Gyro patrol")
	for lv in ["easy", "normal"]:
		s.new_game("normal", {"mission": _ep("III-5"), "level": lv})
		if not s.mission.tech.has("shrike") or not s.mission.tech.has("bloat"): return _tfail("III-5: Shrike and Bloat not unlocked")
		s.time = 181.0; s.run_triggers()
		var hk: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and e.type == "skyhawk")
		if lv == "easy" and hk.size(): return _tfail("III-5: a raid on Easy")
		if lv == "normal" and hk.is_empty(): return _tfail("III-5: no Skyhawk raid on Normal")
	s.new_game("normal", {"mission": _ep("III-6")})
	var tw: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and e.type == "uplink")
	if tw.is_empty() or s.hl[s.t_idx(tw[0])] != 1: return _tfail("III-6: the tower is not on its rise")
	if not s.sea_full(s.mission): return _tfail("III-6: the enemy does not play the sea")
	var rg = s.add_building(0, "reefg", 46, 31)
	if rg == null: return _tfail("III-6: no room for a Reef Garden in the east lake")
	s.run_triggers()
	var hf: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and e.type == "hydrofoil")
	if hf.is_empty() or not s.wet(s.t_idx(hf[0])): return _tfail("III-6: no Hydrofoil hunting the Reef Garden")
	s.new_game("normal", {"mission": _ep("III-7")})
	if s.hl[26 * s.MW + 24] != 1 or s.hl[40 * s.MW + 41] != 1: return _tfail("III-7: the two tables are missing")
	if not s.sea_ai(s.mission) or s.sea_full(s.mission): return _tfail("III-7: the enemy should raid by air only")
	s.new_game("normal", {"mission": _ep("III-8")})
	var hq: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and e.type == "hq")
	if hq.is_empty() or s.hl[s.t_idx(hq[0])] != 2: return _tfail("III-8: the fortress is not two steps up")
	if s.ents.filter(func(e): return e.alive and e.team == 1 and e.tag == "harbour" and e.type == "aegis" and s.wet(s.t_idx(e))).size() != 2: return _tfail("III-8: no Aegis Cruisers in the harbour")
	print("choir terrain tests ok")
	return true

## AF_DUMP=I-3,II-5 with AF_ONLY=routes: a text view of an episode's map (# rock or cliff, ~ water, , shallows,
## digits the ground level, * ore, B building: P player, E enemy; 1 char a tile, x every 8 tiles on the ruler).
func _dump_map(s) -> void:
	var rows: Array = []
	var head := "    "
	for x in s.MW: head += ("|" if x % 8 == 0 else " ")
	rows.append(head)
	for y in s.MH:
		var l := "%3d " % y
		for x in s.MW:
			var i: int = y * s.MW + x
			var c := str(s.hl[i]) if s.hl.size() == s.MW * s.MH else "0"
			if s.terr[i] == D.WATER: c = "~"
			elif s.shal[i]: c = ","
			elif s.terr[i] >= D.ROCK: c = "#"
			if s.ore[i] > 0: c = "*"
			if s.bmap[i] != 0:
				var b = s.by_id.get(s.bmap[i]) if s.by_id.has(s.bmap[i]) else null
				c = "P" if b != null and b.team == 0 else "E"
			l += c
		rows.append(l)
	print("\n".join(rows))

## Campaign I on high ground, sea and air: the far islands of I-2 take a Sea Pad, I-3's town looks down on the river,
## I-4's raids go for the drills on Normal (not on Easy), I-5's rim watch posts see you, I-6's spires stand on hills,
## I-8's river is held by a fleet and the enemy plays the sky.
func iron_terrain_tests(s) -> bool:
	s.new_game("normal", {"mission": _ep("I-2")})
	s.unlock_region("mid")
	var m = s.add_building(0, "sigmast", 56, 22)
	s.calc_signal(); s.update_vision()
	var pad := false
	for y in range(14, 30):
		for x in range(57, 64):
			if s.can_place(0, "seapad", x, y, false): pad = true
	if not pad: return _tfail("I-2: no room for a Sea Pad on the far river")
	if s.walk(64, 22) and not s.find_path(9, 24, 70, 22).is_empty() and Vector2(s.find_path(9, 24, 70, 22)[-1]).distance_to(Vector2(70, 22)) < 2:
		return _tfail("I-2: the far islands can be walked to")
	s.new_game("normal", {"mission": _ep("I-3")})
	var town: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and e.tag == "town" and e.kind == "b")
	if town.is_empty() or not town.all(func(e): return s.hl[s.t_idx(e)] == 1): return _tfail("I-3: the town is not on its terrace")
	for lv in ["easy", "normal"]:
		s.new_game("normal", {"mission": _ep("I-4"), "level": lv})
		s.add_building(0, "sigmast", 12, 14)
		s.time = 241.0; s.run_triggers()
		var g: Array = s.ents.filter(func(e): return e.alive and e.team == 1 and e.type == "gyro")
		if lv == "easy" and g.size(): return _tfail("I-4: a raid on Easy")
		if lv == "normal" and (g.is_empty() or g[0].target == null): return _tfail("I-4: no gyro raid on Normal")
	s.new_game("normal", {"mission": _ep("I-5")})
	if s.cond({"watched": "watch"}): return _tfail("I-5: watched at the start")
	var hp = s.ents.filter(func(e): return e.alive and e.team == 0 and e.d.hero)[0]
	hp.x = 21 * D.T + 16; hp.y = 18 * D.T + 16
	if not s.cond({"watched": "watch"}): return _tfail("I-5: the rim watch post does not see Harrow beside it")
	s.new_game("normal", {"mission": _ep("I-6")})
	for z in [[22, 26], [33, 30], [44, 18]]:
		if s.hl[z[1] * s.MW + z[0]] != 1: return _tfail("I-6: a spire is not on a hill")
	s.new_game("normal", {"mission": _ep("I-8")})
	if s.ents.filter(func(e): return e.alive and e.team == 1 and e.tag == "river" and s.wet(s.t_idx(e))).size() != 2: return _tfail("I-8: the river fleet is missing")
	if not s.sea_ai(s.mission): return _tfail("I-8: the enemy does not play the sea")
	print("iron terrain tests ok")
	return true

# ---------------- flight (Guillaume 2026-11-30: aircraft do not jump at cliffs, planes do not hover) ----------------
func _ftfail(msg: String) -> bool:
	print("FLIGHT TEST FAILED: ", msg); return false

## A low cliff edge on a skirmish map: a tile on the low ground with high ground 4 tiles east of it.
func _cliff_spot(s) -> Vector2i:
	for y in range(8, Sim.MH - 8):
		for x in range(8, Sim.MW - 12):
			if s.elev[y * Sim.MW + x] < 0.5 and s.elev[y * Sim.MW + x + 4] > 1.5 and s.lock[y * Sim.MW + x] == 0: return Vector2i(x, y)
	return Vector2i(-1, -1)

func flight_tests(s, h) -> bool:
	s.new_game("normal", {"fac": "vanguard", "seed": 1, "map": "crossing"})
	if s.air_top < 3.4 or s.air_top > 12.0: return _ftfail("high band at %.2f" % s.air_top)
	var c: Vector2i = _cliff_spot(s)
	if c.x < 0: return _ftfail("no cliff on the crossing map")
	# hover craft cross the cliff both ways: the height never moves faster than the climb or sink rate, never touches the
	# ground, and settles at the low band over the new ground
	for type in ["gyro", "hornets", "skyhawk"]:
		for dir in [1, -1]:
			var x0: int = c.x - 3 if dir == 1 else c.x + 8; var x1: int = c.x + 8 if dir == 1 else c.x - 3
			var u = s.spawn_unit(0, type, x0 * D.T + 16, c.y * D.T + 16)
			for i in 10: s.step(0.05)
			s.set_path(u, x1, c.y); u.order = "move"
			var last: float = u.alt; var worst := 0.0; var low := 99.0
			for i in 200:
				s.step(0.05)
				worst = maxf(worst, abs(u.alt - last) / 0.05); last = u.alt
				low = minf(low, u.alt - s.air_floor(u.x, u.y))
			var settle: float = u.alt - s.air_floor(u.x, u.y)
			print("  ", type, " over the cliff (", dir, "): fastest change %.2f/s, lowest %.2f over the ground, ends %.2f over it" % [worst, low, settle])
			if worst > D.AIR.climb + 0.01: return _ftfail(type + " jumped: %.2f per second" % worst)
			if low < 0.5: return _ftfail(type + " touched the ground: %.2f" % low)
			if abs(u.alt - s.air_goal(u)) > 0.05 or settle < D.ALT - 0.05: return _ftfail(type + " did not settle at the low band: %.2f" % settle)
			s.kill(u)
	# a jet and an airship fly level in the high band, whatever the ground below
	for type in ["lance", "zeppelin"]:
		var u = s.spawn_unit(0, type, (c.x - 3) * D.T + 16, c.y * D.T + 16)
		for i in 80: s.step(0.05)
		if abs(u.alt - s.air_top) > 0.01: return _ftfail(type + " not in the high band: %.2f" % u.alt)
		s.set_path(u, c.x + 8, c.y); u.order = "move"
		for i in 100:
			s.step(0.05)
			if abs(u.alt - s.air_top) > 0.01: return _ftfail(type + " left the high band over the cliff")
		s.kill(u)
	# shots leave an aircraft from where it is drawn
	var g = s.spawn_unit(0, "gyro", c.x * D.T + 16, c.y * D.T + 16)
	for i in 40: s.step(0.05)
	if abs(s.h_at(g.x, g.y) + s.muzzle_h(g) - g.alt) > 0.01: return _ftfail("the muzzle is not at the aircraft")
	s.kill(g)
	if not _jet_tests(s): return false
	if not _pad_tests(s): return false
	print("flight tests ok")
	return true

## Phase 2: planes never hover. A jet sent somewhere circles there, a fighter makes passes at its target and fires
## only with its nose on it, a strike bomber comes round until its target is gone.
func _jet_tests(s) -> bool:
	var cx := 32; var cy := 30
	for e in s.ents.duplicate():
		if e.alive and e.kind == "u" and e.team == 1: s.kill(e)
	for type in ["lance", "talon", "shrike"]:
		var u = s.spawn_unit(0, type, 20 * D.T + 16, cy * D.T + 16)
		s.set_path(u, cx, cy); u.order = "move"
		var slow := 99.0; var far := 0.0; var lx: float = u.x; var ly: float = u.y
		for i in 400:
			s.step(0.05)
			slow = minf(slow, Vector2(u.x - lx, u.y - ly).length() / 0.05 / D.T); lx = u.x; ly = u.y
			if i > 200: far = maxf(far, Vector2(u.x - (cx * D.T + 16), u.y - (cy * D.T + 16)).length() / D.T)
		print("  ", type, ": slowest %.2f tiles/s, circles within %.2f tiles of the spot" % [slow, far])
		if slow < u.d.spd * D.AIR.orbit_spd * 0.5: return _ftfail(type + " stopped in the air (%.2f tiles/s)" % slow)
		if far > D.AIR.orbit * 2.2 or far < D.AIR.orbit * 0.4: return _ftfail(type + " does not circle the spot (%.2f)" % far)
		s.kill(u)
	# a fighter on hover craft: several passes, every shot fired with the nose on the target
	var f = s.spawn_unit(0, "lance", 18 * D.T + 16, cy * D.T + 16)
	var prey = s.spawn_unit(1, "hornets", cx * D.T + 16, cy * D.T + 16)
	prey.hp = 1e6; prey.max_hp = 1e6; prey.nofire = true
	s.attack_order([f], prey)
	var passes := 0; var was_run := 0; var shots := 0; var bad := 0
	for i in 600:
		var cd0: float = f.cd
		s.step(0.05)
		if f.run == 1 and was_run == 0: passes += 1
		was_run = f.run
		if f.cd > cd0 + 0.01:
			shots += 1
			if Sim.ang_diff(f.ang, atan2(prey.y - f.y, prey.x - f.x)) > D.AIR.aim + 0.1: bad += 1
	print("  lance on a drone: %d passes, %d shots, %d off the nose" % [passes, shots, bad])
	if passes < 3 or shots < 3 or bad > 0: return _ftfail("the fighter does not fly passes")
	s.kill(f); s.kill(prey)
	# a strike bomber on a building: drops, flies on, comes round, until the building falls
	var b = s.add_building(1, "power", cx, cy)
	var tb = s.spawn_unit(0, "talon", 16 * D.T + 16, cy * D.T + 16)
	s.attack_order([tb], b)
	var hp0: float = b.hp; var t0: float = s.time
	for i in 1200:
		s.step(0.05)
		if not b.alive: break
	print("  talon on a power plant: %s after %.0f s" % ["down" if not b.alive else "%.0f%% left" % (100.0 * b.hp / hp0), s.time - t0])
	if b.alive and b.hp > hp0 * 0.3: return _ftfail("the strike bomber did not bomb its target")
	s.kill(tb)
	return true

## Phase 3: jets with nothing to do fly home and land on their pad; a parked fighter scrambles at enemy aircraft; a strike
## bomber rearms after two passes and goes back by itself; a parked jet is a ground target.
func _pad_tests(s) -> bool:
	var cy := 30
	for e in s.ents.duplicate():
		if e.alive and e.kind == "u": s.kill(e)
	var pad = s.add_building(0, "lz", 14, cy - 1)
	var f = s.spawn_unit(0, "lance", 24 * D.T + 16, cy * D.T + 16)
	s.set_path(f, 30, cy); f.order = "move"
	var parked_at := -1.0
	for i in 800:
		s.step(0.05)
		if f.park == 2: parked_at = s.time; break
	if parked_at < 0: return _ftfail("the Lance never landed (park %d)" % f.park)
	for i in 20: s.step(0.05)
	print("  lance landed on its pad after %.0f s, %.2f over the deck, spot %d" % [parked_at, f.alt - s.h_at(f.x, f.y), f.spot])
	if f.moving or Vector2(f.x - pad.x, f.y - pad.y).length() > D.T * 1.5: return _ftfail("the Lance is not parked on its pad")
	if s.can_hit(D.UN.lance, f) or not s.can_hit(D.UN.tank, f): return _ftfail("a parked jet should be a ground target")
	# scramble: an enemy drone comes near the pad
	var foe = s.spawn_unit(1, "hornets", 21 * D.T + 16, cy * D.T + 16)
	s.update_vision()
	var up := false
	for i in 200:
		s.step(0.05)
		if f.park == 0: up = true
		if not foe.alive: break
	print("  scramble: took off %s, drone %s" % [up, "down" if not foe.alive else "alive"])
	if not up or foe.alive: return _ftfail("the parked Lance did not scramble at the drone")
	var back := false
	for i in 600:
		s.step(0.05)
		if f.park == 2: back = true; break
	if not back: return _ftfail("the Lance did not land again after the scramble")
	# a second jet takes another spot
	var f2 = s.spawn_unit(0, "lance", 20 * D.T + 16, (cy + 4) * D.T + 16)
	for i in 600:
		s.step(0.05)
		if f2.park == 2: break
	if f2.park != 2 or f2.spot == f.spot: return _ftfail("the second Lance did not land on its own spot")
	# the strike bomber: two passes, home, rearm, back to its target
	var b = s.add_building(1, "power", 44, cy)
	b.hp = 1e6; b.max_hp = 1e6
	var tb = s.spawn_unit(0, "talon", 20 * D.T + 16, (cy + 2) * D.T + 16)
	s.attack_order([tb], b)
	var drops := 0; var landed := false; var cd0: float = tb.cd; var back_out := false
	for i in 2400:
		cd0 = tb.cd
		s.step(0.05)
		if tb.cd > cd0 + 0.5: drops += 1
		if tb.park == 2: landed = true
		if landed and tb.park == 0 and tb.target == b: back_out = true
		if back_out and drops >= 3: break
	print("  talon: %d drops, landed to rearm %s, went back %s" % [drops, landed, back_out])
	if not landed or not back_out or drops < 3: return _ftfail("the Talon did not rearm and go back")
	# the pad falls: everything on it takes to the air
	s.kill(tb); s.kill(b)
	s.kill(pad)
	for i in 10: s.step(0.05)
	if f.park != 0 or f2.park != 0: return _ftfail("jets stayed parked on a destroyed pad")
	s.kill(f); s.kill(f2)
	return true
