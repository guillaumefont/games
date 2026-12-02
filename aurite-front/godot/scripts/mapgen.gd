class_name MapGen
extends RefCounted
## Campaign maps: noise ground plus the hand-placed shapes of a mission's "map" (see campaign.gd).
## Writes Sim.terr, Sim.ore and Sim.elev. A map may be any size ("size": [w, h], 64 x 64 when absent). Every key point (bases, objectives, posts, spawn points) ends up reachable
## from the player's start: where it is not, a ford or a pass is cut.

static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-6: return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)

static func _poly_dist(p: Vector2, pts: Array) -> float:
	var best := 1e9
	for i in range(pts.size() - 1):
		best = min(best, _seg_dist(p, Vector2(pts[i][0], pts[i][1]), Vector2(pts[i + 1][0], pts[i + 1][1])))
	if pts.size() == 1: best = p.distance_to(Vector2(pts[0][0], pts[0][1]))
	return best

static func generate(S, mp: Dictionary, sd: int, keys: Array) -> void:
	var s := sd % 9973
	var terr: PackedByteArray = S.terr
	var ore: PackedInt32Array = S.ore
	var rock_th: float = mp.get("rock", 0.72)
	var dirt_th: float = mp.get("dirt", 0.6)
	var sea = mp.get("sea", null)
	for y in Sim.MH:
		for x in Sim.MW:
			var p := Vector2(x, y)
			var n1 := Sim.fbm(x / 8.0, y / 8.0, s + 1); var n2 := Sim.fbm(x / 5.0, y / 5.0, s + 2)
			var wob := (Sim.fbm(x / 6.0, y / 6.0, s + 7) - 0.5) * 1.6
			var t := D.GRASS
			if n2 > dirt_th: t = D.DIRT
			if n1 > rock_th: t = D.ROCK
			if sea != null:
				var e := 0.0
				match sea.edge:
					"n": e = y
					"s": e = Sim.MH - 1 - y
					"w": e = x
					"e": e = Sim.MW - 1 - x
				var dd: float = e - sea.d - wob * 1.5
				if dd < 0: t = D.WATER
				elif dd < 1.6: t = D.SAND
			for l in mp.get("lakes", []):
				var dd: float = p.distance_to(Vector2(l[0], l[1])) - l[2] - wob
				if dd < 0: t = D.WATER
				elif dd < 1.2 and t != D.WATER: t = D.SAND
			for il in mp.get("isles", []):   # [x, y, r]: an island of grass with a sand rim, out in the water
				var di: float = p.distance_to(Vector2(il[0], il[1])) - il[2] - wob
				if di < -1.3: t = D.GRASS if t == D.WATER or t == D.SAND else t
				elif di < 0: t = D.SAND
			for rv in mp.get("rivers", []):
				var dd: float = _poly_dist(p, rv.pts) + wob * 0.5
				if dd < rv.w: t = D.WATER
				elif dd < rv.w + 1.0 and t != D.ROCK and t != D.WATER: t = D.SAND
			for rg in mp.get("ridges", []):
				if _poly_dist(p, rg.pts) + wob * 0.6 < rg.w: t = D.ROCK
			for m in mp.get("mesas", []):
				if p.distance_to(Vector2(m[0], m[1])) + wob < m[2]: t = D.ROCK
			for g in mp.get("gaps", []) + mp.get("gaps2", []):
				if p.distance_to(Vector2(g[0], g[1])) < g[2]:
					if t == D.WATER:
						t = D.SAND
						if mp.get("fords", "") == "shallow": S.shal[y * Sim.MW + x] = 1   # a ford you wade, and boats still pass
					elif t == D.ROCK: t = D.DIRT
			for rd in mp.get("roads", []):
				if _poly_dist(p, rd) < 0.95:
					if t == D.WATER: t = D.SAND
					elif t != D.SAND: t = D.DIRT
			terr[y * Sim.MW + x] = t
	var clear := func(cx: int, cy: int, r: float) -> void:
		for y in range(cy - int(r) - 1, cy + int(r) + 2):
			for x in range(cx - int(r) - 1, cx + int(r) + 2):
				if not Sim.inb(x, y): continue
				if Vector2(x - cx, y - cy).length() <= r:
					var i := y * Sim.MW + x
					if terr[i] >= D.ROCK: terr[i] = D.GRASS
	_shallows(S, mp)
	apply_levels(S, mp, s)
	clear.call(mp.p0[0], mp.p0[1], 7.0)
	if mp.get("e0", null) != null: clear.call(mp.e0[0], mp.e0[1], 6.5)
	for c in mp.get("clear", []): clear.call(c[0], c[1], c[2])
	for k in keys: clear.call(k[0], k[1], k[2] if k.size() > 2 else 2.0)
	for f in mp.get("ore", []):
		var fx: int = f[0]; var fy: int = f[1]; var r: float = f[2]
		for y in range(fy - 5, fy + 6):
			for x in range(fx - 5, fx + 6):
				if not Sim.inb(x, y): continue
				var dd := Vector2(x - fx, y - fy).length() + (Sim.hash2(x, y, s + 5) - 0.5) * 1.3
				var i := y * Sim.MW + x
				if dd < r:
					if terr[i] >= D.ROCK: terr[i] = D.DIRT
					ore[i] = maxi(20, int(round((160 + (1 - dd / r) * 340) * float(mp.get("orem", 1.0)) / 20.0)) * 20)   # "orem": thinner (or richer) fields
					if terr[i] == D.GRASS: terr[i] = D.DIRT
	# aurite reefs: fields on the sea floor (open water or shallows), richer than land fields (D.REEF)
	for f in mp.get("reefs", []):
		var fx: int = f[0]; var fy: int = f[1]; var r: float = f[2]
		for y in range(fy - 6, fy + 7):
			for x in range(fx - 6, fx + 7):
				if not Sim.inb(x, y): continue
				var i := y * Sim.MW + x
				if not (terr[i] == D.WATER or S.shal[i]): continue
				var dd := Vector2(x - fx, y - fy).length() + (Sim.hash2(x, y, s + 9) - 0.5) * 1.3
				if dd < r: ore[i] = int(round((160 + (1 - dd / r) * 340) * D.REEF.rich / 20.0)) * 20
	# every key point reachable from the player start (not on a sea map, "keepSea": islands are meant to need a transport)
	for k in ([] if mp.get("keepSea", false) else [mp.get("e0", null)] + keys):
		if k == null: continue
		for attempt in 4:
			var seen := _flood(terr, mp.p0[0], mp.p0[1])
			var ki: int = clampi(k[1], 0, Sim.MH - 1) * Sim.MW + clampi(k[0], 0, Sim.MW - 1)
			if seen[ki]: break
			var best := -1; var bd := 1e9
			for i in Sim.MW * Sim.MH:
				if not seen[i]: continue
				var dd := Vector2(i % Sim.MW - k[0], i / Sim.MW - k[1]).length()
				if dd < bd: bd = dd; best = i
			_carve(terr, best % Sim.MW, best / Sim.MW, k[0], k[1])

