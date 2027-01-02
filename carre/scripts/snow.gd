class_name Snow
extends Node3D
## The snow: the mountain's grid drawn by a shader, and a "dent map" the board presses into it.
##
## The dent map is a square of snow (`SPAN` m at `CELL` m) that travels with the rider: heights
## above or below the untouched surface, wrapped round like a tile so nothing is ever copied. Each
## step presses the board into it and heaps the pushed snow on the sides, more to the
## outside of a turn. A fine mesh round the rider (`_near`) moves with the dents; the light on them
## comes from the map itself, so the trace stays smooth.

const CELL := 0.05
const N := 512
const SPAN := CELL * N
const TILE := 32                       # the map goes to the graphics card in tiles this wide, only those that changed
const TILES := N / TILE
const NEAR := Vector2(44.0, 44.0)      # the fine mesh (m), at 0.33 m
const NEAR_AHEAD := 7.0                # how far its middle lies ahead of the rider

const SHADER := """
shader_type spatial;
render_mode cull_back, unshaded, shadows_disabled;
uniform highp sampler2D hmap : filter_nearest, repeat_disable;        // the mountain's height, 24 bits
uniform sampler2D lit_map : filter_linear_mipmap_anisotropic, repeat_disable;     // slopes, light off other slopes, sky
uniform sampler2D sun_map : filter_linear_mipmap, repeat_disable;                  // the shadows of hills, trees and houses, 1 m
uniform sampler2D sun_fine : filter_linear, repeat_disable;       // the same at 0.5 m along the runs: squares of 32 m, in a sheet
uniform sampler2D sun_where : filter_nearest, repeat_disable;     // where in the sheet each square is, 0 for none
uniform sampler2DArray shades : filter_linear, repeat_disable;     // and finer yet, worked out as they ride (`Shades`)
uniform sampler2D shades_in : filter_nearest, repeat_enable;      // how far each of its squares has come in
uniform vec3 sun_light = vec3(0.7);
uniform vec3 shade_light = vec3(0.4);
uniform vec3 sun_thrown = vec3(0.7);  // what the slopes throw back of it
uniform vec3 to_sun;
uniform vec4 mist;                   // the air's colour, and how much of it there is per metre
uniform sampler2D ground_map : filter_linear_mipmap_anisotropic, repeat_disable;  // rock, powder, groomed, ice
uniform highp vec2 m_origin;
uniform vec2 m_size;
uniform float m_low;
uniform sampler2D paint : filter_linear, repeat_disable;
uniform sampler2DArray dents : filter_linear, repeat_disable;
uniform sampler2D tracks : filter_linear, repeat_enable;              // older lines, coarser and wider
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D woods : filter_linear, repeat_disable;     // where forest stands, 32 m
uniform vec3 woods_at;
uniform highp vec2 rider;
uniform highp vec2 shades_at;          // the corner in the middle of those squares, counted in squares
uniform highp vec2 eye;
uniform highp vec4 near;            // the fine mesh's corner and size
uniform float span;
uniform float cell;
uniform float track_span;
uniform sampler2D figure : filter_linear, repeat_disable;     // whoever moves, as the sun sees them: their shadows
uniform highp vec3 figure_at;
uniform vec3 figure_x;
uniform vec3 figure_y;
uniform highp vec4 box = vec4(-1e6, -1e6, 1e6, 1e6);     // the map cuts the mountain off here
varying highp vec3 at;
varying float dist;

LIGHT_SUMS
highp float mh(ivec2 i) {
	vec3 b = texelFetch(hmap, i, 0).rgb * 255.0;
	return dot(floor(b + 0.5), vec3(0.00390625, 1.0, 256.0));
}

// the mountain, as Mountain._wide: a quadratic spline over its 2 m cells
highp float wide(highp vec2 p) {
	highp vec2 f = clamp((p - m_origin) * 0.5, vec2(1.0), m_size - 2.51);
	ivec2 i = ivec2(f + 0.5);
	f -= vec2(i);
	highp vec2 a = 0.5 * (0.5 - f) * (0.5 - f);
	highp vec2 c = 0.5 * (0.5 + f) * (0.5 + f);
	highp vec2 b = 1.0 - a - c;
	highp float y0 = mh(i + ivec2(-1, -1)) * a.x + mh(i + ivec2(0, -1)) * b.x + mh(i + ivec2(1, -1)) * c.x;
	highp float y1 = mh(i + ivec2(-1, 0)) * a.x + mh(i) * b.x + mh(i + ivec2(1, 0)) * c.x;
	highp float y2 = mh(i + ivec2(-1, 1)) * a.x + mh(i + ivec2(0, 1)) * b.x + mh(i + ivec2(1, 1)) * c.x;
	return m_low + y0 * a.y + y1 * b.y + y2 * c.y;
}

highp float ground(highp vec2 p) {
	return wide(p);
}

float seen(highp vec2 p) {
	vec2 d = abs(p - rider);
	return 1.0 - smoothstep(span * 0.40, span * 0.465, max(d.x, d.y));
}

float dent(highp vec2 p) {
	// the map lies in tiles, each with a rim one dot wide taken from its neighbours
	highp vec2 q = fract(p / span) * TILES;
	vec2 t = min(floor(q), TILES - 1.0);
	return texture(dents, vec3(((q - t) * TILE_DOTS + 1.0) / (TILE_DOTS + 2.0), t.y * TILES + t.x)).r;
}

void vertex() {
	highp vec3 w;
#ifdef FINE
	{
		w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		w.xz = clamp(w.xz, box.xy, box.zw);
		highp float h = ground(w.xz);
		// the rim meets the 2 m tiles
		vec2 q = (w.xz - near.xy) / near.zw;
		float rim = smoothstep(0.0, 0.08, min(min(q.x, 1.0 - q.x), min(q.y, 1.0 - q.y)));
		highp vec2 c = floor(w.xz / 2.0) * 2.0;
		vec2 f = (w.xz - c) / 2.0;
		if (rim < 1.0) {
			highp float coarse = mix(mix(ground(c), ground(c + vec2(2.0, 0.0)), f.x),
					mix(ground(c + vec2(0.0, 2.0)), ground(c + vec2(2.0, 2.0)), f.x), f.y);
			h = mix(coarse, h, rim);
		}
		float o = 0.09;
		float d = (dent(w.xz + vec2(o, o)) + dent(w.xz + vec2(-o, o)) + dent(w.xz + vec2(o, -o)) + dent(w.xz + vec2(-o, -o))) * 0.25;
		w.y = h + d * seen(w.xz) * rim;
	}
#else
	{
		// a block of 16 x 16 cells; towards its far edge every other line of points slides onto the next
		// one, so it has become the coarser block it touches there
		highp float c = MODEL_MATRIX[0].x;
		highp vec2 p = MODEL_MATRIX[3].xz + VERTEX.xz * c;
		float k = clamp((distance(p, eye) / (REACH * c * 0.5) - 0.72) / 0.24, 0.0, 1.0);
		p -= fract(VERTEX.xz * 0.5) * 2.0 * c * k;
		p = clamp(p, box.xy, box.zw);
		w = vec3(p.x, ground(p), p.y);
	}
#endif
	at = w;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
	dist = length((VIEW_MATRIX * vec4(at, 1.0)).xyz);
}

void fragment() {
#ifdef EDGE
	vec2 hole = (at.xz - near.xy) / near.zw;
	if (min(min(hole.x, 1.0 - hole.x), min(hole.y, 1.0 - hole.y)) > 0.012) {
		discard;
	}
#endif
	vec2 muv = ((at.xz - m_origin) * 0.5 + 0.5) / m_size;
	vec4 lm = texture(lit_map, muv);
	vec4 gm = texture(ground_map, muv);
	vec2 e2 = lm.rg * 2.0 - 1.0;
	vec2 g = e2 / max(1.0 - abs(e2), 0.08);
	float steep = length(g);
	g *= 1.35;                            // the light makes more of every hollow than there is
	float near_by = 1.0 - smoothstep(12.0, 75.0, dist);
	vec2 a1 = texture(grain, at.xz * vec2(0.075, 0.10)).rg - 0.5;
#ifdef DISTANT
	vec2 a2 = vec2(0.0);
#else
	vec2 a2 = texture(grain, at.zx * vec2(0.31, 0.27)).rg - 0.5;
#endif
	vec2 a3 = texture(grain, at.xz * vec2(0.017, 0.021)).rg - 0.5;
	vec2 a4 = texture(grain, at.zx * vec2(0.0043, 0.0051)).rg - 0.5;

	// bare rock: its edge broken up by the noise, snow holding on its ledges
	vec2 r1 = vec2(0.0);
	vec2 r2 = vec2(0.0);
	float layer = 0.0;
	float rock = 0.0;
	float faces = 0.0;
	if (gm.r > 0.03) {
		// looked at square on, from the south or from the east, so nothing is smeared along the face
		faces = smoothstep(0.36, 0.64, abs(g.x) / (abs(g.x) + abs(g.y) + 0.001));
		r1 = mix(texture(grain, at.xy * vec2(0.021, 0.047)).rg, texture(grain, at.zy * vec2(0.021, 0.047)).rg, faces) - 0.5;
		r2 = mix(texture(grain, at.yx * vec2(0.17, 0.09)).rg, texture(grain, at.yz * vec2(0.17, 0.09)).rg, faces) - 0.5;
		layer = texture(grain, vec2(at.y * 0.031 + r1.x * 0.05, (at.x + at.z) * 0.0017)).g - 0.5;
		rock = smoothstep(0.40, mix(0.66, 0.56, smoothstep(8.0, 60.0, dist)), gm.r + ((a3.x + r1.x) * 0.5 + a1.y * 0.35 + layer * 0.55) * mix(1.0, 0.45, smoothstep(500.0, 2200.0, dist)));
		rock = mix(rock, smoothstep(0.38, 1.05, gm.r + layer * 0.3) * 0.9, smoothstep(2500.0, 4500.0, dist));      // from over the map: patches, no thin scribbles
	}

	// a road: how much of its tarmac shows here. Nobody leaves a mark on that
	vec4 line = texture(paint, muv);
	float bare = 0.0;
	float in_road = 0.0;
	if (line.a > 0.9 && line.r > 0.01) {
		in_road = (line.r - 0.5) * 8.0 + a3.x * 0.9;
		bare = smoothstep(-0.35, 0.45, in_road);
	}

	float cut = 0.0;
	float combed = 0.0;
	float heap = 0.0;
#ifndef DISTANT
	float v = seen(at.xz);
#ifdef FINE
	if (v > 0.0) {
		float e = cell;
		float l = dent(at.xz - vec2(e, 0.0));
		float r = dent(at.xz + vec2(e, 0.0));
		float t = dent(at.xz - vec2(0.0, e));
		float b = dent(at.xz + vec2(0.0, e));
		vec2 wall = vec2(r - l, b - t) / (2.0 * e) * v;
		g += wall / (1.0 + 0.55 * length(wall)) * (1.0 - bare);      // the sides of a trench are lit by its other side
		float mid = (l + r + t + b) * 0.25 * v;
		cut = clamp(-mid * mix(8.0, 3.4, clamp(-mid * 5.0, 0.0, 1.0)), 0.0, 1.0);
		heap = clamp(mid * 7.0, 0.0, 1.0);
	}
#endif
	vec2 rd = abs(at.xz - rider);
	float old = 1.0 - smoothstep(track_span * 0.38, track_span * 0.47, max(rd.x, rd.y));
	if (old > 0.0) {
		vec2 tuv = at.xz / track_span;
		float e = 0.8 / 2048.0;
		vec2 which = vec2(1.0 - v, v);        // close by, today's lines are in the dents
		float l = dot(texture(tracks, tuv - vec2(e, 0.0)).rg, which);
		float r = dot(texture(tracks, tuv + vec2(e, 0.0)).rg, which);
		float t = dot(texture(tracks, tuv - vec2(0.0, e)).rg, which);
		float b = dot(texture(tracks, tuv + vec2(0.0, e)).rg, which);
		g += vec2(r - l, b - t) * 4.2 * old * (1.0 - bare);
		float mid = (l + r + t + b) * 0.25 - TRACK_ZERO;
		cut = max(cut, clamp(-mid * 2.6, 0.0, 1.0) * old);
		combed = clamp((texture(tracks, tuv).b - TRACK_ZERO) * 2.0, 0.0, 1.0) * old;       // where a groomer has just been
	}
	cut *= 1.0 - bare;
	heap *= 1.0 - bare;
	combed *= 1.0 - bare;
#endif

	float groomed = gm.b;
	float lake = smoothstep(0.84, 0.95, gm.a);
	float ice = gm.a * (1.0 - lake);
	// wind ripples and soft lumps, fading with distance; rougher where the snow was thrown
	g += ((a4 * 0.12 + a3 * 0.08) + a1 * (0.02 + 0.04 * near_by)) * mix(1.0, 0.18, max(groomed, lake)) + a2 * (0.10 + 0.9 * heap) * near_by;
	// what the wind carved where no groomer goes: long low ridges across it, some places more than others
	float wild = (1.0 - max(groomed, lake)) * (1.0 - smoothstep(90.0, 420.0, dist));
	float scraped = 0.0;                  // where the wind has the snow worn down to the hard old layer, in streaks
	if (wild > 0.0) {
		vec2 along_ = vec2(at.x * 0.85 + at.z * 0.53, at.z * 0.85 - at.x * 0.53);
		vec2 carved = texture(grain, along_ * vec2(0.083, 0.019)).rg - 0.5;
		g += vec2(0.85, 0.53) * carved.x * wild * max(0.34 * smoothstep(-0.12, 0.22, a4.y + 0.06), 0.75 * smoothstep(0.15, 0.6, ice));
		scraped = carved.y * wild;
	}
	float plain = smoothstep(450.0, 1100.0, dist);      // rock across the valley is one tone: its grain would only crawl
	g += (r1 * 1.1 * (1.0 - 0.85 * plain) + r2 * (1.0 - smoothstep(40.0, 260.0, dist))) * rock * mix(0.45, 1.0, smoothstep(8.0, 45.0, dist));
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));

	vec3 snow = vec3(0.83, 0.835, 0.85);
#ifndef DISTANT
	// the groomer's fine ribs on the runs
	float comb_at = dot(at.xz, vec2(0.966, 0.259)) / 0.13;
	float comb = 0.5 + 0.5 * sin(comb_at * 6.2832);
	float fine_ = smoothstep(0.26, 0.10, max(fwidth(at.x), fwidth(at.z)));       // its ribs, close enough to tell them apart
	snow *= 1.0 - (combed > 0.12 ? mix(0.04, 0.115 * smoothstep(0.24, 0.9, combed), fine_) : 0.0) * (1.0 - max(cut, heap));
	snow *= 1.0 - 0.055 * comb * groomed * step(combed, 0.12) * (1.0 - smoothstep(0.08, 0.30, fwidth(comb_at))) * (1.0 - max(cut, heap));
#endif
	snow *= 1.0 - 0.01 * groomed;
	snow = mix(snow, vec3(0.60, 0.65, 0.92), cut * mix(0.50, 0.44, gm.g));     // light goes blue inside a trench
	snow = mix(snow, vec3(0.93, 0.93, 0.93), heap * 0.8);
	// the dotted lines along the runs, wider far off so they are still seen
	if (bare > 0.0) {                     // wet tarmac, snow left between the wheels and at its edges; skied thin where a run goes over it
		float worn = bare * (1.0 - 0.45 * smoothstep(2.7, 3.3, in_road));
		snow = mix(snow, mix(vec3(0.27, 0.285, 0.32), vec3(0.36, 0.375, 0.41), clamp(0.5 + a4.x, 0.0, 1.0)), worn * mix(0.88, 0.74, groomed));
	} else if (line.r > 0.01 && line.a < 0.9 && dist < 1600.0 && min(abs(line.a - 0.2), min(abs(line.a - 0.5), abs(line.a - 0.8))) < 0.05) {
		float off = (line.r - 0.5) * 8.0;
		float half_w = 0.035 + dist * 0.0008;
		float soft_w = 0.07 + dist * 0.0010;
		// the row of dots closes up towards the eye: each time twice as many
		vec2 w1 = normalize(line.gb - 0.5 + 1e-5);
		float w2 = 2.0 * w1.x * w1.x - 1.0;
		float w4 = 2.0 * w2 * w2 - 1.0;
		float row = mix(mix(w4, w2, smoothstep(70.0, 90.0, dist)), w1.x, smoothstep(260.0, 320.0, dist));
		float dots = smoothstep(-0.12, 0.12, row + 0.1) * (1.0 - smoothstep(half_w, half_w + soft_w, abs(off)));
		vec3 ink = line.a < 0.35 ? vec3(0.18, 0.38, 0.80) : (line.a < 0.65 ? vec3(0.82, 0.22, 0.19) : vec3(0.10, 0.11, 0.15));
		snow = mix(snow, ink, dots * (1.0 - cut) * (1.0 - heap) * 0.88);
	}
	snow = mix(snow, vec3(0.70, 0.79, 0.90), ice * clamp(0.42 + scraped * 1.1, 0.15, 0.7));     // wind-scoured, hard and blue
	float crack = smoothstep(0.20, 0.0, abs(a3.x * 1.0 + a1.y * 0.12)) * 0.5;
	vec3 pond = mix(vec3(0.33, 0.50, 0.62), vec3(0.62, 0.74, 0.82), crack);
	snow = mix(snow, pond, lake * smoothstep(-0.16, 0.10, a3.y + a4.x * 1.4) * (1.0 - heap));
	vec3 stone = mix(vec3(0.255, 0.245, 0.25), vec3(0.385, 0.36, 0.345), clamp(0.5 + layer * 1.6 + r2.x * 0.3, 0.0, 1.0));
	stone = mix(stone, vec3(0.52, 0.42, 0.32), smoothstep(0.03, 0.22, r1.y) * 0.10);       // rust where water runs
	stone = mix(stone, vec3(0.27, 0.29, 0.34), smoothstep(0.02, 0.2, -r1.y) * 0.45);       // cold grey in between
	stone *= 1.0 - 0.45 * smoothstep(0.07, 0.0, abs(layer + r2.y * 0.10)) * smoothstep(30.0, 110.0, dist) * (1.0 - smoothstep(300.0, 1200.0, dist));  // the dark line between two beds
	if (rock > 0.0) {       // close by: blocks, and chips on them; from further away buttresses and gullies
		// lit from the upper left, as if they stood out: what is higher than its neighbour towards the sun is light
		vec2 p3 = mix(at.xy, at.zy, step(0.5, faces)) * vec2(1.0, 0.7);
		float close = 1.0 - smoothstep(40.0, 90.0, dist);
		float block = texture(grain, p3 * 0.075).r - texture(grain, p3 * 0.075 + vec2(-0.010, 0.022)).r;
		vec2 p4 = p3 * (dist < 90.0 ? vec2(0.31) : vec2(0.021, 0.011));
		float chip = texture(grain, p4).g - texture(grain, p4 + vec2(-0.012, 0.024)).g;
		float much = dist < 90.0 ? 0.9 * close : 2.2 * smoothstep(90.0, 170.0, dist) * (1.0 - smoothstep(900.0, 2000.0, dist));
		stone *= 1.0 + clamp(block * 2.0 * close + chip * much, -0.45, 0.4);
	}
	stone = mix(stone, vec3(0.30, 0.30, 0.315) * (1.0 + layer * 0.5), plain * 0.85);
	// across the valley a wood is dark ground between the trees
	if (dist > 500.0) {
		float forest = smoothstep(0.25, 0.75, texture(woods, (at.xz - woods_at.xy) / woods_at.z).r + a3.x * 0.5);
		snow = mix(snow, vec3(0.20, 0.31, 0.33), forest * 0.72 * smoothstep(500.0, 1500.0, dist) * (1.0 - groomed));
	}
	vec3 c = mix(snow, stone, rock);
	// the shadows, the open sky and the light one slope throws on another were worked out beforehand
	float sunny = texture(sun_map, muv).r;
#ifndef DISTANT
	highp vec2 near_sq = (at.xz - m_origin) / 16.0;
	vec2 span_off = abs(near_sq - shades_at);
	float finest = 0.0;
	if (max(span_off.x, span_off.y) < 4.0) {
		finest = texelFetch(shades_in, ivec2(floor(mod(near_sq, 8.0))), 0).r * (1.0 - smoothstep(48.0, 62.0, length(near_sq - shades_at) * 16.0));
	}
	float finer = finest > 0.999 ? 0.0 : 1.0 - smoothstep(110.0, 170.0, dist);
	if (finer > 0.0) {
		highp vec2 sq = (at.xz - m_origin) / 32.0;
		vec2 id = floor(texelFetch(sun_where, ivec2(floor(sq)), 0).rg * 255.0 + 0.5);
		float no = id.x + id.y * 256.0 - 1.0;
		if (no >= 0.0) {
			vec2 place = vec2(mod(no, 62.0), floor(no / 62.0 + 0.001));
			sunny = mix(sunny, textureLod(sun_fine, (place * 66.0 + 1.0 + fract(sq) * 64.0) / vec2(textureSize(sun_fine, 0)), 0.0).r, finer);
		}
	}
	if (finest > 0.0) {
		vec2 q = floor(mod(near_sq, 8.0));
		sunny = mix(sunny, textureLod(shades, vec3((fract(near_sq) * 160.0 + 1.0) / 162.0, q.y * 8.0 + q.x), 0.0).r, finest);
	}
#endif
	sunny *= (1.0 - 0.45 * rock * mix(smoothstep(0.1, -0.25, r2.y + r1.y), 0.3, plain));
	float lamp = 0.0;
#ifndef DISTANT
	highp vec3 from = at - figure_at;
	vec2 fuv = vec2(dot(from, figure_x), -dot(from, figure_y)) + 0.5;
	float rim_ = max(abs(fuv.x - 0.5), abs(fuv.y - 0.5));
	if (rim_ < 0.495) {
		vec2 o = vec2(0.9, 0.35) / FIGURE_DOTS;       // four dots, turned a little: no steps along its edges
		vec4 who = textureLod(figure, fuv + o, 0.0) + textureLod(figure, fuv - o, 0.0)
				+ textureLod(figure, fuv + vec2(-o.y, o.x), 0.0) + textureLod(figure, fuv + vec2(o.y, -o.x), 0.0);
		sunny *= 1.0 - 0.23 * who.a * smoothstep(0.495, 0.44, rim_);
		lamp = max(who.r - who.a, 0.0) * 0.25 * smoothstep(0.495, 0.44, rim_);       // a groomer's lamps on the snow
	}
#endif
	// the sky lights what leans back to it more than what faces the slope opposite
	float open = 0.98 * lm.a * 1.25 * clamp(0.36 + 0.74 * dot(n, vec3(0.45, 0.80, 0.40)), 0.40, 1.12);
	vec3 light_c = to_light(c);
	vec3 low = light_c * shade_light * open + to_light(c * sun_thrown * lm.b * GLOW);
	low += light_c * vec3(1.0, 0.80, 0.48) * lamp * 0.42;
	// snow lets light through: the shade starts late and is blue
	float l = clamp((dot(n, to_sun) + 0.03) * 1.12, 0.0, 1.0);
	l *= 1.12 - 0.22 * l;                 // never burnt out: flat snow stays a step under a bank square to the sun, so slopes have shape
	vec3 high = light_c * sun_light * l * sunny * 0.84;
	if (max(lake, ice) > 0.02) {          // it glints
		vec3 h = normalize(normalize(CAMERA_POSITION_WORLD - at) + to_sun);
		high += pow(max(dot(n, h), 0.0), 120.0) * smoothstep(0.8, 0.3, mix(0.9, 0.35, max(lake, ice * 0.6))) * 2.2 * sunny * sun_light;
	}
	float air = 1.0 - exp(-dist * mist.a);
	ALBEDO = both(mix(low, mist.rgb, air), high * (1.0 - air));
	FOG = vec4(0.0);
}
"""

