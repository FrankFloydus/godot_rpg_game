shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform float strength : hint_range(0.0, 1.0) = 1.0;

float grain(vec2 cell) {
	return fract(sin(dot(cell, vec2(27.1, 81.7))) * 31341.259);
}

void fragment() {
	vec2 lane = UV * 2.0 - 1.0;
	float wave = sin(29.0 * lane.y - 3.8 * TIME + cos(5.1 * lane.x) * 1.55);
	float folds = sin(29.0 * lane.x + 2.4 * sin(lane.y * 11.0 + 1.9 * TIME));
	float sides = abs(lane.x) + 0.025 * sin(lane.y * 39.0) + 0.017 * wave;
	float ends = abs(lane.y);
	float filled = (1.0 - smoothstep(0.88, 1.0, sides)) *
		(1.0 - smoothstep(0.89, 1.0, ends));
	float raised = pow(clamp(0.5 + 0.5 * folds, 0.0, 1.0), 4.0);
	float specks = grain(floor(lane * vec2(40.0, 120.0)));
	float bubble = pow(max(0.0, wave), 7.0) * smoothstep(0.39, 0.85, specks);
	float tint = min(1.0, raised * 0.62 + bubble * 0.75 + 0.15 * specks);
	ALBEDO = mix(vec3(0.15, 0.041, 0.016), vec3(0.98, 0.47, 0.15), tint);
	ALPHA = filled * strength * (0.65 + 0.29 * tint);
}