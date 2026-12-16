// 2.5D for the tilted camera (Guillaume, 2026-12-16: the tilted view looked off with everything
// drawn flat). A vertex's UV.y is its height above the ground in metres. With the tilt on, the
// world is a perspective picture taken from a camera `cam_h` metres above `nadir` (see
// World.update_lift), so a point h metres up is drawn where the ground point
// nadir + (p - nadir) * cam_h / (cam_h - h) is: walls, trees and stands rise toward the horizon.
// cam_h = 0 (the straight-down cameras) leaves everything flat, as before.
shader_type canvas_item;

uniform vec2 nadir;
uniform float cam_h = 0.0;

void vertex() {
	float h = UV.y;
	if (cam_h > 0.0 && h > 0.0) {
		vec2 w = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
		vec2 d = (w - nadir) * (h / max(cam_h - h, 1.0));
		VERTEX += (inverse(MODEL_MATRIX) * vec4(d, 0.0, 0.0)).xy;
	}
}