const REACH := 230.0                   # the finest blocks (2 m cells) go this far, each coarser size twice as far
const BLOCK := 32.0
const LEVELS := 5
const SPARE := 0.075                   # rad of blocks beyond the edges of the picture
const TIP := 0.8                       # a line in the snow starts and ends in a point this long

var mountain: Mountain
var trail: Trail
var horizon: Horizon                    # what the ridges hide
var _mesh: ArrayMesh
var _pool: Array[RID] = []             # one instance per block on screen, reused from frame to frame
var _holds: Array[Vector3] = []        # where each of them stands: x, size of a cell, z
var _shown := 0
var _bounds: Array[PackedVector2Array] = []      # lowest and highest of every block, per level
var _planes: Array[Plane] = []
var _from := Vector2.ZERO
var _eye := Vector3.INF
var _face := Vector3.ZERO
var _side := Vector3.ZERO
var _fov := 0.0
var ahead := Vector2(0, -1)            # the way the camera looks: the fine mesh lies mostly there
## One shader cut four ways, so no pixel pays for what it can't show: the fine mesh, the blocks it lies over (only these
## have a hole, and a phone draws a mesh with holes slower), the rest close by, and those further than REACH.
enum {FINE, EDGE, MIDDLE, DISTANT}
var mats: Array[ShaderMaterial] = []
var _worn: Array[int] = []             # which of them each block in the pool has on
var _hole := Rect2()
var shades: Shades                     # the trees' shadows, finer
var figure: Figure                     # the shadows of whoever moves
var _near: MeshInstance3D
var _dents: Image                      # the map, with a rim that repeats the other side
var _tex: Texture2DArray
var _stale := PackedByteArray()        # tiles the graphics card has not seen yet
var _cell := Vector2i(1 << 30, 0)      # the map's middle, in tiles
var _feel := {}                        # rider -> how wide, deep, heaped .. their line is now: it changes smoothly
var _last := {}                        # rider -> where their trench ended
var _way := {}                         # rider -> which way it was going, none before its first piece
var _dirty := true
var _lumps := FastNoiseLite.new()


