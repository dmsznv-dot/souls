shader_type canvas_item;
// Barrel distortion of what is on screen so far (the 3D frame), as a fisheye lens: the middle
// swells, the edges crowd in. Drawn under the retro filter, which then pixelates the result.
// strength: the bend (0 = none); the picture is zoomed in so the bent frame still fills it, and
// whatever would come from outside it fades to black at the rim.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength : hint_range(0.0, 1.5) = 0.55;
uniform float rim : hint_range(0.0, 0.3) = 0.08;

void fragment() {
	vec2 centred = SCREEN_UV - 0.5;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 round_space = centred * vec2(aspect, 1.0);
	float corner = dot(vec2(aspect, 1.0) * 0.5, vec2(aspect, 1.0) * 0.5);
	float r2 = dot(round_space, round_space);
	// Zoom so the frame's middle edge lands on the screen's edge.
	float edge = 0.25 * min(aspect * aspect, 1.0);
	float fill = 1.0 / (1.0 + strength * edge);
	vec2 uv = centred * (1.0 + strength * r2) * fill + 0.5;
	vec3 colour = textureLod(screen_tex, uv, 0.0).rgb;
	float inside = smoothstep(0.0, rim, uv.x) * smoothstep(0.0, rim, 1.0 - uv.x)
			* smoothstep(0.0, rim, uv.y) * smoothstep(0.0, rim, 1.0 - uv.y);
	// A darker rim, as a wide lens falls off toward its edge.
	float falloff = 1.0 - 0.35 * smoothstep(0.15, corner, r2);
	COLOR = vec4(colour * inside * falloff, 1.0);
}
