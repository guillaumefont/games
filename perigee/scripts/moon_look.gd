class_name MoonLook
## How a moon looks: every moon is one of a few kinds of world (cratered rock, banded gas, cracked
## ice, molten crust), lit from one side like a small sphere, some with a moonlet circling them,
## and each one bounces when the ship is caught. Looks only: the kind of world comes from a hash of
## the moon's number, never from `sim.rng` or `main._vis`, so worlds and their seeds stay exactly as
## they were. The surfaces are small white textures made once and tinted with the palette colour,
## so a moon keeps its colour (and palettes keep their lightness steps); one shared shading texture
## on top gives the light, the shadow side and a lit rim.

const INK := Color("f3ecdf")
const SPACE := Color("141634")
const SIZE := 96 ## texture size in pixels
const LOOKS := ["rock", "bands", "ice", "magma"]
## Light comes from the upper left, like the old crescent shadow.
const LIGHT := Vector3(-0.5, -0.55, 0.67)

static var _tex := {} ## "rock" -> Texture2D, "ice_over" -> Texture2D, "shade" -> Texture2D, ...


## Which world a moon is. Twins share theirs (same `k`), so a pair reads as a pair.
static func look_of(pl) -> String:
	if pl.k == 0:
		return "rock" # the first moon is always the same friendly rock
	return LOOKS[posmod(hash(pl.k * 7919 + 17), LOOKS.size())]


## About one moon in three has a little moonlet going round it (never twins or pulsars, which
## already have their own marks).
static func has_moonlet(pl) -> bool:
	return pl.kind == "moon" and pl.k > 0 and posmod(hash(pl.k * 104729 + 3), 3) == 0


## The squash and bounce when the ship is caught: `flash` runs from 1 down to 0 in half a second.
static func bounce(flash: float) -> float:
	if flash <= 0.0:
		return 1.0
	return 1.0 + 0.16 * flash * sin((1.0 - flash) * PI * 3.0)


## Draws moon `pl` at `c` (world position) in `col` at opacity `fade`. `off` is the world-to-screen
## offset main.gd draws with (camera plus shake) and `vs` its world-to-screen scale (main.view_scale), so the
## transform can be put back afterwards.
static func draw(canvas: CanvasItem, pl, c: Vector2, col: Color, fade: float, t: float, calm: bool, off: Vector2,
		vs := 1.0) -> void:
	var look := look_of(pl)
	var s := 1.0 if calm else bounce(pl.flash)
	var r: float = pl.pr * s
	var moonlet := has_moonlet(pl)
	var m_an := t * 1.3 + float(pl.k)
	var m_pos := c + Transform2D(-0.4, Vector2.ZERO) * Vector2(cos(m_an) * pl.pr * 1.75, sin(m_an) * pl.pr * 0.55)
	var m_r: float = maxf(2.2, pl.pr * 0.16)
	var m_col := col.lerp(INK, 0.55)
	if moonlet and sin(m_an) < 0.0: # behind the moon
		canvas.draw_circle(m_pos, m_r, Color(m_col.darkened(0.35), fade), true, -1.0, true)

	# the surface turns with the moon's spin; bands keep a fixed tilt and drift sideways instead
	var turn: float = pl.spin
	if look == "bands":
		turn = -0.35 + 0.5 * fposmod(float(hash(pl.k * 31 + 1)) / 1000.0, 1.0)
	canvas.draw_set_transform(off + c * vs, turn, Vector2(vs, vs))
	var rect := Rect2(-r, -r, 2.0 * r, 2.0 * r)
	canvas.draw_texture_rect(texture(look), rect, false, Color(col, fade))
	match look:
		"ice":
			canvas.draw_texture_rect(texture("ice_over"), rect, false, Color(INK, 0.75 * fade))
		"magma":
			# glowing seams that slowly breathe
			var glow := 0.75 if calm else 0.6 + 0.3 * sin(t * 2.2 + float(pl.k))
			canvas.draw_texture_rect(texture("magma_over"), rect, false, Color(col.lerp(Color("ffe6a0"), 0.6), glow * fade))
		"bands":
			# a storm that rides round with the bands
			var sx := fposmod(t * 0.05 + float(pl.k) * 0.37, 1.4) - 0.7
			var storm := Rect2(Vector2(sx * r, 0.25 * r) - Vector2(0.28, 0.16) * r, Vector2(0.56, 0.32) * r)
			if absf(sx) < 0.62:
				canvas.draw_texture_rect(texture("storm"), storm, false, Color(col.darkened(0.3), 0.9 * fade))
	canvas.draw_set_transform(off, 0.0, Vector2(vs, vs))
	# light and shadow, fixed to the sun whatever the spin
	var sr := r * 1.03 # a hair wider, so no sliver of the lit surface shows past the night side
	canvas.draw_texture_rect(texture("shade"), Rect2(c - Vector2(sr, sr), Vector2(sr, sr) * 2.0), false, Color(1, 1, 1, fade))

	if moonlet and sin(m_an) >= 0.0: # in front
		canvas.draw_circle(m_pos, m_r, Color(m_col, fade), true, -1.0, true)
		canvas.draw_circle(m_pos + Vector2(m_r, m_r) * 0.3, m_r * 0.7, Color(SPACE, 0.3 * fade), true, -1.0, true)


