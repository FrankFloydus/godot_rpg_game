shader_type spatial;
render_mode unshaded, cull_back, blend_add, depth_draw_never, shadows_disabled;

uniform vec4 rim_tint : source_color = vec4(0.22, 0.65, 0.28, 1.0);
uniform vec4 heart_tint : source_color = vec4(0.74, 0.96, 0.54, 1.0);
instance uniform float layer_energy = 0.55;
instance uniform float flow_speed = 1.0;
instance uniform vec2 camera_fade = vec2(0.0, 0.01);
instance uniform float carrier_visibility = 1.0;

varying vec3 local_point;

void vertex() {
	local_point = normalize(VERTEX);
}

void fragment() {
	vec3 n = normalize(local_point);
	float t = TIME * flow_speed;
	float facing = max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	float turbulence = sin(dot(n, vec3(13.0, 8.0, 6.0)) - t * 9.0)
		+ 0.72 * sin(dot(n, vec3(-15.0, 21.0, 5.0)) + t * 7.0)
		+ 0.32 * sin(dot(n, vec3(31.0, -22.0, 12.0)) - t * 14.0);
	float fibers = smoothstep(0.10, 1.25, turbulence);
	float breakup = pow(facing, 3.2) * mix(0.12, 0.87, fibers);
	float distance_fade = smoothstep(camera_fade.x, camera_fade.y, length(VERTEX));

	ALBEDO = mix(rim_tint.rgb, heart_tint.rgb, fibers * 0.85) * layer_energy;
	ALPHA = breakup * distance_fade * carrier_visibility;
}
