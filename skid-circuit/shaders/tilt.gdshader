// Tilted camera (Guillaume, 2026-12-16: "can't see the shape of the upcoming curve"): the
// top-down picture of the world is re-projected as if the camera were tipped forward. Near the
// bottom the ground is magnified, toward the top it recedes, so more road ahead fits on screen
// without the car getting smaller. Inverse depth is linear down the screen for a flat ground.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
// depth of the bottom row over depth of the top row (1 = no tilt; smaller = steeper)
uniform float near_ratio = 0.6;

void fragment() {
	vec2 uv = SCREEN_UV;
	float r = near_ratio;
	float z = 1.0 / mix(1.0, 1.0 / r, uv.y);
	vec2 src = vec2(0.5 + (uv.x - 0.5) * z, 1.0 - (z - r) / (1.0 - r));
	COLOR = textureLod(screen_tex, src, 0.0);
}
