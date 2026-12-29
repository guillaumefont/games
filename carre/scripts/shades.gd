class_name Shades
extends RefCounted
## The trees' shadows on the snow round the rider, sharper than what was baked: squares of 16 m at 10 cm, worked out on
## the phone while they ride (Guillaume, 2026-12-29: "précalculés à 50cm puis amélioration incrémentale", "sur une tâche de
## fond"). The sun stands still, so each square is worked out once and kept as long as it is near. A thread of its own
## does all the work; the game only hands the graphics card one finished square a frame, and lets it fade in over the baked
## one. Too late, or without threads (in a browser), the baked shadows are simply still there. The
## buildings' part comes ready made (built.bin), the trees' does not: there are 40,000 of them.

const SQUARE := 16.0
const DOTS := 160                     # across a square, without its rim of one
const ALL := DOTS + 2
const ACROSS := 8                     # squares kept each way: they wrap round
const FADE := 0.35                    # s
const AHEAD := 26.0                   # m: the middle of them lies there
const DARK := 0.94                    # how much of the sun a tree takes, as in shadows.py
const NONE := Vector2i(1 << 30, 0)

var on := OS.has_feature("threads") or not OS.has_feature("web")
var made := 0                         # squares, and the longest and total time they took (s): for the tests
var slowest := 0.0
var spent := 0.0
var _m: Mountain
var _hills: Image
var _built: PackedByteArray           # where each picture ends (four bytes each), then the pictures
var _black: Image
var _tex := Texture2DArray.new()
var _ready_tex: ImageTexture
var _ready_im := Image.create_empty(ACROSS, ACROSS, false, Image.FORMAT_R8)
var _holds: Array[Vector2i] = []      # which square each place has on the graphics card
var _seen := PackedFloat32Array()     # and how far it has faded in
var _mid := NONE
# shared with the thread, under _lock
var _lock := Mutex.new()
var _bell := Semaphore.new()
var _wanted: Array[Vector2i] = []
var _done := []                       # [square, picture]
var _stop := false
var _thread: Thread
# the thread's own
var _skirts: Array = []
var _by := {}                         # square -> the trees that stand in it, as places in `firs`
var _laid := {}                       # tree -> [box, points on the snow]
var _x := Vector2.ZERO                # along the snow away from the sun, for each metre down


func _init(m: Mountain) -> void:
	_m = m
	_holds.resize(ACROSS * ACROSS)
	_holds.fill(NONE)
	_seen.resize(ACROSS * ACROSS)
	var blank: Array[Image] = []
	for i in ACROSS * ACROSS if on else 1:
		blank.append(Image.create_empty(ALL if on else 1, ALL if on else 1, false, Image.FORMAT_R8))
	_tex.create_from_images(blank)
	_ready_tex = ImageTexture.create_from_image(_ready_im)
	if on:
		_thread = Thread.new()
		_thread.start(_work, Thread.PRIORITY_LOW)


func dress(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("shades", _tex)
	mat.set_shader_parameter("shades_in", _ready_tex)


func close() -> void:
	if _thread:
		_lock.lock()
		_stop = true
		_lock.unlock()
		_bell.post()
		_thread.wait_to_finish()
		_thread = null


## Once per drawn frame.
func follow(at: Vector2, ahead: Vector2, dt: float) -> void:
	if not on:
		return
	var c := Vector2i(((at + ahead * AHEAD - _m.origin) / SQUARE).round())       # the corner in the middle
	if c != _mid:
		_mid = c
		_ask(at)
	var fresh = null
	if _lock.try_lock():                  # the thread holds it for an instant only, but never wait for it
		if not _done.is_empty():
			fresh = _done.pop_front()
		_lock.unlock()
	var changed := false
	if fresh != null and _inside(fresh[0]):
		var k := _place(fresh[0])
		if fresh[1] != null:
			_tex.update_layer(fresh[1], k)
		_holds[k] = fresh[0]
		_seen[k] = 0.0 if fresh[1] != null else -1.0
		changed = true
	for k in _seen.size():
		if _holds[k] != NONE and not _inside(_holds[k]):
			_holds[k] = NONE
			_seen[k] = 0.0
			changed = true
		elif _holds[k] != NONE and _seen[k] >= 0.0 and _seen[k] < 1.0:
			_seen[k] = minf(_seen[k] + dt / FADE, 1.0)
			changed = true
	if changed:
		for k in _seen.size():
			_ready_im.set_pixel(k % ACROSS, k / ACROSS, Color(maxf(_seen[k], 0.0), 0, 0))
		_ready_tex.update(_ready_im)


func _inside(s: Vector2i) -> bool:
	return s.x >= _mid.x - ACROSS / 2 and s.x < _mid.x + ACROSS / 2 and s.y >= _mid.y - ACROSS / 2 and s.y < _mid.y + ACROSS / 2


static func _place(s: Vector2i) -> int:
	return posmod(s.y, ACROSS) * ACROSS + posmod(s.x, ACROSS)


## Asks for every square that is missing, those nearest the rider's way first.
func _ask(at: Vector2) -> void:
	var list: Array[Vector2i] = []
	var most := Vector2i(_m.size) * int(_m.cell) / int(SQUARE)
	for j in range(maxi(_mid.y - ACROSS / 2, 0), mini(_mid.y + ACROSS / 2, most.y)):
		for i in range(maxi(_mid.x - ACROSS / 2, 0), mini(_mid.x + ACROSS / 2, most.x)):
			var s := Vector2i(i, j)
			if _holds[_place(s)] != s:
				list.append(s)
	var near := (Vector2(_mid) + (at - _m.origin) / SQUARE) * 0.5 - Vector2(0.5, 0.5)
	list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return near.distance_squared_to(a) > near.distance_squared_to(b))
	_lock.lock()
	_wanted = list
	for d in _done:
		_wanted.erase(d[0])
	_lock.unlock()
	_bell.post()


