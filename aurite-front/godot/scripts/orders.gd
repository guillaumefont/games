extends RefCounted
## Voice orders (Guillaume 2026-12-20: "let the player act as a general who speaks broad orders"; "it should not cost
## per order"; "only native"; "give feedback on understood commands"). Plan: Claude Doc "Voice orders for generals: plan".
##
## The phone's own speech engine turns speech into text (tools/android/Speech.java, on the device). This file turns
## that text into orders: parse() reads WHO + WHAT + WHERE out of the recognizer's guesses with word tables (no model,
## same answer every time), resolve() finds the units and the spot on this map. main.gd runs the result with the
## commands the buttons already use, shows the understood-order card and lets the announcer answer.
## Words live in the tables below, English only for now; a language later gets its own tables.
## No class_name: an installed shell would not know a new global class (preload it).

const T := 32

## WHO: which of your units. Values: all, sel (the pick), rest (all but the last order's), cat:inf/veh/air/sea.
const WHO := {
	"all": "all", "all army": "all", "whole army": "all", "the army": "all", "army": "all", "everyone": "all", "everybody": "all",
	"all units": "all", "all forces": "all", "all troops": "all", "everything": "all", "all of you": "all", "forces": "all",
	"these": "sel", "those": "sel", "selected": "sel", "selection": "sel", "this group": "sel", "them": "sel", "you": "sel",
	"the rest": "rest", "everyone else": "rest", "the others": "rest", "others": "rest",
	"infantry": "cat:inf", "soldiers": "cat:inf", "men": "cat:inf", "troops": "cat:inf", "foot": "cat:inf", "boys": "cat:inf", "lads": "cat:inf",
	"tanks": "cat:veh", "vehicles": "cat:veh", "armor": "cat:veh", "armour": "cat:veh", "armored": "cat:veh", "armoured": "cat:veh", "mechs": "cat:veh",
	"air": "cat:air", "aircraft": "cat:air", "air force": "cat:air", "planes": "cat:air", "jets": "cat:air", "choppers": "cat:air", "helicopters": "cat:air", "flyers": "cat:air", "air units": "cat:air",
	"navy": "cat:sea", "ships": "cat:sea", "fleet": "cat:sea", "boats": "cat:sea", "the fleet": "cat:sea", "naval": "cat:sea",
}
## WHAT: the order.
const WHAT := {
	"attack": "attack", "assault": "attack", "charge": "attack", "push": "attack", "strike": "attack", "hit": "attack",
	"destroy": "attack", "raid": "attack", "engage": "attack", "take": "attack", "storm": "attack", "kill": "attack", "smash": "attack",
	"attack move": "attack", "push forward": "attack", "advance": "attack", "go get": "attack",
	"move": "move", "go": "move", "send": "move", "take them": "move", "head": "move", "get": "move", "travel": "move", "proceed": "move", "move out": "move", "march": "move", "come": "move",
	"hold": "hold", "defend": "hold", "guard": "hold", "protect": "hold", "secure": "hold", "dig in": "hold", "hold position": "hold",
	"hold ground": "hold", "hold the line": "hold", "occupy": "hold", "camp": "hold", "stay": "hold",
	"flank": "flank", "outflank": "flank", "go around": "flank", "circle": "flank", "envelop": "flank", "pincer": "flank",
	"stop": "stop", "halt": "stop", "freeze": "stop", "stand still": "stop", "wait": "stop",
	"retreat": "home", "fall back": "home", "back to base": "home", "pull back": "home", "withdraw": "home", "come home": "home",
	"go home": "home", "return to base": "home", "return": "home", "back off": "home", "run": "home", "get out": "home",
	"scatter": "scatter", "spread out": "scatter", "spread": "scatter", "disperse": "scatter", "split up": "scatter",
	"regroup": "regroup", "gather": "regroup", "group up": "regroup", "form up": "regroup", "rally": "regroup", "close ranks": "regroup",
	"hold fire": "nofire", "cease fire": "nofire", "ceasefire": "nofire", "stop firing": "nofire", "stop shooting": "nofire", "hold your fire": "nofire",
	"weapons free": "fire", "open fire": "fire", "fire at will": "fire", "weapons hot": "fire",
}
## WHERE: a compass word, a kind of place, a base, the tap ("there"), or the nearest enemy.
const DIRS := {
	"north": Vector2(0, -1), "south": Vector2(0, 1), "east": Vector2(1, 0), "west": Vector2(-1, 0),
	"northeast": Vector2(1, -1), "northwest": Vector2(-1, -1), "southeast": Vector2(1, 1), "southwest": Vector2(-1, 1),
	"north east": Vector2(1, -1), "north west": Vector2(-1, -1), "south east": Vector2(1, 1), "south west": Vector2(-1, 1),
	"northern": Vector2(0, -1), "southern": Vector2(0, 1), "eastern": Vector2(1, 0), "western": Vector2(-1, 0),
	"top": Vector2(0, -1), "bottom": Vector2(0, 1),
	"middle": Vector2.ZERO, "center": Vector2.ZERO, "centre": Vector2.ZERO, "central": Vector2.ZERO,
}
const KINDS := {
	"bridge": "cross", "bridges": "cross", "crossing": "cross", "ford": "cross", "river crossing": "cross", "river": "cross", "shallows": "cross", "pass": "cross",
	"hill": "high", "hills": "high", "ridge": "high", "high ground": "high", "heights": "high", "plateau": "high", "cliff": "high", "cliffs": "high", "terrace": "high", "mesa": "high",
	"ore": "ore", "ore field": "ore", "field": "ore", "fields": "ore", "aurite": "ore", "mine": "ore", "crystals": "ore", "deposit": "ore",
}
const BASES := {
	"our base": "own", "home": "own", "base": "any", "bases": "any", "my base": "own", "headquarters": "own", "hq": "own", "the yard": "own",
	"enemy base": "enemy", "their base": "enemy", "enemy hq": "enemy", "enemy headquarters": "enemy", "enemy yard": "enemy", "their yard": "enemy",
}
const ELSE := {
	"there": "there", "here": "there", "that spot": "there", "this spot": "there", "over there": "there", "that way": "there",
	"enemy": "enemy", "their": "enemy", "them all": "enemy", "enemies": "enemy", "hostiles": "enemy",
}
const SIDES := {"left": "left", "right": "right", "left flank": "left", "right flank": "right", "left side": "left", "right side": "right"}
## Words a recognizer often hears instead of ours (sound-alikes), mapped before matching.
const HEARD := {
	"plank": "flank", "blank": "flank", "flanked": "flank", "flanking": "flank", "frank": "flank", "thanks": "tanks", "tank": "tanks", "tanks's": "tanks",
	"bold": "hold", "told": "hold", "holding": "hold", "holed": "hold", "attach": "attack", "attacking": "attack", "attacked": "attack", "attacks": "attack",
	"retreating": "retreat", "retreats": "retreat", "full": "fall", "fallback": "fall back", "regrouping": "regroup", "scattering": "scatter",
	"bridged": "bridge", "fort": "ford", "fords": "ford", "nought": "north", "nor": "north", "sauce": "south", "yeast": "east", "waste": "west", "vest": "west",
	"stopping": "stop", "moving": "move", "movie": "move", "defending": "defend", "guarding": "guard", "charging": "charge",
	"centre's": "centre", "center's": "center", "infantries": "infantry", "infantrymen": "infantry", "air craft": "aircraft",
	"aurites": "aurite", "orit": "aurite", "aurit": "aurite", "oreit": "aurite",
}
## Words that carry nothing: dropped before matching, never counted against the order.
const FILLER := ["the", "a", "an", "to", "on", "at", "of", "and", "then", "please", "okay", "ok", "general", "uh", "um", "now",
	"in", "into", "onto", "toward", "towards", "for", "from", "with", "by", "up", "over", "near", "around", "our", "your",
	"that", "this", "it", "is", "are", "let's", "lets", "us", "we", "i", "want", "need", "all right", "alright", "go go", "quick", "quickly",
	"fast", "immediately", "right now", "units", "unit", "squad", "team", "guys", "sir", "yes", "position", "side", "my"]