func setup(m: Mountain) -> void:
	mountain = m
	horizon = Horizon.new(m)
	_lumps.seed = 3
	_lumps.frequency = 0.9
	trail = Trail.new()
	add_child(trail)
	trail.old = OldLines.new()
	trail.old.setup(m)
	_dents = Image.create_empty(N + 2, N + 2, false, Image.FORMAT_RH)
	var blank: Array[Image] = []
	for i in TILES * TILES:
		blank.append(Image.create_empty(TILE + 2, TILE + 2, false, Image.FORMAT_RH))
	_tex = Texture2DArray.new()
	_tex.create_from_images(blank)
	_stale.resize(TILES * TILES)
	var code := SHADER.replace("LIGHT_SUMS", Scenery.SUMS).replace("GLOW", "0.8").replace("REACH", "%.1f" % REACH).replace("TILE_DOTS", "%.1f" % TILE).replace("TILES", "%.1f" % TILES).replace("TRACK_ZERO", "%.3f" % Trail.ZERO).replace("FIGURE_DOTS", "%.1f" % Figure.DOTS)
	var lit := m.light_map
	lit.generate_mipmaps()
	var shade := m.sun_map.duplicate() as Image
	shade.generate_mipmaps()
	var gr := m.ground_map
	gr.generate_mipmaps()
	var maps := {"hmap": ImageTexture.create_from_image(m.height_map),
		"lit_map": ImageTexture.create_from_image(lit), "ground_map": ImageTexture.create_from_image(gr), "sun_map": ImageTexture.create_from_image(shade),
		"sun_fine": ImageTexture.create_from_image(m.pictures.sun_fine),
		"sun_where": ImageTexture.create_from_image(Image.create_from_data(m.size.x / 16, m.size.y / 16, false, Image.FORMAT_RG8, FileAccess.get_file_as_bytes(Mountain.DIR + "sun_where.bin"))),
		"paint": ImageTexture.create_from_image(m.pictures.paint)}
	m.pictures.clear()
	shades = Shades.new(m)
	figure = Figure.new()
	add_child(figure)
	for cut: String in ["FINE", "EDGE", "MIDDLE", "DISTANT"]:
		var sh := Shader.new()
		sh.code = "#define %s\n%s" % [cut, code]
		mats.append(_material(sh, maps))
	_make_blocks()
	var fine := PlaneMesh.new()
	fine.size = NEAR
	fine.subdivide_width = int(NEAR.x * 3.0) - 1
	fine.subdivide_depth = int(NEAR.y * 3.0) - 1
	_near = MeshInstance3D.new()
	_near.mesh = fine
	_near.material_override = mats[FINE]
	_near.custom_aabb = AABB(Vector3(-NEAR.x, -2000, -NEAR.y), Vector3(NEAR.x * 2, 4000, NEAR.y * 2))
	_near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_near)


