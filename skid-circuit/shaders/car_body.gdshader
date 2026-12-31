shader_type spatial;
render_mode cull_disabled, specular_disabled;
// A 3D car (View3D.make_car). The model's vertex colours carry its own shading (soft ambient
// occlusion, in grey on the paint) and the colours of its details. The paint takes the car's colour,
// a pair of stripes along the car and a race number in a roundel, both laid straight down from above.
// Matt, no shine (Guillaume, 2026-12-18: "no shininess is necessary").
uniform vec4 paint : source_color = vec4(1.0);
uniform vec4 stripe_col : source_color = vec4(1.0);
uniform float painted = 0.0;  // 1: the paint; 0: the details, in their own colours
uniform vec2 stripes = vec2(0.0);  // inner and outer edge from the middle, metres
uniform vec2 number_at = vec2(0.0);  // x along the car, radius
uniform vec2 number_cell = vec2(0.0);
uniform sampler2D numbers : filter_linear_mipmap;
const vec2 GRID = vec2(6.0, 5.0);
// at night a car catches the light of the night's light map (lamps, every car's headlights and its
// own glow; Night), as the ground does, read at the car's place on the map
uniform sampler2D night_tex : filter_linear;
uniform float night_on = 0.0;
uniform vec3 night_u;  // map point (x, y, 1) -> the light map's u, v
uniform vec3 night_v;
// By day a car stands in the ground's own light (Guillaume, 2026-12-26: "the cars seem fake: color too flat and
// too vibrant, no shadow cast on them"): the circuit's sun and shade colours and its baked pictures (Bake.set_car).
// Each point reads the ground's shade where the sun's ray through it lands, so shadows drape over the body.
uniform vec2 sun_throw = vec2(0.45, 0.6);  // metres of shadow on the map per metre of height
uniform vec3 shade = vec3(0.5);  // linear
uniform vec3 sunlight = vec3(1.0);
uniform vec3 bounce = vec3(0.2);  // what the ground sends back up, linear
uniform sampler2D sun_tex : hint_default_white, filter_linear, repeat_disable;
uniform sampler2D sky_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform vec4 bake_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float baked = 0.0;
uniform sampler2D cloud_tex : repeat_enable, filter_linear_mipmap;
uniform float clouds = 0.0;
const vec3 MOON = vec3(0.15, 0.22, 0.42);  // how much of its colour the moon shows, on the screen's scale
const float NIGHT_LAMPS = 0.9;
// 1: exactly the menus' flat picture of the car (pictures.gd through car_paint.gdshader), in no light at all: the race's
// intro puts the 3D car in the flat one's place, then eases it into the circuit's light (View3D._sync_cars)
uniform float menu_look = 0.0;
const float SKY_TOP = 1.6;  // Bake.SKY_TOP
const float VIVID = 0.94;  // how much of the picked paint's saturation shows on the road
const float BRIGHT = 0.97;  // and of its brightness: no real paint gives back all the light
// the garage's pictures (tools/cars/pictures.gd): 1 = the shading in grey, 2 = the masks
uniform int picture = 0;
varying vec3 at;
varying float up;
varying vec3 world_n;
varying vec2 luv;
varying vec3 wp;

// Bright colours ease off below white instead of clipping flat, then to the renderer's scale (Bake's share()).
vec3 screen(vec3 c) {
	vec3 over = max(c - 0.6, vec3(0.0));
	c = min(c, vec3(0.6)) + over / (1.0 + over * 2.0);
	return OUTPUT_IS_SRGB ? sqrt(c) : c;  // near enough to 2.2, and pow() showed in the frame's time
}

void vertex() {
	at = VERTEX;
	up = NORMAL.y;
	world_n = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	luv = vec2(dot(vec3(wp.xz, 1.0), night_u), dot(vec3(wp.xz, 1.0), night_v));
}