## Shallows (Sim.shal): "shelf": n turns open water within n tiles of dry land into shallows (a coast you can wade
## along), "shallows": [[x, y, r]] turns the water in each circle into shallows (a sandbank, a reef top).
static func _shallows(S, mp: Dictionary) -> void:
	var terr: PackedByteArray = S.terr
	var MW: int = Sim.MW; var MH: int = Sim.MH
	var n: float = mp.get("shelf", 0.0)
	if n > 0:
		var mark := PackedByteArray(); mark.resize(MW * MH)
		var r := int(ceil(n))
		for i in MW * MH:
			if terr[i] != D.WATER: continue
			var x: int = i % MW; var y: int = i / MW
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if not Sim.inb(x + dx, y + dy) or Vector2(dx, dy).length() > n: continue
					var t: int = terr[(y + dy) * MW + x + dx]
					if t != D.WATER and t != D.ROCK and not S.shal[(y + dy) * MW + x + dx]: mark[i] = 1
		for i in MW * MH:
			if mark[i]: terr[i] = D.SAND; S.shal[i] = 1
	for c in mp.get("shallows", []):
		for i in MW * MH:
			if terr[i] == D.WATER and Vector2(i % MW + 0.5 - c[0], i / MW + 0.5 - c[1]).length() <= c[2]: terr[i] = D.SAND; S.shal[i] = 1

static func _flood(terr: PackedByteArray, sx: int, sy: int) -> PackedByteArray:
	var seen := PackedByteArray(); seen.resize(Sim.MW * Sim.MH)
	var q := [sy * Sim.MW + sx]; seen[q[0]] = 1
	while q.size() > 0:
		var c: int = q.pop_back()
		var cx := c % Sim.MW; var cy := c / Sim.MW
		for dxy in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var nx: int = cx + dxy[0]; var ny: int = cy + dxy[1]
			if not Sim.inb(nx, ny): continue
			var n := ny * Sim.MW + nx
			if seen[n] or terr[n] >= D.ROCK: continue
			seen[n] = 1; q.append(n)
	return seen

static func _carve(terr: PackedByteArray, ax: int, ay: int, bx: int, by: int) -> void:
	var n := int(Vector2(bx - ax, by - ay).length() * 2) + 2
	for k in n + 1:
		var f := float(k) / n
		var x := int(round(ax + (bx - ax) * f)); var y := int(round(ay + (by - ay) * f))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if not Sim.inb(x + dx, y + dy): continue
				var i := (y + dy) * Sim.MW + x + dx
				if terr[i] == D.ROCK: terr[i] = D.DIRT
				elif terr[i] == D.WATER: terr[i] = D.SAND

static func _tile_in(x: int, y: int, sh: Dictionary) -> bool:
	if sh.has("rect"): return x >= sh.rect[0] and y >= sh.rect[1] and x < sh.rect[2] and y < sh.rect[3]
	if sh.has("c"): return Vector2(x + 0.5 - sh.c[0], y + 0.5 - sh.c[1]).length() <= sh.c[2]
	if sh.has("ring"):   # [cx, cy, r0, r1]: between two radii (a crater's terraces)
		var dd := Vector2(x + 0.5 - sh.ring[0], y + 0.5 - sh.ring[1]).length()
		return dd >= sh.ring[2] and dd <= sh.ring[3]
	if sh.has("pts"): return _poly_dist(Vector2(x + 0.5, y + 0.5), sh.pts) <= sh.get("w", 1.5)
	return false