## The mountain is drawn in blocks of 16 x 16 cells, from 2 m cells near the camera to 32 m ones far off:
## one mesh, moved about, the shader lifts it to the ground. Each block is an instance of its own and not
## an entry in a MultiMesh: on Guillaume's phone a MultiMesh filled anew every frame kept showing its first
## contents, so the ground was missing wherever the first view had not looked.
func _make_blocks() -> void:
	var place := PackedVector3Array()
	var index := PackedInt32Array()
	for j in 17:
		for i in 17:
			place.append(Vector3(i, 0, j))
	for j in 16:
		for i in 16:
			var k := j * 17 + i
			index.append_array([k, k + 1, k + 17, k + 1, k + 18, k + 17])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = place
	a[Mesh.ARRAY_INDEX] = index
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var f := FileAccess.get_file_as_bytes(Mountain.DIR + "bounds.bin").to_float32_array()
	var w := mountain.size.x / 16
	var d := mountain.size.y / 16
	var here := PackedVector2Array()
	for i in w * d:
		here.append(Vector2(f[i * 2] - 2.0, f[i * 2 + 1] + 2.0))
	_bounds.append(here)
	for l in range(1, LEVELS):
		var up := PackedVector2Array()
		for j in range(0, d, 2):
			for i in range(0, w, 2):
				var k := j * w + i
				var a1 := here[k]
				var a2 := here[k + 1]
				var a3 := here[k + w]
				var a4 := here[k + w + 1]
				up.append(Vector2(minf(minf(a1.x, a2.x), minf(a3.x, a4.x)), maxf(maxf(a1.y, a2.y), maxf(a3.y, a4.y))))
		w /= 2
		d /= 2
		_bounds.append(up)
		here = up


