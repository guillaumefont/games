shader_type canvas_item;
// One spectator seen from above, drawn on a quad (World.Crowd, a MultiMesh: one draw for the whole
// crowd). Round shapes: shoulders, a head with hair or a cap, arms thrown up to cheer.
// Guillaume, 2026-12-07: "Put round living people in the public".
// Alive: everyone bobs and looks around a little; when a car comes near they turn their heads to
// it, jump and wave their arms. Per instance: COLOR = shirt, INSTANCE_CUSTOM = (phase, look-around
// seed, look 0..1 for skin/hair/cap, 0 standing or 1 seated in the grandstand).
// The local +x axis is the way the person faces (toward the road).

uniform vec2 cars[8];
uniform int car_n = 0;
// the tilted camera (lift.gdshader, World._update_lift): people stand up toward the horizon, those
// in the grandstand from their tier (instance colour alpha = the seat's height / 10)
uniform vec2 nadir;
uniform float cam_h = 0.0;
const float BODY = 1.6; // the height the figure (shoulders and head) is drawn at

const float HALF = 1.5; // the quad's half size, metres (Crowd.HALF)
const float SIZE = 1.35; // bigger than life, to read at race zoom on a phone

varying vec4 v_shirt;
varying vec4 v_custom;
varying vec2 v_look; // where the head turns, local, length 0..1
varying float v_hop; // 0 on the ground .. 1 top of a jump (drawn bigger: nearer the camera)
varying float v_arms; // 0 down .. 1 thrown up
varying vec2 v_shadow; // the shadow's offset, local metres

float sd_ellipse(vec2 p, vec2 r) {
	return (length(p / r) - 1.0) * min(r.x, r.y);
}

float sd_segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void vertex() {
	v_shirt = COLOR;
	v_custom = INSTANCE_CUSTOM;
	vec2 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	vec2 ax = normalize(MODEL_MATRIX[0].xy);
	vec2 ay = normalize(MODEL_MATRIX[1].xy);
	float dmin = 1e6;
	vec2 dir = vec2(1.0, 0.0);
	for (int k = 0; k < 8; k++) {
		if (k >= car_n) {
			break;
		}
		vec2 d = cars[k] - c;
		float l = length(d);
		if (l < dmin) {
			dmin = l;
			dir = d / max(l, 0.001);
		}
	}
	float ph = INSTANCE_CUSTOM.x * 6.2832;
	float seated = INSTANCE_CUSTOM.w;
	float ex = 1.0 - smoothstep(6.0, 32.0, dmin); // how close the nearest car is
	// idle: a slow look around, now and then a little cheer of their own
	float la = 0.9 * sin(TIME * 0.45 + INSTANCE_CUSTOM.y * 40.0) + 0.4 * sin(TIME * 1.3 + ph);
	vec2 idle = vec2(cos(la), sin(la)) * 0.55;
	vec2 to_car = vec2(dot(dir, ax), dot(dir, ay));
	v_look = mix(idle, to_car, ex);
	float own = smoothstep(0.82, 0.95, sin(TIME * 0.37 + ph * 3.0));
	float cheer = max(ex, own * 0.7);
	float jump = abs(sin(TIME * (6.5 + 2.0 * hash(ph)) + ph)) * cheer * (1.0 - 0.6 * seated);
	float bob = 0.06 * (0.5 + 0.5 * sin(TIME * 2.2 + ph));
	v_hop = max(jump, bob);
	v_arms = smoothstep(0.15, 0.55, cheer);
	vec2 sun = vec2(0.32, 0.42); // as the cars' shadows: down and right on the map
	v_shadow = vec2(dot(sun, ax), dot(sun, ay)) * (0.5 + v_hop * 1.6);
	v_shirt.a = 1.0;
	if (cam_h > 0.0) {
		float seat = COLOR.a * 10.0;
		vec2 to = c - nadir;
		vec2 lifted = to * ((seat + BODY) / max(cam_h - seat - BODY, 1.0));
		vec2 on_seat = to * (seat / max(cam_h - seat, 1.0));
		VERTEX += vec2(dot(lifted, ax), dot(lifted, ay));
		// the shadow stays where it falls, on the ground or the tier they sit on
		vec2 back = lifted - on_seat;
		v_shadow -= vec2(dot(back, ax), dot(back, ay));
	}
}

// The figure's outline (for the shadow): shoulders, head, raised arms.
float figure(vec2 q, vec2 hl, vec2 hr, float arms) {
	float d = sd_ellipse(q - vec2(-0.04, 0.0), vec2(0.21, 0.4));
	d = min(d, length(q - vec2(0.03, 0.0)) - 0.2);
	if (arms > 0.01) {
		d = min(d, sd_segment(q, vec2(-0.02, -0.3), hl) - 0.08);
		d = min(d, sd_segment(q, vec2(-0.02, 0.3), hr) - 0.08);
	}
	return d;
}