static func texture(id: String) -> Texture2D:
	if not _tex.has(id):
		_tex[id] = ImageTexture.create_from_image(_make(id))
	return _tex[id]


# ---------- the textures, made once ----------

static func _make(id: String) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.seed = hash(id)
	noise.frequency = 0.05
	var craters := _craters(id)
	var half := SIZE / 2.0
	for y in SIZE:
		for x in SIZE:
			var u := (x + 0.5 - half) / half
			var v := (y + 0.5 - half) / half
			var d := sqrt(u * u + v * v)
			# a soft edge one pixel wide, so the disc stays smooth when scaled
			var edge := clampf((1.0 - d) * half + 0.5, 0.0, 1.0)
			var px := Color(1, 1, 1, 0)
			if edge > 0.0:
				px = _pixel(id, u, v, d, noise, craters)
				px.a *= edge
			img.set_pixel(x, y, px)
	return img


static func _craters(id: String) -> Array:
	var out := []
	if id != "rock" and id != "ice":
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id + "craters")
	for i in (7 if id == "rock" else 4):
		var a := rng.randf() * TAU
		var dist := sqrt(rng.randf()) * 0.75
		out.append({"c": Vector2(cos(a), sin(a)) * dist, "r": rng.randf_range(0.12, 0.3) if id == "rock" else rng.randf_range(0.06, 0.12)})
	return out


static func _pixel(id: String, u: float, v: float, d: float, noise: FastNoiseLite, craters: Array) -> Color:
	var p := Vector2(u, v)
	var n := noise.get_noise_2d(u * 40.0, v * 40.0) # about -0.6..0.6
	match id:
		"rock":
			var g := 0.9 + 0.12 * n
			for cr in craters:
				var q: float = p.distance_to(cr.c) / cr.r
				if q < 1.0:
					g = minf(g, 0.74 + 0.1 * q * q) # a dark floor
				elif q < 1.25:
					g = maxf(g, 1.0 - (q - 1.0) * 0.4) # a pale raised rim
			return Color(g, g, g, 1)
		"bands":
			var warp := 0.25 * noise.get_noise_2d(u * 25.0, v * 60.0)
			var b := sin((v + warp) * 11.0) * 0.5 + 0.5
			var g := lerpf(0.72, 1.0, b) + 0.04 * n
			return Color(g, g, g, 1)
		"ice":
			var g := 0.97 + 0.05 * n
			for cr in craters:
				if p.distance_to(cr.c) < cr.r:
					g = 0.86
			return Color(g, g, g, 1)
		"ice_over":
			# frost caps and thin bright cracks
			var cap := clampf((absf(v) - 0.62) * 6.0, 0.0, 1.0)
			var crack_n := absf(noise.get_noise_2d(u * 55.0 + 9.0, v * 55.0))
			var crack := clampf(1.0 - crack_n * 22.0, 0.0, 1.0) * 0.8
			return Color(1, 1, 1, maxf(cap, crack))
		"magma":
			var g := 0.6 + 0.16 * n # a dark crust
			return Color(g, g, g, 1)
		"magma_over":
			var seam_n := absf(noise.get_noise_2d(u * 38.0 - 5.0, v * 38.0 + 3.0))
			var seam := clampf(1.0 - seam_n * 9.0, 0.0, 1.0)
			return Color(1, 1, 1, seam)
		"storm":
			var g := clampf(1.0 - d, 0.0, 1.0)
			return Color(1, 1, 1, minf(1.0, g * 2.5) * 0.8)
		"shade":
			# the lit side, the night side and a pale rim where the light grazes the edge
			var nz := sqrt(maxf(0.0, 1.0 - d * d))
			var lambert := Vector3(u, v, nz).dot(LIGHT.normalized())
			var night := clampf((0.6 - lambert) * 1.3, 0.0, 1.0)
			var rim := clampf((d - 0.82) / 0.18, 0.0, 1.0) * clampf(-(u + v) * 0.9, 0.0, 1.0)
			var shine := clampf((lambert - 0.8) * 4.0, 0.0, 1.0) * 0.3
			if rim + shine > night:
				return Color(1, 1, 1, clampf(rim * 0.45 + shine, 0.0, 1.0))
			return Color(SPACE.r, SPACE.g, SPACE.b, night * 0.8)
	return Color(1, 1, 1, 1)