func _exit_tree() -> void:
	shades.close()
	horizon.close()
	for r in _pool:
		RenderingServer.free_rid(r)
	_pool.clear()
	_holds.clear()
	_worn.clear()
	_shown = 0


## Chooses the blocks for this camera, with room round the picture: they stay until it has turned or gone on a bit.
func look(cam: Camera3D) -> void:
	var at := cam.global_position
	var face := cam.global_basis.z
	if _shown > 0 and not horizon.fresh and at.distance_squared_to(_eye) < 9.0 and face.dot(_face) > 0.9985 and absf(cam.fov - _fov) < 1.5 \
			and cam.global_basis.x.dot(_side) > 0.9985:
		return
	_eye = at
	_face = face
	_side = cam.global_basis.x
	_fov = cam.fov
	_from = Vector2(at.x, at.z)
	var box := get_viewport().get_visible_rect().size
	var up := tan(deg_to_rad(cam.fov * 0.5))
	var wide := atan(up * box.x / box.y) + SPARE
	var tall := atan(up) + SPARE
	var b := cam.global_basis
	_planes.clear()
	for n: Vector3 in [b.x * cos(wide) + b.z * sin(wide), -b.x * cos(wide) + b.z * sin(wide), b.y * cos(tall) + b.z * sin(tall), -b.y * cos(tall) + b.z * sin(tall)]:
		_planes.append(Plane(n, n.dot(at) + 4.0))
	var before := _shown
	_shown = 0
	var w := mountain.size.x / 16 >> (LEVELS - 1)
	var d := mountain.size.y / 16 >> (LEVELS - 1)
	for j in d:
		for i in w:
			_choose(LEVELS - 1, i, j)
	for i in range(_shown, before):
		RenderingServer.instance_set_visible(_pool[i], false)
	for i in range(before, _shown):
		RenderingServer.instance_set_visible(_pool[i], true)
	for m in mats:
		m.set_shader_parameter("eye", _from)
	_dress()