const NUMS := {"one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "1": 1, "2": 2, "3": 3, "4": 4, "5": 5, "won": 1, "to": 2, "too": 2, "for": 4, "free": 3}

## What the announcer says back (tools/voice_lines.tsv, keys ord_*), and the card's verb.
const LABEL := {"attack": "ATTACK", "move": "MOVE", "hold": "HOLD", "flank": "FLANK", "stop": "STOP", "home": "FALL BACK",
	"scatter": "SCATTER", "regroup": "REGROUP", "nofire": "HOLD FIRE", "fire": "WEAPONS FREE"}
## Orders that need a place, and those that never take one.
const NEED_WHERE := ["move"]
const NO_WHERE := ["stop", "home", "scatter", "regroup", "nofire", "fire"]

var _phr: Array = []   # [tokens, slot, value] longest first, built on first use

static func _norm(text: String) -> PackedStringArray:
	var s := text.to_lower()
	var out := ""
	for ch in s:
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "'" else " "
	var words := PackedStringArray()
	for w in out.split(" ", false):
		var h: String = HEARD.get(w, w)
		for p in h.split(" ", false): words.append(p)
	return words

func _table(extra: Dictionary) -> Array:
	var rows: Array = []
	for k in WHO: rows.append([k, "who", WHO[k]])
	for k in WHAT: rows.append([k, "what", WHAT[k]])
	for k in DIRS: rows.append([k, "dir", k.replace(" ", "")])
	for k in KINDS: rows.append([k, "kind", KINDS[k]])
	for k in BASES: rows.append([k, "base", BASES[k]])
	for k in ELSE: rows.append([k, ELSE[k], ELSE[k]])
	for k in SIDES: rows.append([k, "side", SIDES[k]])
	for k in extra: rows.append([k, extra[k][0], extra[k][1]])
	for k in FILLER: rows.append([k, "fill", ""])
	var out: Array = []
	for r in rows: out.append([String(r[0]).split(" ", false), r[1], r[2]])
	out.sort_custom(func(a, b): return a[0].size() > b[0].size())
	return out

static func lev(a: String, b: String) -> int:
	if a == b: return 0
	var prev := PackedInt32Array(); prev.resize(b.length() + 1)
	for j in b.length() + 1: prev[j] = j
	for i in a.length():
		var cur := PackedInt32Array(); cur.resize(b.length() + 1); cur[0] = i + 1
		for j in b.length():
			cur[j + 1] = mini(mini(cur[j] + 1, prev[j + 1] + 1), prev[j] + (0 if a[i] == b[j] else 1))
		prev = cur
	return prev[b.length()]

## Context words of this match: {"types": {spoken name: unit type}, "blds": {spoken name: building type}}.
## Built by names() from the data tables for the player's faction.
static func names(D, fac: String) -> Dictionary:
	var types := {}; var blds := {}
	var full := {}
	for t in D.UN:
		var u: Dictionary = D.UN[t]
		if String(u.get("fac", "")) not in ["", fac] or fac in u.get("no", []) or u.get("req", []).has("never"): continue
		var n := String(u.name).to_lower()
		full[n] = t; full[n + "s"] = t
		# "Warden" for the Warden Tank: the last word alone, unless it is one of ours (tanks, troops) or taken
		var last := n.get_slice(" ", n.get_slice_count(" ") - 1)
		if not types.has(last) and not WHO.has(last) and not WHO.has(last + "s"): types[last] = t; types[last + "s"] = t
	for n in full: types[n] = full[n]   # a whole name beats someone else's last word
	for b in D.BLD:
		var n := String(D.BLD[b].name).to_lower()
		blds[n] = b
		var last := n.get_slice(" ", n.get_slice_count(" ") - 1)
		if not blds.has(last) and not KINDS.has(last) and not BASES.has(last): blds[last] = b
	return {"types": types, "blds": blds}

## Reads orders from the recognizer's guesses (best first). Returns the best reading:
## {"heard": text, "words": [[word, slot]], "orders": [clause], "score"}; a clause is
## {"who": [values], "what", "side", "dir", "kind", "base", "bld", "there", "enemy", "sq", "missing"}.
## slot "" = a word that was not understood (shown dim on the card), "fill" = a word that carries nothing.
func parse(guesses: Array, ctx: Dictionary = {}) -> Dictionary:
	var extra := {}
	for k in ctx.get("types", {}): extra[k] = ["who", "type:" + ctx.types[k]]
	for k in ctx.get("blds", {}): if not extra.has(k): extra[k] = ["bld", ctx.blds[k]]
	_phr = _table(extra)
	var best := {}
	for gi in guesses.size():
		var r := _parse_one(String(guesses[gi]))
		r.score -= gi * 0.02   # the engine's own order breaks ties
		if best.is_empty() or r.score > best.score: best = r
	if best.is_empty(): best = {"heard": "", "words": [], "orders": [], "score": 0.0}
	return best

func _parse_one(text: String) -> Dictionary:
	var w := _norm(text)
	var words: Array = []
	var marks: Array = []   # [slot, value] per matched phrase, in order
	var i := 0
	while i < w.size():
		if w[i] in ["squad", "group", "team"] and i + 1 < w.size() and NUMS.has(w[i + 1]):
			marks.append(["who", "sq:%d" % NUMS[w[i + 1]]]); words.append([w[i], "who"]); words.append([w[i + 1], "who"]); i += 2; continue
		var hit = null
		for p in _phr:
			var n: int = p[0].size()
			if i + n > w.size(): continue
			var ok := true
			for k in n:
				if w[i + k] != p[0][k]: ok = false; break
			if ok: hit = p; break
		if hit == null and w[i].length() >= 5:
			# a near miss of one of our words ("atack", "regoup"): one letter off, two on long words
			var lim := 1 if w[i].length() < 8 else 2
			for p in _phr:
				if p[0].size() == 1 and p[1] != "fill" and p[0][0].length() >= 4 and lev(w[i], p[0][0]) <= lim: hit = p; break
		if hit == null:
			words.append([w[i], ""]); i += 1; continue
		var n2: int = hit[0].size()
		for k in n2: words.append([w[i + k], hit[1]])
		if hit[1] != "fill": marks.append([hit[1], hit[2]])
		i += n2
	# clauses: a new one starts when a WHO comes after an order, or a second order comes (same units)
	var orders: Array = []
	var cl := _clause()
	for m in marks:
		var slot: String = m[0]; var val = m[1]
		if slot == "who" and cl.what != "" and (cl.who.size() or _has_where(cl)):
			orders.append(cl); cl = _clause()
		elif slot == "what" and cl.what != "" and not (cl.what == "move" and val != "move") and not (val == "move" and cl.what != "move"):
			var who: Array = cl.who.duplicate(); orders.append(cl); cl = _clause(); cl.who = who
		match slot:
			"who": if not cl.who.has(val): cl.who.append(val)
			"what":
				# "go" + "attack" / "go hold": the stronger verb wins
				if cl.what == "" or cl.what == "move": cl.what = val
			"dir": cl.dir = val
			"kind": cl.kind = val
			"base": cl.base = val
			"bld": cl.bld = val
			"there": cl.there = true
			"enemy": cl.enemy = true
			"side": cl.side = val
	orders.append(cl)
	orders = orders.filter(func(c): return c.what != "" or c.who.size() or _has_where(c) or c.side != "")
	# "left flank" with no verb, "hold fire" read as hold + fire... a side alone means flank
	for c in orders:
		if c.what == "" and c.side != "": c.what = "flank"
		if c.what == "": c.missing = "what"
		elif c.what in NEED_WHERE and not _has_where(c): c.missing = "where"
		if c.base == "any": c.base = "enemy" if c.what in ["attack", "flank"] else "own"
		if c.what in NO_WHERE: c.dir = ""; c.kind = ""; c.base = ""; c.bld = ""; c.there = false; c.enemy = false
	var content := 0; var got := 0
	for x in words:
		if x[1] == "fill": continue
		content += 1
		if x[1] != "": got += 1
	var full := orders.filter(func(c): return c.missing == "").size()
	var score: float = (float(got) / maxf(1.0, content)) + full * 0.5 - (orders.size() - full) * 0.25
	if orders.is_empty(): score = 0.0
	return {"heard": " ".join(w), "words": words, "orders": orders, "score": score}

func _clause() -> Dictionary:
	return {"who": [], "what": "", "side": "", "dir": "", "kind": "", "base": "", "bld": "", "there": false, "enemy": false, "missing": ""}

static func _has_where(c: Dictionary) -> bool:
	return c.dir != "" or c.kind != "" or c.base != "" or c.bld != "" or c.there or c.enemy

## The card's three parts for one clause: [who, what, where] as short capital words.
static func card_parts(c: Dictionary, D = null) -> Array:
	var who := []
	for v in c.who:
		if v == "all": who.append("ALL ARMY")
		elif v == "sel": who.append("PICKED")
		elif v == "rest": who.append("THE REST")
		elif v.begins_with("cat:"): who.append({"inf": "INFANTRY", "veh": "VEHICLES", "air": "AIR", "sea": "FLEET"}[v.substr(4)])
		elif v.begins_with("sq:"): who.append("SQUAD " + v.substr(3))
		elif v.begins_with("type:") and D != null: who.append(String(D.UN[v.substr(5)].name).to_upper() + "S")
		else: who.append(v.to_upper())
	var what: String = LABEL.get(c.what, "?")
	if c.what == "flank": what += " " + (c.side if c.side != "" else "left").to_upper()
	var where := ""
	if c.there: where = "THERE"
	elif c.enemy and c.kind == "" and c.base == "": where = "NEAREST ENEMY"
	else:
		var parts := []
		if c.dir != "": parts.append({"northeast": "NORTH-EAST", "northwest": "NORTH-WEST", "southeast": "SOUTH-EAST", "southwest": "SOUTH-WEST", "centre": "CENTRE", "center": "CENTRE", "central": "CENTRE", "middle": "CENTRE", "northern": "NORTH", "southern": "SOUTH", "eastern": "EAST", "western": "WEST", "top": "NORTH", "bottom": "SOUTH"}.get(c.dir, c.dir.to_upper()))
		if c.base != "": parts.append("OUR BASE" if c.base == "own" else "ENEMY BASE")
		if c.kind != "": parts.append({"cross": "CROSSING", "high": "HIGH GROUND", "ore": "ORE FIELD"}[c.kind])
		if c.bld != "" and D != null: parts.append(String(D.BLD[c.bld].name).to_upper())
		where = " ".join(parts)
	return [" + ".join(who) if who.size() else "", what, where]

# ---------------- places on this map ----------------

## Named places of the map, worked out from the ground: crossings (bridges, fords, narrow banks), high ground,
## ore fields. Each: {"kind", "p": world Vector2, "tiles": [i], "name"}. Call again after the ground changes.
static func landmarks(S, D) -> Array:
	var MW: int = Sim.MW; var MH: int = Sim.MH
	var out: Array = []
	var cross := PackedByteArray(); cross.resize(MW * MH)
	var high := PackedByteArray(); high.resize(MW * MH)
	var orem := PackedByteArray(); orem.resize(MW * MH)
	for y in MH:
		for x in MW:
			var i := y * MW + x
			if S.lock[i] != 0: continue
			if S.brg[i] or (S.shal[i] != 0 and S.terr[i] != D.WATER): cross[i] = 1
			elif S.terr[i] < D.ROCK and S.terr[i] != D.WATER:
				# a strip of land with water on both sides along one axis: a causeway or a narrow ford
				for ax: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
					var wa := false; var wb := false
					for k: int in [1, 2]:
						var a: Vector2i = Vector2i(x, y) - ax * k; var b: Vector2i = Vector2i(x, y) + ax * k
						if S.inb(a.x, a.y) and S.terr[a.y * MW + a.x] == D.WATER: wa = true
						if S.inb(b.x, b.y) and S.terr[b.y * MW + b.x] == D.WATER: wb = true
					if wa and wb: cross[i] = 1
			if S.hl.size() == MW * MH and S.hl[i] > 0 and S.terr[i] < D.ROCK: high[i] = 1
			if S.ore[i] > 0: orem[i] = 1
	for spec in [["cross", cross, 1], ["high", high, 10], ["ore", orem, 4]]:
		for cl in _clusters(S, spec[1], MW, MH):
			if cl.size() < spec[2]: continue
			var c := Vector2()
			for i in cl: c += Vector2(i % MW + 0.5, i / MW + 0.5)
			c /= cl.size()
			# stand on the place itself: the cluster tile nearest its middle
			var bi: int = cl[0]; var bd := 1e9
			for i in cl:
				var dd := c.distance_squared_to(Vector2(i % MW + 0.5, i / MW + 0.5))
				if dd < bd: bd = dd; bi = i
			var kind: String = spec[0]
			var noun: String = {"cross": "crossing", "high": "high ground", "ore": "ore field"}[kind]
			if kind == "cross":
				var b := 0; var s := 0
				for i in cl:
					if S.brg[i]: b += 1
					elif S.shal[i]: s += 1
				noun = "bridge" if b * 2 >= cl.size() else ("ford" if s * 2 >= cl.size() else "crossing")
			out.append({"kind": kind, "p": Vector2((bi % MW + 0.5) * T, (bi / MW + 0.5) * T), "tiles": cl, "noun": noun})
	# merge bits of one place (a river crossing seen as several bits, ore fields side by side)
	var keep: Array = []
	for l in out:
		var dup := false
		for k in keep:
			if k.kind == l.kind and k.p.distance_to(l.p) < {"cross": 4, "high": 6, "ore": 8}[l.kind] * T: dup = true; break
		if not dup: keep.append(l)
	for l in keep: l.name = compass(S, l.p) + " " + l.noun
	return keep

static func _clusters(S, m: PackedByteArray, MW: int, MH: int) -> Array:
	var seen := PackedByteArray(); seen.resize(MW * MH)
	var out: Array = []
	for i0 in MW * MH:
		if m[i0] == 0 or seen[i0]: continue
		var cl: Array = [i0]; seen[i0] = 1; var qi := 0
		while qi < cl.size():
			var i: int = cl[qi]; qi += 1
			var x := i % MW; var y := i / MW
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var nx := x + dx; var ny := y + dy
					if nx < 0 or ny < 0 or nx >= MW or ny >= MH: continue
					var j := ny * MW + nx
					if m[j] and not seen[j]: seen[j] = 1; cl.append(j)
		out.append(cl)
	return out

## "north", "south-east", "central": where a point sits on the map.
static func compass(S, p: Vector2) -> String:
	var c := Vector2(Sim.MW, Sim.MH) * T * 0.5
	var d := (p - c) / c
	if d.length() < 0.3: return "central"
	var a := rad_to_deg(atan2(-d.y, d.x))
	var names := ["east", "north-east", "north", "north-west", "west", "south-west", "south", "south-east"]
	return names[int(round(fposmod(a, 360.0) / 45.0)) % 8]

static func _dirv(dir: String) -> Vector2:
	var k := dir.replace(" ", "")
	return (DIRS.get(k, Vector2.ZERO) as Vector2).normalized()

# ---------------- what an order means on this map ----------------

## The units a clause speaks to. ctx: {"sel": [Ent], "last": [ids], "squads": Callable(n) -> [Ent]}.
static func units_for(S, c: Dictionary, ctx: Dictionary) -> Array:
	var mine: Array = S.ents.filter(func(e): return e.alive and e.kind == "u" and e.team == 0 and not e.captive and not e.d.harv and not e.d.get("ship", false) and e.intun <= 0)
	var picked: Array = ctx.get("sel", []).filter(func(e): return e.alive and e.kind == "u" and e.team == 0)
	if c.who.is_empty():
		return picked if picked.size() else mine.filter(func(e): return not e.d.eng)
	var out: Array = []
	for v in c.who:
		var add: Array = []
		if v == "all": add = mine.filter(func(e): return not e.d.eng)
		elif v == "sel": add = picked
		elif v == "rest":
			var last: Array = ctx.get("last", [])
			add = mine.filter(func(e): return not e.d.eng and not last.has(e.id))
		elif v.begins_with("cat:"):
			var cat: String = v.substr(4)
			add = mine.filter(func(e):
				var air: bool = e.d.get("air", false); var sea: bool = S.mob(e) in [1, 3]
				if cat == "air": return air
				if cat == "sea": return sea
				return not air and not sea and e.d.get("cat", "") == cat)
		elif v.begins_with("type:"):
			var t: String = v.substr(5)
			add = mine.filter(func(e): return e.type == t)
		elif v.begins_with("sq:") and ctx.has("squads"):
			add = (ctx.squads as Callable).call(int(v.substr(3)))
		for e in add:
			if not out.has(e): out.append(e)
	return out

static func centre(units: Array) -> Vector2:
	var c := Vector2()
	for u in units: c += Vector2(u.x, u.y)
	return c / maxf(1.0, units.size())

## Where a clause points: {"p": Vector2 or null, "ent": Ent or null, "why": reason when nothing fits}.
## ctx: {"marks": landmarks(), "tap": Vector2 or null, "cam": Vector2}.
static func place_for(S, c: Dictionary, units: Array, ctx: Dictionary) -> Dictionary:
	var from: Vector2 = centre(units) if units.size() else ctx.get("cam", Vector2.ZERO)
	var mapc := Vector2(Sim.MW, Sim.MH) * T * 0.5
	var dv := _dirv(c.dir) if c.dir != "" else Vector2.ZERO
	var central: bool = c.dir != "" and dv == Vector2.ZERO
	if c.there:
		var p = ctx.get("tap", null)
		return {"p": p if p != null else ctx.get("cam", from), "ent": null}
	if c.bld != "":
		var bs: Array = S.ents.filter(func(e): return e.alive and e.kind == "b" and e.type == c.bld and (e.team == 0 or e.seen) and (e.team != 0 or not c.enemy) and (e.team == 0 or c.what != "hold"))
		if bs.is_empty(): return {"p": null, "ent": null, "why": "No " + String(c.bld) + " in sight"}
		var b: Ent = _pick(bs.map(func(e): return [e, Vector2(e.x, e.y)]), from, dv, mapc, central)
		return {"p": Vector2(b.x, b.y), "ent": b if b.team != 0 else null}
	if c.base != "":
		var bs: Array
		if c.base == "own":
			bs = S.ents.filter(func(e): return e.alive and e.kind == "b" and e.team == 0 and e.type == "hq")
			if bs.is_empty(): bs = S.ents.filter(func(e): return e.alive and e.kind == "b" and e.team == 0)
		else:
			bs = S.ents.filter(func(e): return e.alive and e.kind == "b" and e.team != 0 and e.seen and e.type == "hq")
			if bs.is_empty(): bs = S.ents.filter(func(e): return e.alive and e.kind == "b" and e.team != 0 and e.seen and e.d.get("weapon", "") == "")
			if bs.is_empty(): bs = S.ents.filter(func(e): return e.alive and e.kind == "b" and e.team != 0 and e.seen)
		if bs.is_empty(): return {"p": null, "ent": null, "why": "No base found yet" if c.base == "enemy" else "We have no base"}
		var b: Ent = _pick(bs.map(func(e): return [e, Vector2(e.x, e.y)]), from, dv, mapc, central)
		return {"p": Vector2(b.x, b.y), "ent": null}
	if c.kind != "":
		var ls: Array = ctx.get("marks", []).filter(func(l): return l.kind == c.kind and _known(S, l))
		if ls.is_empty(): return {"p": null, "ent": null, "why": "No " + {"cross": "crossing", "high": "high ground", "ore": "ore field"}[c.kind] + " found yet"}
		var l: Dictionary = _pick(ls.map(func(l): return [l, l.p]), from, dv, mapc, central)
		return {"p": l.p, "ent": null, "name": l.name}
	if c.dir != "":
		var p := mapc + Vector2(dv.x * mapc.x, dv.y * mapc.y) * 0.72
		return {"p": _open_near(S, p, units), "ent": null}
	if c.enemy or c.what in ["attack", "flank"]:
		var g = nearest_enemy(S, from)
		if g == null: return {"p": null, "ent": null, "why": "No enemy in sight"}
		return {"p": g, "ent": null, "name": "nearest enemy"}
	return {"p": null, "ent": null}

## Best of [thing, point]: furthest along the spoken direction, else (no direction) nearest to `from`.
static func _pick(items: Array, from: Vector2, dv: Vector2, mapc: Vector2, central: bool):
	var best = null; var bs := -1e18
	for it in items:
		var p: Vector2 = it[1]
		var s: float
		if central: s = -p.distance_to(mapc)
		elif dv != Vector2.ZERO: s = (p - mapc).dot(dv) - p.distance_to(from) * 0.05
		else: s = -p.distance_to(from)
		if s > bs: bs = s; best = it[0]
	return best

static func _known(S, l: Dictionary) -> bool:
	for i in l.tiles:
		if S.vis[i] > 0: return true
	return false

## Middle of the visible enemy closest to `from` (the group around the nearest enemy), or null.
static func nearest_enemy(S, from: Vector2):
	var es: Array = S.ents.filter(func(e): return e.alive and e.team != 0 and e.team < 9 and not e.captive and S.visible_to_player(e) and (e.kind == "u" or e.d.get("weapon", "") != "" or e.type == "hq"))
	if es.is_empty(): es = S.ents.filter(func(e): return e.alive and e.team != 0 and e.kind == "b" and e.seen)
	if es.is_empty(): return null
	var n: Ent = es[0]; var bd := 1e18
	for e in es:
		var dd := from.distance_squared_to(Vector2(e.x, e.y))
		if dd < bd: bd = dd; n = e
	var c := Vector2(); var k := 0
	for e in es:
		if Vector2(e.x, e.y).distance_to(Vector2(n.x, n.y)) < 6 * T: c += Vector2(e.x, e.y); k += 1
	return c / k

## A tile near p the units can stand on (land units: walkable ground; boats: water).
static func _open_near(S, p: Vector2, units: Array) -> Vector2:
	var m := 0
	if units.size(): m = S.mob(units[0]) if not units[0].d.get("air", false) else -1
	var tx := clampi(int(p.x / T), 0, Sim.MW - 1); var ty := clampi(int(p.y / T), 0, Sim.MH - 1)
	for r in 12:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r: continue
				var x := tx + dx; var y := ty + dy
				if not S.inb(x, y) or S.lock[y * Sim.MW + x] != 0: continue
				if m == -1 or S.passable(m, x, y): return Vector2((x + 0.5) * T, (y + 0.5) * T)
	return Vector2((tx + 0.5) * T, (ty + 0.5) * T)

## The flank's first leg: beside the line from the units to the target, on the spoken side, as the units see it
## (facing the target: left of "east" is north). Returns a point the units can reach.
static func flank_point(S, from: Vector2, to: Vector2, side: String, units: Array) -> Vector2:
	var d := to - from
	var L := d.length()
	if L < 1.0: return to
	var f := d / L
	var left := Vector2(f.y, -f.x)
	var s := 1.0 if side != "right" else -1.0
	var off := clampf(L * 0.45, 5.0 * T, 14.0 * T)
	var p := from + f * L * 0.55 + left * s * off
	p.x = clampf(p.x, T, (Sim.MW - 1) * T); p.y = clampf(p.y, T, (Sim.MH - 1) * T)
	return _open_near(S, p, units)