void fragment() {
	vec3 col = COLOR.rgb;
	float stripe = 0.0;
	vec3 flat_col = max(col - 0.025, vec3(0.0));  // linear; the pictures came out this much darker
	vec4 num = vec4(0.0);
	if (painted > 0.5) {
		// edges one pixel soft at any distance
		float e = max(fwidth(at.z), 0.002);
		float a = abs(at.z);
		stripe = smoothstep(stripes.x - e, stripes.x + e, a) * (1.0 - smoothstep(stripes.y - e, stripes.y + e, a));
		if (stripes.x <= 0.0) { stripe = 1.0 - smoothstep(stripes.y - e, stripes.y + e, a); }
		stripe *= step(0.001, stripes.y);
		if (number_at.y > 0.0) {
			// the number reads with the nose up
			vec2 q = vec2(at.z, number_at.x - at.x) / number_at.y * 0.5 + 0.5;
			vec4 t = textureGrad(numbers, (number_cell + clamp(q, 0.0, 1.0)) / GRID, dFdx(q) / GRID, dFdy(q) / GRID);
			float inside = step(0.0, q.x) * step(q.x, 1.0) * step(0.0, q.y) * step(q.y, 1.0);
			num = vec4(pow(t.rgb, vec3(2.2)), t.a * inside * smoothstep(0.35, 0.5, up));
		}
		vec3 p = mix(paint.rgb, stripe_col.rgb, stripe);
		p = mix(p, num.rgb, num.a);
		flat_col = (menu_look > 0.0 && OUTPUT_IS_SRGB ? pow(p, vec3(2.2)) : p) * clamp(col.r * 1.15, 0.0, 1.0);
		col *= p;
	}
	if (picture == 1) {
		// the 2D paint shader (car_paint.gdshader) shows a grey of 0.7 as the plain paint colour
		float s = pow(clamp(painted > 0.5 ? COLOR.r * 1.15 : 0.0, 0.0, 1.0), 1.0 / 2.2);
		ALBEDO = vec3(0.0);
		vec3 g = painted > 0.5 ? mix(vec3(0.7 * (1.0 + (s - 1.0) / 0.6)), num.rgb * s, num.a) : COLOR.rgb;
		EMISSION = painted > 0.5 && num.a < 0.5 ? pow(max(g, vec3(0.0)), vec3(2.2)) : g;
	} else if (picture == 2) {
		ALBEDO = vec3(0.0);
		EMISSION = vec3(painted * (1.0 - num.a), stripe * painted * (1.0 - num.a), 0.0);
	} else {
		// the details' colours are stored linear, as the garage's pictures show them (taken for the screen's, glass
		// came out as a black hole); the paint's are the screen's, its baked shading with them
		vec3 c = OUTPUT_IS_SRGB && painted > 0.5 ? col * col : col;
		c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, VIVID) * BRIGHT + 0.012;  // nothing outdoors is pure black
		float low_down = mix(0.55, 1.0, smoothstep(0.15, 0.95, at.y));  // less sky reaches the sills than the roof
		vec3 n = normalize(world_n);
		float sun = 1.0;  // the moon's by night: it stands where the sun does by day
		vec3 sky = vec3(1.0);
		if (baked > 0.5) {
			vec2 uv = (wp.xz + sun_throw * wp.y - bake_rect.xy) / bake_rect.zw;
			float low = 1.0 - smoothstep(1.8, 3.0, wp.y);  // up on a bridge only the clouds reach it
			sun = mix(1.0, min(texture(sun_tex, uv).r * 1.25, 1.0), low);
			if (night_on <= 0.0) {
				vec3 s = textureLod(sky_tex, uv, 2.0).rgb;
				sky = mix(vec3(1.0), s * s * SKY_TOP, low);
			}
		}
		// as strong on a flat roof as on the road, more on what faces the sun, none on what turns away
		float facing = clamp(dot(n, vec3(-sun_throw.x, 1.0, -sun_throw.y) * 1.3) - 0.3, 0.0, 1.4);
		if (night_on > 0.0) {
			// lamps, headlights and the car's own glow from above, least on its sides, and a blue moon with the
			// trees' shadows in it (Guillaume, 2026-12-26, at night: "Don't see the car color change")
			vec3 lamps = texture(night_tex, clamp(luv, vec2(0.0), vec2(1.0))).rgb;
			lamps *= mix(0.45, 1.0, clamp(n.y, 0.0, 1.0)) * NIGHT_LAMPS;
			ALBEDO = vec3(0.0);
			EMISSION = screen(c * low_down) * (lamps + MOON * facing * sun);
			AO = 0.0;
		} else {
			if (clouds > 0.0) {
				sun *= 1.0 - clouds * smoothstep(0.5, 0.68, textureLod(cloud_tex, wp.xz / 260.0 - TIME * vec2(0.017, 0.011), 0.0).r);
			}
			vec3 amb = shade * sky * mix(bounce, vec3(1.35), 0.5 + 0.5 * n.y);
			amb *= low_down;
			sun = 0.15 + 0.85 * sun;  // a little less shade than the road takes, so the car stands out
			vec3 dim = screen(c * amb);
			EMISSION = dim;
			ALBEDO = screen(c * (amb + (1.0 - shade) * sunlight * facing * sun)) - dim;  // what the sun brings (light())
			AO = 0.0;  // the scene's own ambient light: `amb` stands in for it
		}
		if (menu_look > 0.0) {
			EMISSION = mix(EMISSION, OUTPUT_IS_SRGB ? pow(flat_col, vec3(1.0 / 2.2)) : flat_col, menu_look);
			ALBEDO *= 1.0 - menu_look;
		}
	}
	ROUGHNESS = 1.0;
}

// All of ALBEDO where the sun gets through, none in a live shadow (circuits with no bake): fragment() has done the rest.
void light() {
	DIFFUSE_LIGHT += vec3(ATTENUATION);
}