## Gives every block on screen the shader it needs.
func _dress() -> void:
	for i in _shown:
		var b := _holds[i]
		var k := MIDDLE if b.y < 2.5 else DISTANT
		if _hole.intersects(Rect2(b.x, b.z, b.y * 16.0, b.y * 16.0)):
			k = EDGE
		if _worn[i] != k:
			_worn[i] = k
			RenderingServer.instance_geometry_set_material_override(_pool[i], mats[k].get_rid())


func _choose(level: int, i: int, j: int) -> void:
	var s := BLOCK * (1 << level)
	var x := mountain.origin.x + i * s
	var z := mountain.origin.y + j * s
	var y: Vector2 = _bounds[level][j * (mountain.size.x / 16 >> level) + i]
	for p in _planes:                    # wholly outside one side of the view?
		var n := p.normal
		if n.x * (x if n.x > 0.0 else x + s) + n.y * (y.x if n.y > 0.0 else y.y) + n.z * (z if n.z > 0.0 else z + s) > p.d:
			return
	if level < LEVELS - 1 and horizon.hides(x, z, s, y.y):
		return
	if level > 0:
		var dx := maxf(maxf(x - _from.x, _from.x - x - s), 0.0)
		var dz := maxf(maxf(z - _from.y, _from.y - z - s), 0.0)
		var r := REACH * (1 << (level - 1))
		if dx * dx + dz * dz < r * r:
			for k in 4:
				_choose(level - 1, i * 2 + (k & 1), j * 2 + (k >> 1))
			return
	var c := s / 16.0
	if _shown == _pool.size():
		var r := RenderingServer.instance_create2(_mesh.get_rid(), get_world_3d().scenario)
		RenderingServer.instance_set_custom_aabb(r, AABB(Vector3(0, -3000, 0), Vector3(16, 6000, 16)))
		RenderingServer.instance_geometry_set_cast_shadows_setting(r, RenderingServer.SHADOW_CASTING_SETTING_OFF)
		RenderingServer.instance_set_visible(r, false)
		_pool.append(r)
		_holds.append(Vector3.INF)
		_worn.append(-1)
	var here := Vector3(x, c, z)
	if _holds[_shown] != here:
		_holds[_shown] = here
		RenderingServer.instance_set_transform(_pool[_shown], Transform3D(Basis.from_scale(Vector3(c, 1.0, c)), Vector3(x, 0, z)))
	_shown += 1


## Draws only the ground in `box`.
func only(box: Rect2) -> void:
	for m in mats:
		m.set_shader_parameter("box", Vector4(box.position.x, box.position.y, box.end.x, box.end.y))


## Is this place on the mountain in one of the blocks being drawn?
func covers(x: float, z: float) -> bool:
	for i in _shown:
		var b := _holds[i]
		if x >= b.x and z >= b.z and x <= b.x + 16.0 * b.y and z <= b.z + 16.0 * b.y:
			return true
	return false


func _material(sh: Shader, maps: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	for k in maps:
		m.set_shader_parameter(k, maps[k])
	m.set_shader_parameter("m_origin", mountain.origin)
	m.set_shader_parameter("m_size", Vector2(mountain.size))
	m.set_shader_parameter("m_low", mountain.low)
	m.set_shader_parameter("woods", _woods(mountain))
	var far: Dictionary = mountain.info.far
	m.set_shader_parameter("woods_at", Vector3(far.x0 - far.cell * 0.5, far.z0 - far.cell * 0.5, far.n * far.cell))
	m.set_shader_parameter("tracks", trail.get_texture())
	m.set_shader_parameter("track_span", Trail.SPAN)
	m.set_shader_parameter("dents", _tex)
	m.set_shader_parameter("grain", _grain())
	m.set_shader_parameter("span", SPAN)
	m.set_shader_parameter("cell", CELL)
	m.set_shader_parameter("figure", figure.get_texture())
	shades.dress(m)
	return m


static var _woods_tex: ImageTexture


## How thick the forest stands, 32 m a dot: the real trees on the mountain, the painted woods beyond.
static func _woods(m: Mountain) -> ImageTexture:
	if _woods_tex == null:
		var b := FileAccess.get_file_as_bytes(Mountain.DIR + "far.bin")
		var n := int(sqrt(b.size() / 3))
		var out := PackedByteArray()
		out.resize(n * n)
		for i in n * n:
			var p := Vector2(m.info.far.x0 + (i % n) * 32.0, m.info.far.z0 + (i / n) * 32.0)
			out[i] = 0 if m.inside(p.x, p.y, 0.0) else b[i * 3 + 2]
		for i in range(0, m.firs.size(), 3):
			var k := roundi((m.firs[i + 1] - m.info.far.z0) / 32.0) * n + roundi((m.firs[i] - m.info.far.x0) / 32.0)
			out[k] = mini(out[k] + 13, 255)
		_woods_tex = ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_R8, out))
	return _woods_tex


static var _grain_tex: ImageTexture


## A tiling field of soft slopes (red, green), made once.
static func _grain() -> ImageTexture:
	if _grain_tex:
		return _grain_tex
	# the noise laid over itself one tile on, so it tiles; kept in floats, or the slopes come out in stripes
	var f := FastNoiseLite.new()
	f.seed = 5
	f.frequency = 0.036
	f.fractal_octaves = 3
	const M := 256
	var h := PackedFloat32Array()
	h.resize(M * M)
	for y in M:
		var b := smoothstep(0.0, 1.0, float(y) / M)
		for x in M:
			var a := smoothstep(0.0, 1.0, float(x) / M)
			var w := [(1.0 - a) * (1.0 - b), a * (1.0 - b), (1.0 - a) * b, a * b]
			var sum := 0.0
			for k in 4:
				sum += f.get_noise_2d(x - M * (k & 1), y - M * (k >> 1)) * w[k]
			h[y * M + x] = sum / sqrt(w[0] * w[0] + w[1] * w[1] + w[2] * w[2] + w[3] * w[3])
	var data := PackedByteArray()
	data.resize(M * M * 4)
	for y in M:
		for x in M:
			var c := h[y * M + x]
			data.encode_half((y * M + x) * 4, 0.5 + clampf((h[y * M + (x + 1) % M] - c) * 14.0, -0.5, 0.5))
			data.encode_half((y * M + x) * 4 + 2, 0.5 + clampf((h[((y + 1) % M) * M + x] - c) * 14.0, -0.5, 0.5))
	var out := Image.create_from_data(M, M, false, Image.FORMAT_RGH, data)
	out.generate_mipmaps()
	_grain_tex = ImageTexture.create_from_image(out)
	return _grain_tex


