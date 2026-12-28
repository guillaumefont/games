// One step of the marbling: the picture of the colour in the bowl is dragged along the finger's strokes.
// The flow keeps its volume (what the finger pushes comes round its sides), so streaks stretch, fold and
// get finer; at the size of a dot they blend by themselves.
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D prev : repeat_disable, filter_linear;
uniform vec4 strokes[8];    // where the finger was, and how far it went (the bowl is -1 to 1)
uniform int stroke_count = 0;
uniform vec4 drops[4];      // where colour lands, how wide, and a number that shapes its edge
uniform int drop_count = 0;
uniform float wipe = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float inside = 1.0 - smoothstep(0.8, 1.0, length(p));
	for (int i = stroke_count - 1; i >= 0; i--) {
		vec2 r = p - strokes[i].xy, v = strokes[i].zw;
		float e = exp(-dot(r, r) / 0.075), s = v.x * r.y - v.y * r.x;
		p -= (v + s * vec2(-r.y, r.x) * 2.0 / 0.075) * e * inside;
	}
	float k = mix(texture(prev, p * 0.5 + 0.5).r, 0.0, wipe);
	vec2 q = UV * 2.0 - 1.0;
	for (int i = 0; i < drop_count; i++) {
		vec2 r = q - drops[i].xy;
		float a = atan(r.y, r.x) , edge = drops[i].z * (1.0 + 0.09 * sin(a * 3.0 + drops[i].w));
		k = max(k, 1.0 - smoothstep(edge - 0.02, edge + 0.02, length(r)));
	}
	COLOR = vec4(vec3(k), 1.0);
}