# --- on the thread. It only reads the mountain, which never changes.

func _work() -> void:
	_setup()
	while true:
		_bell.wait()
		while true:
			_lock.lock()
			var stop := _stop
			var s: Vector2i = NONE if _wanted.is_empty() else _wanted.pop_back()
			_lock.unlock()
			if stop:
				return
			if s == NONE:
				break
			var t := Time.get_ticks_usec()
			var im := _make(s)
			var took := (Time.get_ticks_usec() - t) / 1e6
			_lock.lock()
			_done.append([s, im])
			made += 1
			spent += took
			slowest = maxf(slowest, took)
			_lock.unlock()


func _setup() -> void:
	_hills = Mountain._picture("hills", Image.FORMAT_RGB8)
	_built = FileAccess.get_file_as_bytes(Mountain.DIR + "built.bin")
	_black = Image.create_empty(ALL, ALL, false, Image.FORMAT_RGBA8)
	_black.fill(Color(0, 0, 0, DARK))
	var s := Scenery.SUN
	_x = -Vector2(s.x, s.z) / s.y
	for t in Woods.TREES[0][0]:
		_skirts.append(Woods._skirt(t, Woods.TREES[0][0], Woods.TREES[0][1]))
	for i in range(0, _m.firs.size(), 3):
		var k := Vector2i(((Vector2(_m.firs[i], _m.firs[i + 1]) - _m.origin) / SQUARE).floor())
		if not _by.has(k):
			_by[k] = PackedInt32Array()
		_by[k].append(i)


## How much sun each dot of a square gets; null where the baked one has to do.
func _make(s: Vector2i) -> Image:
	if s.x == 0 or s.y == 0 or (s.x + 1) * 4 >= _hills.get_width() or (s.y + 1) * 4 >= _hills.get_height():
		return null
	var from := _m.origin + Vector2(s) * SQUARE
	var box := Rect2(from, Vector2(SQUARE, SQUARE)).grow(0.2)
	var mask := Image.create_empty(ALL, ALL, false, Image.FORMAT_RGBA8)       # black, as thick as the shade
	var there := false
	var where := _hills.get_pixel(s.x * 4, s.y * 4)
	var no := where.g8 + where.b8 * 256 - 1
	if no >= 0:
		var b := Image.new()
		b.load_webp_from_buffer(_built.slice(_built.decode_u32(no * 4), _built.decode_u32(no * 4 + 4)))
		mask.blit_rect_mask(_black, b, Rect2i(0, 0, ALL, ALL), Vector2i.ZERO)
		there = true
	# whoever can throw a shadow here stands towards the sun
	var way := -_x.normalized()
	var asked := {}
	for step in 6:
		var c := Vector2(s) + Vector2(0.5, 0.5) + way * step * 0.9
		for j in range(-1, 2):
			for i in range(-1, 2):
				var k := Vector2i(floori(c.x) + i, floori(c.y) + j)
				if asked.has(k) or not _by.has(k):
					continue
				asked[k] = true
				for tree: int in _by[k]:
					var l: Array = _lay(tree)
					if box.intersects(l[0]):
						_paint(mask, l[1], from)
						there = true
	# the hills' own shadows, 4 m a dot, a dot's middle 1 m past its corner
	var hill := Image.create_empty(6, 6, false, Image.FORMAT_RGB8)
	hill.blit_rect(_hills, Rect2i(s.x * 4 - 1, s.y * 4 - 1, 6, 6), Vector2i.ZERO)
	hill.resize(240, 240, Image.INTERPOLATE_BILINEAR)
	var out := hill.get_region(Rect2i(49, 49, ALL, ALL))
	if there:
		# edges a little soft
		mask.resize(ALL / 2, ALL / 2, Image.INTERPOLATE_BILINEAR)
		mask.resize(ALL, ALL, Image.INTERPOLATE_BILINEAR)
		out.convert(Image.FORMAT_RGBA8)
		out.blend_rect(mask, Rect2i(0, 0, ALL, ALL), Vector2i.ZERO)
	out.convert(Image.FORMAT_R8)
	return out


