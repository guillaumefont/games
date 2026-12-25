shader_type canvas_item;
render_mode unshaded;
// A dirt road from above, grass to grass (World._dirt_road). UV: metres across from the middle, metres along.
// COLOR: the ruts' middle (over the half width), and which way "across" points on the map.
uniform sampler2D dirt_tex : repeat_enable, filter_linear_mipmap;  // tools/ground/dirt.py
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform float half_w = 9.0;
uniform vec3 road : source_color;
uniform vec3 earth : source_color;
uniform vec3 grass : source_color;
uniform vec3 stone : source_color;
uniform float green = 1.0;  // how much grass grows on the road
uniform vec2 throw = vec2(0.6, 0.8);  // which way shadows fall on the map
varying vec2 map;
varying vec4 along;  // what only changes along the road: the ruts' wear, the left and right pairs, the grass strip

const float GAUGE = 0.95;  // from the middle of a pair of ruts to each of them
const float RUT = 0.42;  // and how wide one is

void vertex() {
	map = VERTEX;
	along = vec4(textureLod(clouds, vec2(0.1, UV.y / 64.0), 0.0).r, textureLod(clouds, vec2(0.45, UV.y / 64.0), 0.0).r,
			textureLod(clouds, vec2(0.75, UV.y / 64.0), 0.0).r, textureLod(clouds, vec2(0.2, UV.y / 64.0), 0.0).r);
}

// a pair of ruts round `x` = 0: how deep (x), and how the ground leans across it (y)
vec2 ruts(float x, float w) {
	float side = sign(x);
	float d = (abs(x) - GAUGE) / w;
	float dip = exp(-d * d * d * d);
	float lip = exp(-(abs(d) - 1.75) * (abs(d) - 1.75) * 5.0);  // the earth pushed out of it
	float lean = 4.0 * d * d * d * dip - 0.35 * 10.0 * (abs(d) - 1.75) * sign(d) * lip;
	return vec2(dip - 0.35 * lip, lean * side);
}

void fragment() {
	float off = UV.x;
	vec2 across = COLOR.gb * 2.0 - 1.0;
	// noise on the map, and noise drawn out along the road (its lengths divide World.DIRT_LOOP)
	float big = texture(clouds, map / 41.0).r;
	float mid = texture(clouds, map / 13.0 + 0.3).r;
	float small = texture(clouds, map / 4.3).r;
	float drawn = texture(clouds, vec2(UV.x / 7.0, UV.y / 64.0)).r;
	float streaks = texture(clouds, vec2(UV.x / 2.6 + 0.4, UV.y / 32.0)).r;
	vec3 near = texture(dirt_tex, map / 16.0).rgb;
	vec2 lean = (near.rg * 255.0 - 128.0) / 127.0;

	// the ruts: the main pair, and two fainter ones that come and go
	float x = off - (COLOR.r * 2.0 - 1.0) * half_w + (drawn - 0.5) * 0.9;
	float worn = smoothstep(0.2, 0.6, along.x + small * 0.2);
	vec2 r = ruts(x, RUT * (0.85 + 0.3 * mid)) * mix(0.7, 1.0, worn);
	r += ruts(x - 3.3 - (big - 0.5) * 3.0, 0.3) * 0.6 * smoothstep(0.45, 0.62, along.y);
	r += ruts(x + 3.1 + (mid - 0.5) * 2.0, 0.3) * 0.6 * smoothstep(0.45, 0.62, along.z);
	float rut = clamp(r.x, 0.0, 1.0);

	// driven ground is packed and smooth; away from it lies what the wheels threw there
	float driven = exp(-x * x / 22.0);
	float rim = abs(off) - half_w;  // metres past the road's edge
	float loose = clamp((1.0 - driven) * 0.75 + smoothstep(-3.0, 0.5, rim) * 0.6 + (mid - 0.5) * 1.6, 0.0, 1.0) * (1.0 - rut);

	vec3 c = road * (1.0 + (streaks - 0.5) * 0.35);
	c = mix(c, road * 1.2, driven * smoothstep(0.2, 0.55, mid));  // dusty where it is packed
	c = mix(c, mix(road, earth, 0.5) * 0.95, smoothstep(0.52, 0.72, big) * 0.55);  // damper, darker patches
	c = mix(c, mix(road, earth, 0.62) * 0.92, rut * 0.9);
	// the edge: a bank of dark loose earth, ragged on both sides
	float fray = (mid - 0.5) * 2.0 + (small - 0.5) * 0.9;
	float bank = smoothstep(-0.9, 0.5, rim + fray * 0.8);
	c = mix(c, earth, bank * 0.8);

	// stones: more of them where it is loose
	float s = near.b * smoothstep(0.35, 0.75, loose + (small - 0.5) * 0.5);
	c = mix(c, mix(stone, road, 0.5) * (0.6 + 0.5 * near.b), smoothstep(0.1, 0.5, s) * 0.85);

	// lit in relief: what leans to the sun is lighter, what leans away darker
	float lit = dot(lean, throw) * mix(0.16, 0.5, max(loose, bank * 0.8)) - r.y * dot(across, throw) * 0.13;
	c *= clamp(1.0 + lit, 0.55, 1.4);

	// grass: broken strips of it between the ruts and a few tufts on the sides, then all of it past the ragged edge
	float strip = exp(-x * x * x * x * 9.0) * smoothstep(0.42, 0.62, along.w + (small - 0.5) * 0.3);
	float sides = smoothstep(-3.2, 0.4, rim) * smoothstep(0.5, 0.8, big);
	float tuft = small + (near.r - 0.5) * 0.5;
	float grows = green * smoothstep(0.0, 0.07, tuft - 1.05 + strip * 0.62 + sides * 0.38) * (1.0 - smoothstep(0.35, 0.6, rut));
	float past = smoothstep(-0.12, 0.12, rim - 1.5 + fray);
	vec3 g = grass * (0.86 + 0.3 * small);
	c = mix(c, g, grows * 0.9);
	// the grass hangs a little dark over the earth where it starts
	c *= 1.0 - 0.28 * smoothstep(-0.55, 0.0, rim - 1.5 + fray) * (1.0 - past);
	COLOR = vec4(c, 1.0 - past);
}