func reset() -> void:
	_wipe()
	_cell = Vector2i(1 << 30, 0)
	_feel.clear()
	_last.clear()
	_way.clear()
	_dirty = true
	if trail:
		trail.wipe()


## Depth pressed at a point (m, down is negative): for tests.
func dent_at(x: float, z: float) -> float:
	return _dents.get_pixel(posmod(floori(x / CELL), N) + 1, posmod(floori(z / CELL), N) + 1).r


func _wipe() -> void:
	_dents.fill(Color(0, 0, 0))
	_stale.fill(1)
	_dirty = true


## One physics step: move the map with the rider and press the board in. The map stays round `eye`
## (the player); others only leave their mark while they are on it.
func press(r: Rider, eye: Rider = null) -> void:
	var here := Vector2(r.pos.x, r.pos.z)
	if eye == null:
		_follow(Vector2i(floori(here.x / CELL), floori(here.y / CELL)))
	else:
		var far := maxf(absf(r.pos.x - eye.pos.x), absf(r.pos.z - eye.pos.z))
		if far > SPAN * 0.5 - 2.0:
			_last.erase(r)
			_way.erase(r)
			return
	if r.air or r.tarmac > 0.5:               # nothing to press in on a road
		if _last.has(r) and _way.has(r):
			_trench(_last[r], _last[r] + _way[r] * TIP, r, true)
		_last.erase(r)
		_way.erase(r)
		return
	var last: Vector2 = _last.get(r, here)
	if last.distance_to(here) > 3.0:
		last = here
	if last.distance_to(here) < CELL * 0.5:
		_last[r] = last
		return
	var way := (here - last).normalized()
	if not _way.has(r):
		_trench(last, last - way * TIP, r, true)
	_way[r] = way
	_trench(last, here, r)
	trail.line(r, here)
	_last[r] = here


func _follow(cell: Vector2i) -> void:
	var c := Vector2i(roundi(float(cell.x) / TILE), roundi(float(cell.y) / TILE))
	if _cell.x == 1 << 30 or absi(c.x - _cell.x) >= TILES or absi(c.y - _cell.y) >= TILES:
		_wipe()
		_cell = c
		return
	# the tiles that come in at one edge are the ones that went out at the other: fresh snow
	var step := Vector2i(signi(c.x - _cell.x), signi(c.y - _cell.y))
	while _cell.x != c.x:
		_fresh(true, posmod(_cell.x + (TILES / 2 if step.x > 0 else -TILES / 2 - 1), TILES))
		_cell.x += step.x
	while _cell.y != c.y:
		_fresh(false, posmod(_cell.y + (TILES / 2 if step.y > 0 else -TILES / 2 - 1), TILES))
		_cell.y += step.y


## A column (or a row) of tiles without a mark on it.
func _fresh(column: bool, k: int) -> void:
	var a := k * TILE + 1
	_dents.fill_rect(Rect2i(a, 0, TILE, N + 2) if column else Rect2i(0, a, N + 2, TILE), Color(0, 0, 0))
	for edge in [0 if k == TILES - 1 else -1, N + 1 if k == 0 else -1]:     # and its copy in the rim
		if edge >= 0:
			_dents.fill_rect(Rect2i(edge, 0, 1, N + 2) if column else Rect2i(0, edge, N + 2, 1), Color(0, 0, 0))
	for i in TILES:
		for q in [k - 1, k, k + 1]:
			var t := posmod(q, TILES)
			_stale[i * TILES + t if column else t * TILES + i] = 1
	_dirty = true


## The snow's cross-section behind the board at `o` metres outwards (the outside of the turn is +).
## On a run's thin layer an arc draws one clean line, cut by the edge (`tip` 0 flat .. 1 on edge);
## a flat board leaves a faint wide print. A slide planes a band as wide as the board stands across its way,
## deepest where the edge works and rising to the snow it pushes out. In deep snow (`soft` 1) it is a
## single trench with round shoulders.
static func profile(o: float, half: float, deep: float, heap: float, soft: float, slide: float, tip: float) -> float:
	var a := absf(o)
	if a >= half:
		var w := 0.10 + heap * lerpf(1.6, 1.3, soft) + 0.2 * soft
		var q := (a - half) / w
		return heap * sin(PI * pow(q, 0.7)) * (1.0 if o > 0.0 else 0.3) if q < 1.0 else 0.0
	var x := o / half
	var trench := -deep * (1.0 - pow(absf(x), 2.4 if x < 0.0 else 1.5))
	# steep on the inside of the turn, where the edge stands, a ramp on the outside
	var line := 1.0 - (-o / 0.11 if o < 0.0 else o / lerpf(0.15, 0.19, tip))
	var print_ := smoothstep(half, half - 0.05, a) * 0.32
	var lines := -deep * maxf(smoothstep(0.0, 0.85, line) * tip, print_ * (1.0 - 0.6 * tip))
	var band := -deep * 0.85 * smoothstep(-1.0, -0.72, x) * (1.0 - 0.85 * smoothstep(-0.75, 1.0, x)) * smoothstep(1.0, 0.8, x)
	return lerpf(lerpf(lines, band, slide), trench, soft)


## How the board marks the snow just now: [half its width, depth, heap, softness, slide, tip, outside, lead].
func _mark(r: Rider) -> Array:
	var out := -signf(r.side) if absf(r.side) > 0.5 else 1.0      # pushed right = turning right: outside is left
	var bite := clampf(absf(r.side) / Rider.GRIP, 0.0, 1.0)
	var across := sin(minf(absf(r.askew()), PI * 0.5))
	var slide := smoothstep(0.10, 0.55, across)
	var pace := smoothstep(2.0, 12.0, r.speed)
	var depth := r.depth()
	var soft := smoothstep(0.14, 0.4, depth)
	var deep := depth * lerpf(0.45, 0.85, clampf(r.load * 0.5, 0.0, 1.0)) * lerpf(1.0, 0.62, soft)
	var tip := smoothstep(0.08, 0.4, bite)
	deep *= lerpf(1.0 + 0.35 * tip, 1.0, soft)
	var half := lerpf(0.17, 0.25, soft) + 0.08 * bite * soft + 0.50 * across
	if r.kit != Rider.BOARD:                                 # one of a pair
		half = lerpf(0.085, 0.16, soft) + 0.06 * bite * soft + 0.55 * across
	var heap := (0.07 + 0.17 * bite + 0.12 * slide) * lerpf(0.5, 1.0, pace) * lerpf(0.30, 1.0, soft)
	if r.down > 0.0:             # a body rolling, not a board
		half = 0.55
		heap = lerpf(0.06, 0.25, soft)
		slide = 0.7
	# the board stands across its way: one end of it is further on
	return [half, deep, heap, soft, slide, tip, out, 0.6 * cos(r.askew()) / half * signf(r.askew()) * slide]