## Raised ground: "levels": [{"rect" | "c" | "ring" | "pts" + "w", "z": height in tiles}] stack up (a plateau on a terrace),
## "ramps": [[x, y, r]] are the ways up. A level is Sim.LVL_H high, and height decides vision (Sim.update_vision). Where a level ends without a ramp its upper edge becomes cliff (rock).
static func apply_levels(S, mp: Dictionary, s: int) -> void:
	var lv: Array = mp.get("levels", [])
	if lv.is_empty(): return
	var MW: int = Sim.MW; var MH: int = Sim.MH
	var terr: PackedByteArray = S.terr
	var add := PackedFloat32Array(); add.resize(MW * MH)
	for L in lv:
		for i in MW * MH:
			if _tile_in(i % MW, i / MW, L): add[i] += float(L.z) * Sim.LVL_H
	var ramp := PackedByteArray(); ramp.resize(MW * MH)
	for r in mp.get("ramps", []):
		for i in MW * MH:
			if Vector2(i % MW + 0.5 - r[0], i / MW + 0.5 - r[1]).length() <= r[2]: ramp[i] = 1
	# ramps: blur the step so the ground slopes up
	for pass_n in 6:
		var nx := add.duplicate()
		for i in MW * MH:
			if not ramp[i]: continue
			var x: int = i % MW; var y: int = i / MW; var sum := 0.0; var n := 0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if Sim.inb(x + dx, y + dy): sum += add[(y + dy) * MW + x + dx]; n += 1
			nx[i] = sum / n
		add = nx
	for i in MW * MH:
		S.elev[i] += add[i]
		if ramp[i]:
			if terr[i] >= D.ROCK: terr[i] = D.DIRT
			continue
		var x: int = i % MW; var y: int = i / MW
		for dxy in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var ax: int = x + dxy[0]; var ay: int = y + dxy[1]
			if not Sim.inb(ax, ay): continue
			var j := ay * MW + ax
			if add[i] - add[j] >= Sim.LVL_H * 0.5 and not ramp[j]:
				if terr[i] != D.ROCK: S.cliff[i] = 1
				terr[i] = D.ROCK; break

## Draws a patch on the ground as it is, without noise (Sim.change_terrain): "fill": [{shape, "t"}] with t one of
## grass, dirt, sand, water, rock; "ridges", "mesas" (rock); "rivers", "lakes" (water, sand banks); "gaps" (a ford or
## a pass); "roads"; "levels" and "ramps" (raise or lower ground). Ore under new rock or water is gone.
static func patch(S, pt: Dictionary, sd: int) -> void:
	var MW: int = Sim.MW; var MH: int = Sim.MH
	var terr: PackedByteArray = S.terr
	var s := sd % 9973
	var TN := {"grass": D.GRASS, "dirt": D.DIRT, "sand": D.SAND, "water": D.WATER, "rock": D.ROCK, "shallow": D.SAND}
	for y in MH:
		for x in MW:
			var i := y * MW + x
			var p := Vector2(x, y)
			var wob := (Sim.fbm(x / 6.0, y / 6.0, s + 7) - 0.5) * 1.6
			var t: int = terr[i]
			var sh: int = S.shal[i]
			for f in pt.get("fill", []):
				if _tile_in(x, y, f): t = TN[f.t]; sh = 1 if f.t == "shallow" else 0
			for l in pt.get("lakes", []):
				var dd: float = p.distance_to(Vector2(l[0], l[1])) - l[2] - wob
				if dd < 0: t = D.WATER
				elif dd < 1.2 and t != D.WATER and t != D.ROCK: t = D.SAND
			for rv in pt.get("rivers", []):
				var dd: float = _poly_dist(p, rv.pts) + wob * 0.5
				if dd < rv.w: t = D.WATER
				elif dd < rv.w + 1.0 and t != D.ROCK and t != D.WATER: t = D.SAND
			for rg in pt.get("ridges", []):
				if _poly_dist(p, rg.pts) + wob * 0.6 < rg.w: t = D.ROCK
			for m in pt.get("mesas", []):
				if p.distance_to(Vector2(m[0], m[1])) + wob < m[2]: t = D.ROCK
			for g in pt.get("gaps", []):
				if p.distance_to(Vector2(g[0], g[1])) < g[2]:
					if t == D.WATER: t = D.SAND
					elif t == D.ROCK: t = D.DIRT
			for rd in pt.get("roads", []):
				if _poly_dist(p, rd) < 0.95:
					if t == D.WATER: t = D.SAND
					elif t != D.SAND: t = D.DIRT
			terr[i] = t
			S.shal[i] = sh if t == D.SAND else 0
	_shallows(S, pt)
	apply_levels(S, pt, s)
