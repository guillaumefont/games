shader_type canvas_item;
// Tints a car picture (tools/cars/pictures.gd): the paint is drawn in grey; where `mask` is red
// (green too: a stripe, in `stripe_col`) the colour becomes `paint`, keeping the drawing's shading. The grey's usual brightness (`ref`)
// gives the paint colour exactly, and the shading is softened (`depth`) so the car keeps its bright,
// saturated paint on the track (Guillaume, 2026-12-07: cars were "too dark", the colour lost).
// Lighter than `ref` lifts toward white like a clear coat; bright highlights stay white.
// Vertex colour (modulate) multiplies the result: a faint white one draws the car's ghost. A black one draws its
// shadow, from CarShadow's picture as TEXTURE.
uniform sampler2D mask : filter_linear_mipmap;
uniform vec4 paint : source_color = vec4(1.0, 0.48, 0.1, 1.0);
uniform vec4 stripe_col : source_color = vec4(1.0);
uniform float ref = 0.70; // the grey paint's usual brightness in the drawing
uniform float depth = 0.6; // how much of the drawing's shading is kept (1 = all of it)
uniform float drop = 1.0; // how much of its shadow is left (the race's intro takes it away before the car: Intro.update)
uniform float home = 0.0; // the car's angle: 1 the main menu's, 0 the garage's
uniform vec3 shadow_ink : source_color = vec3(0.0);

// The vertex colour alone: in fragment(), COLOR already holds texture x vertex colour, and using it
// as the modulate multiplied the car by its own grey a second time (the dark cars of 2026-12-07).
varying vec4 vc;

void vertex() {
	vc = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (vc.r + vc.g + vc.b <= 0.0) {
		// what is left of the lamp's light, times what is left of the sky's
		float lit = (1.0 - 0.46 * mix(c.g, c.r, home)) * (1.0 - 0.42 * c.b * sqrt(c.b));
		// a grain too fine to see, or so soft a fade shows its steps
		float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
		COLOR = vec4(shadow_ink, clamp((1.0 - lit) * vc.a * drop + grain / 255.0 * step(0.004, 1.0 - lit), 0.0, 1.0));
	} else {
		vec2 k = texture(mask, UV).rg;
		float m = k.r;
		vec3 body = mix(paint.rgb, stripe_col.rgb, k.g / max(m, 0.01));
		float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
		float s = mix(1.0, lum / ref, depth);
		vec3 base = body * clamp(s, 0.0, 1.0);
		// lighter than the reference: lift toward white (sheen), not past the paint's own hue
		base = mix(base, vec3(1.0), clamp((s - 1.0) * 0.8, 0.0, 0.35));
		float hl = clamp((lum - 0.85) / 0.15, 0.0, 1.0);
		vec3 painted = mix(base, vec3(1.0), hl);
		vec3 col = mix(c.rgb, painted, m);
		COLOR = vec4(col, c.a) * vc;
	}
}