vec4 over(vec4 under, vec3 c, float a) {
	return vec4(mix(under.rgb, c, a), max(under.a, a));
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * HALF;
	float s = SIZE * (1.0 + 0.24 * v_hop);
	vec2 q = p / s;
	float aa = max(fwidth(q.x), 0.004) * 1.2;
	float aas = aa * s / SIZE;
	float ph = v_custom.x * 6.2832;
	float look = v_custom.z;
	// hands: at the shoulders when down, out to the sides and waving when up
	float w1 = sin(TIME * 10.0 + ph);
	float w2 = sin(TIME * 10.0 + ph + 2.1);
	vec2 hl = mix(vec2(0.0, -0.34), vec2(0.2 + 0.14 * w1, -0.5 - 0.04 * w1), v_arms);
	vec2 hr = mix(vec2(0.0, 0.34), vec2(0.2 + 0.14 * w2, 0.5 + 0.04 * w2), v_arms);

	vec4 col = vec4(0.0);
	// the shadow on the ground, further away the higher they jump
	float fs = figure((p - v_shadow) / SIZE, hl, hr, v_arms);
	col.a = (1.0 - smoothstep(-aas, aas, fs)) * 0.24;

	vec3 shirt = v_shirt.rgb;
	vec3 skins[5] = vec3[](vec3(0.98, 0.82, 0.68), vec3(0.93, 0.72, 0.55), vec3(0.78, 0.55, 0.38), vec3(0.58, 0.39, 0.25), vec3(0.4, 0.26, 0.17));
	vec3 hairs[6] = vec3[](vec3(0.13, 0.1, 0.09), vec3(0.3, 0.19, 0.11), vec3(0.52, 0.34, 0.18), vec3(0.93, 0.78, 0.42), vec3(0.75, 0.33, 0.14), vec3(0.78, 0.78, 0.76));
	vec3 caps[4] = vec3[](vec3(0.92, 0.24, 0.2), vec3(0.15, 0.4, 0.85), vec3(0.98, 0.98, 0.95), vec3(0.99, 0.76, 0.12));
	vec3 skin = skins[int(look * 5.0) % 5];
	vec3 hair = hairs[int(look * 37.0) % 6];
	bool cap = fract(look * 13.0) < 0.22;

	// arms (sleeves) under the shoulders, hands at their ends
	if (v_arms > 0.01) {
		float al = sd_segment(q, vec2(-0.02, -0.3), hl) - 0.075;
		float ar = sd_segment(q, vec2(-0.02, 0.3), hr) - 0.075;
		float arm = min(al, ar);
		col = over(col, shirt * 0.82, 1.0 - smoothstep(-aa, aa, arm));
		float hand = min(length(q - hl), length(q - hr)) - 0.085;
		col = over(col, skin * 0.9, 1.0 - smoothstep(-aa, aa, hand));
	}
	// shoulders: the shirt, a darker rim so they stand out on any ground
	float sh = sd_ellipse(q - vec2(-0.04, 0.0), vec2(0.21, 0.4));
	vec3 sc = mix(shirt * 0.62, shirt, smoothstep(-0.07, -0.035, sh));
	col = over(col, sc, 1.0 - smoothstep(-aa, aa, sh));
	// the head turns toward what they watch
	vec2 hc = vec2(0.03, 0.0) + v_look * 0.07;
	float hd = length(q - hc) - 0.19;
	col = over(col, mix(skin * 0.7, skin, smoothstep(-0.05, -0.025, hd)), 1.0 - smoothstep(-aa, aa, hd));
	vec2 fwd = normalize(vec2(1.0, 0.0) + v_look * 0.6);
	if (cap) {
		vec3 cc = caps[int(look * 71.0) % 4];
		float brim = sd_ellipse(q - hc - fwd * 0.16, vec2(0.12, 0.12));
		col = over(col, cc * 0.85, 1.0 - smoothstep(-aa, aa, max(brim, -(length(q - hc) - 0.15))));
		float top = length(q - hc + fwd * 0.02) - 0.165;
		col = over(col, cc, 1.0 - smoothstep(-aa, aa, top));
	} else {
		// hair covers the back and top of the head; the face shows at the front
		float hr2 = length(q - hc + fwd * 0.055) - 0.165;
		col = over(col, hair, (1.0 - smoothstep(-aa, aa, hr2)) * (1.0 - smoothstep(-aa, aa, hd + 0.01)));
	}
	COLOR = col;
}