## A tree's shadow: its skirts laid on the snow along the sun's way. Kept, for the next square it reaches into.
func _lay(tree: int) -> Array:
	if _laid.has(tree):
		return _laid[tree]
	if _laid.size() > 3000:
		_laid.clear()
	var x := _m.firs[tree]
	var z := _m.firs[tree + 1]
	var at := Woods.place(_m, x, z, _m.firs[tree + 2], Woods.kind(_m, x, z))
	var all: Array[PackedVector2Array] = []
	var box := Rect2(Vector2(x, z), Vector2.ZERO)
	for skirt: Array in _skirts:
		var p := PackedVector2Array()
		for v: Vector3 in skirt:
			p.append(_down(at * v))
			box = box.expand(p[-1])
		all.append(p)
	var side := Vector2(-_x.y, _x.x).normalized() * at.basis.x.length() * 0.022      # the trunk, seen as a flat board
	var foot := Vector2(at.origin.x, at.origin.z)
	var up := _down(at * Vector3(0, 0.2, 0))
	all.append(PackedVector2Array([foot - side, foot + side, up + side, up - side]))
	_laid[tree] = [box, all]
	return _laid[tree]


## Where the sun's ray through a point comes down on the snow.
func _down(p: Vector3) -> Vector2:
	var a := Vector2(p.x, p.z)
	var over := p.y - _m.height(a.x, a.y)
	if over <= 0.0:
		return a
	var near := 0.0                       # m down: above the snow there, and under it at `far`
	var far := over
	for i in 16:
		var q := a + _x * far
		var now := p.y - far - _m.height(q.x, q.y)
		if now <= 0.0:
			# between the two, twice nearer
			for n in 2:
				var mid := lerpf(near, far, over / maxf(over - now, 0.001))
				q = a + _x * mid
				var then := p.y - mid - _m.height(q.x, q.y)
				if absf(then) < 0.03:
					return q
				if then > 0.0:
					near = mid
					over = then
				else:
					far = mid
					now = then
			return a + _x * lerpf(near, far, over / maxf(over - now, 0.001))
		near = far
		over = now
		far += maxf(now, 0.3)
	return a + _x * far


func _paint(im: Image, all: Array, from: Vector2) -> void:
	for p: PackedVector2Array in all:
		if p.size() == 4:
			fill(im, _dot(p[0], from), _dot(p[1], from), _dot(p[2], from))
			fill(im, _dot(p[0], from), _dot(p[2], from), _dot(p[3], from))
			continue
		var n := p.size() - 1
		var tip := _dot(p[n], from)
		var a := _dot(p[n - 1], from)
		for k in n:
			var b := _dot(p[k], from)
			fill(im, a, b, tip)
			a = b


static func _dot(p: Vector2, from: Vector2) -> Vector2:
	return (p - from) * (DOTS / SQUARE) + Vector2(0.5, 0.5)         # (1 for the rim, less half a dot)


## A triangle, line by line.
static func fill(im: Image, a: Vector2, b: Vector2, c: Vector2, ink := Color(0, 0, 0, DARK)) -> void:
	if b.y < a.y:
		var t := a
		a = b
		b = t
	if c.y < a.y:
		var t := a
		a = c
		c = t
	if c.y < b.y:
		var t := b
		b = c
		c = t
	var y0 := maxi(ceili(a.y), 0)
	var y1 := mini(floori(c.y), im.get_height() - 1)
	if y0 > y1 or maxf(maxf(a.x, b.x), c.x) < 0.0 or minf(minf(a.x, b.x), c.x) > im.get_width():
		return
	var long := (c.x - a.x) / maxf(c.y - a.y, 0.0001)
	var up := (b.x - a.x) / maxf(b.y - a.y, 0.0001)
	var down := (c.x - b.x) / maxf(c.y - b.y, 0.0001)
	for y in range(y0, y1 + 1):
		var l := a.x + (y - a.y) * long
		var r := a.x + (y - a.y) * up if y < b.y else b.x + (y - b.y) * down
		if r < l:
			var t := l
			l = r
			r = t
		var i := ceili(l)
		var n := floori(r) - i + 1
		if n > 0:
			im.fill_rect(Rect2i(i, y, n, 1), ink)