const SKIS_APART := 0.17              # m of each ski from the middle


## Presses the board in from `a` to `b`; the piece that `ends` a line narrows to nothing at `b`.
func _trench(a: Vector2, b: Vector2, r: Rider, ends := false) -> void:
	var now := _mark(r)
	var m: Array = _feel.get(r, now)
	var lead: float = m[7]
	if ends:
		now = m
	for i in 8:
		m[i] = now[i] if i == 6 else lerpf(m[i], now[i], 0.22)
	_feel[r] = m
	var lead_b: float = 0.0 if ends else m[7]
	if ends:
		lead = 0.0
	if r.kit == Rider.BOARD or r.down > 0.0:
		_stamp(a, b, m, lead, lead_b, ends)
	else:
		var apart := (b - a).normalized().orthogonal() * SKIS_APART
		_stamp(a + apart, b + apart, m, lead, lead_b, ends)
		_stamp(a - apart, b - apart, m, lead, lead_b, ends)


func _stamp(a: Vector2, b: Vector2, m: Array, lead: float, lead_b: float, ends: bool) -> void:
	var half: float = m[0]
	var deep: float = m[1]
	var heap: float = m[2]
	var soft: float = m[3]
	var slide: float = m[4]
	var tip: float = m[5]
	var out: float = m[6]
	var t := b - a
	var len := t.length()
	t /= len
	var right := Vector2(-t.y, t.x)                # x right, y = z (down the hill is -z)
	var reach := half + 0.10 + heap * 1.6 + 0.2 * soft + CELL
	var early := -CELL - absf(lead) * half                # as far back and ahead as the slanted ends go
	var late := len + absf(lead_b) * half
	var lo := Vector2(INF, INF)
	var hi := -lo
	for c: Vector2 in [a + t * early - right * reach, a + t * early + right * reach, a + t * late - right * reach, a + t * late + right * reach]:
		lo = lo.min(c)
		hi = hi.max(c)
	var j0 := floori(lo.y / CELL)
	var j1 := ceili(hi.y / CELL)
	for j in range(j0, j1):
		var z := (j + 0.5) * CELL
		var dz := z - a.y
		# along this row, only what lies under the strip
		var x0 := lo.x - a.x
		var x1 := hi.x - a.x
		if absf(right.x) > 0.01:
			var p := (-reach - dz * right.y) / right.x
			var q := (reach - dz * right.y) / right.x
			x0 = maxf(x0, minf(p, q))
			x1 = minf(x1, maxf(p, q))
		if absf(t.x) > 0.01:
			var p := (early - dz * t.y) / t.x
			var q := (late - dz * t.y) / t.x
			x0 = maxf(x0, minf(p, q))
			x1 = minf(x1, maxf(p, q))
		if x1 < x0:
			continue
		var row := posmod(j, N) + 1
		for i in range(floori((x0 + a.x) / CELL), ceili((x1 + a.x) / CELL)):
			var x := (i + 0.5) * CELL
			var dx := x - a.x
			var along := dx * t.x + dz * t.y
			var o := dx * right.x + dz * right.y
			var u := clampf(o, -half, half)
			if along - lead * u < -CELL or along - lead_b * u > len:
				continue
			o *= out
			var k_end := 1.0
			if ends:
				k_end = sqrt(maxf(1.0 - pow(maxf(along, 0.0) / len, 2.0), 0.0))
				if k_end < 0.05:
					continue
			var y := profile(o / k_end, half, deep, heap, soft, slide, tip) * k_end
			if y == 0.0:
				continue
			var col := posmod(i, N) + 1
			var old := _dents.get_pixel(col, row).r
			if y < 0.0:
				if slide > 0.1:                               # the edge chatters: fine lines along the band
					y *= 1.0 + 0.45 * slide * (1.0 - soft) * _lumps.get_noise_2d(o * 16.0, (x + z) * 0.35)
				if y >= old:
					continue
			else:
				y *= 0.75 + 0.6 * _lumps.get_noise_2d(x * 1.6, z * 1.6)      # thrown snow is lumpy
				if old < -0.03:
					y = old * 0.6 + y * 0.5                      # spills into an older trench
				if y <= old:
					continue
			var v := Color(y, 0, 0)
			_dents.set_pixel(col, row, v)
			if col == 1 or col == N or row == 1 or row == N:       # and its copy in the rim
				var c2 := N + 1 if col == 1 else (0 if col == N else col)
				var r2 := N + 1 if row == 1 else (0 if row == N else row)
				_dents.set_pixel(c2, row, v)
				_dents.set_pixel(col, r2, v)
				_dents.set_pixel(c2, r2, v)
	for j in range(floori((j0 - 1.0) / TILE), floori((j1 + 1.0) / TILE) + 1):
		for i in range(floori((lo.x / CELL - 1.0) / TILE), floori((hi.x / CELL + 2.0) / TILE) + 1):
			_stale[posmod(j, TILES) * TILES + posmod(i, TILES)] = 1
	_dirty = true


## Once per drawn frame.
func draw(at: Vector3, dt := 0.016) -> void:
	shades.follow(Vector2(at.x, at.z), ahead, dt)
	var c := Vector2(snappedf(at.x + ahead.x * NEAR_AHEAD, 2.0), snappedf(at.z + ahead.y * NEAR_AHEAD, 2.0))
	trail.draw_new(Vector2(at.x, at.z))
	_near.position = Vector3(c.x, 0, c.y)
	var rect := Vector4(c.x - NEAR.x * 0.5, c.y - NEAR.y * 0.5, NEAR.x, NEAR.y)
	for m in mats:
		m.set_shader_parameter("near", rect)
		m.set_shader_parameter("shades_at", Vector2(shades._mid))
		m.set_shader_parameter("rider", Vector2(at.x, at.z))
	var on := at + Vector3(ahead.x, 0, ahead.y) * Figure.AHEAD
	on.y = mountain.quick(on.x, on.z).y
	figure.follow(on, mats.slice(FINE, DISTANT))
	var hole := Rect2(rect.x, rect.y, rect.z, rect.w)
	if hole != _hole:
		_hole = hole
		_dress()
	if _dirty:
		_dirty = false
		var i := _stale.find(1)
		while i >= 0:
			_stale[i] = 0
			_tex.update_layer(_dents.get_region(Rect2i(i % TILES * TILE, i / TILES * TILE, TILE + 2, TILE + 2)), i)
			i = _stale.find(1, i + 1)
