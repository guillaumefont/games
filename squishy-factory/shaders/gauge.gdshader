shader_type canvas_item;
// A rounded bar, filled up to `value`, with a zone to aim at.
uniform vec2 size = vec2(100.0, 30.0);
uniform float radius = 15.0;
uniform float value = 0.0;
uniform vec4 back : source_color = vec4(1.0);
uniform vec4 fill : source_color = vec4(1.0);
uniform vec4 aim_color : source_color = vec4(1.0, 0.77, 0.0, 1.0);
uniform vec2 aim = vec2(0.0);
uniform vec2 best = vec2(0.0);   // and in its middle, a perfect score
void fragment() {
	vec2 p = UV * size, q = abs(p - size * 0.5) - size * 0.5 + radius;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius, w = fwidth(p.x);
	vec4 c = UV.x < value ? fill : back;
	if (UV.x > aim.x && UV.x < aim.y) c.rgb = mix(aim_color.rgb, c.rgb, UV.x < value ? 0.45 : 0.0);
	if (UV.x > best.x && UV.x < best.y) c.rgb = vec3(0.12, 0.72, 0.36);
	COLOR = vec4(c.rgb, c.a * smoothstep(w, -w, d + w * 0.5));
}
