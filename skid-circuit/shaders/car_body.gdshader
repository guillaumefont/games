shader_type spatial;
render_mode diffuse_lambert, cull_disabled;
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
// by day the sun and the white ambient leave the paint at about 80% of its picked colour: a share
// of its own colour shines, most where the sun hits it (Guillaume, 2026-12-17: "quite dull")
uniform float day_lift = 0.8;
uniform vec3 sun_dir = vec3(-0.36, 0.8, -0.48);  // toward the sun (View3D.SUN)
// where the circuit has a mood of its own (Bake.set_car) a car darkens in the ground's baked shade and
// under the clouds, as they do (Bake.CLOUD); up on a bridge only the clouds reach it
uniform sampler2D sun_tex : filter_linear, repeat_disable;
uniform vec4 bake_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform sampler2D cloud_tex : repeat_enable, filter_linear_mipmap;
uniform float clouds = 0.0;
uniform vec3 shade_tint = vec3(1.0);  // linear
uniform float shaded = 0.0;
// the garage's pictures (tools/cars/pictures.gd): 1 = the shading in grey, 2 = the masks
uniform int picture = 0;
varying vec3 at;
varying float up;
varying vec3 world_n;
varying vec2 luv;
varying vec3 wp;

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
		col *= mix(p, num.rgb, num.a);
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
		if (shaded > 0.0) {
			float sun = mix(clamp(texture(sun_tex, (wp.xz - bake_rect.xy) / bake_rect.zw).r * 1.25, 0.0, 1.0), 1.0, smoothstep(1.6, 3.0, wp.y));
			sun *= 1.0 - clouds * smoothstep(0.5, 0.68, textureLod(cloud_tex, wp.xz / 260.0 - TIME * vec2(0.017, 0.011), 0.0).r);
			vec3 left = mix(vec3(1.0), shade_tint, (1.0 - sun) * shaded);
			col *= OUTPUT_IS_SRGB ? pow(left, vec3(1.0 / 2.2)) : left;
		}
		ALBEDO = col;
		EMISSION = night_on > 0.0
			? col * texture(night_tex, clamp(luv, vec2(0.0), vec2(1.0))).rgb * night_on
			: col * day_lift * mix(0.3, 1.0, clamp(dot(normalize(world_n), normalize(sun_dir)), 0.0, 1.0));
	}
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
