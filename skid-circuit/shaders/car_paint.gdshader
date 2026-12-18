shader_type canvas_item;
// Tints a car sprite (tools/cars/draw_cars.py): the paint is drawn in grey; where `mask` is white
// the colour becomes `paint`, keeping the drawing's shading. The grey's usual brightness (`ref`)
// gives the paint colour exactly, and the shading is softened (`depth`) so the car keeps its bright,
// saturated paint on the track (Guillaume, 2026-12-07: cars were "too dark", the colour lost).
// Lighter than `ref` lifts toward white like a clear coat; bright highlights stay white.
// Vertex colour (modulate) multiplies the result, so a black modulate draws the car's shadow and a
// faint white one its ghost.
uniform sampler2D mask : filter_linear_mipmap;
uniform vec4 paint : source_color = vec4(1.0, 0.48, 0.1, 1.0);
uniform float ref = 0.70; // the grey paint's usual brightness in the drawing
uniform float depth = 0.6; // how much of the drawing's shading is kept (1 = all of it)
// baked ambient occlusion (Garage.ao), as on the 3D race cars (Guillaume, 2026-12-18): 0 = off
uniform sampler2D ao_tex : filter_linear, hint_default_white;
uniform float ao_k = 0.0;

// The vertex colour alone: in fragment(), COLOR already holds texture x vertex colour, and using it
// as the modulate multiplied the car by its own grey a second time (the dark cars of 2026-12-07).
varying vec4 vc;

void vertex() {
	vc = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float m = texture(mask, UV).r;
	float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	float s = mix(1.0, lum / ref, depth);
	vec3 base = paint.rgb * clamp(s, 0.0, 1.0);
	// lighter than the reference: lift toward white (sheen), not past the paint's own hue
	base = mix(base, vec3(1.0), clamp((s - 1.0) * 0.8, 0.0, 0.35));
	float hl = clamp((lum - 0.85) / 0.15, 0.0, 1.0);
	vec3 painted = mix(base, vec3(1.0), hl);
	vec3 col = mix(c.rgb, painted, m);
	// the paint only, not the glass; shade toward a deeper, richer paint, not toward grey
	// (Guillaume, 2026-12-18: "un tout petit peu grisâtre")
	float occ = (1.0 - smoothstep(0.3, 0.9, texture(ao_tex, UV).r)) * ao_k * m;
	vec3 rich = col * col / max(max(col.r, max(col.g, col.b)), 0.01);
	col = mix(col, rich, clamp(occ * 0.9, 0.0, 1.0)) * (1.0 - 0.3 * occ);
	COLOR = vec4(col, c.a) * vc;
}
