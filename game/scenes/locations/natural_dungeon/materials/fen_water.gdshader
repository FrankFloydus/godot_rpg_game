shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 point = world_position.xz;
	float drift = sin(dot(point, vec2(0.34, 0.45)) - TIME * 0.33);
	vec2 bend = sin(vec2(dot(point, vec2(0.16, 0.19)), dot(point, vec2(-0.15, 0.22))) + drift * 0.66);
	float phase_a = dot(point, vec2(2.40, 1.15)) + TIME * 0.36 + bend.x * 2.4;
	float phase_b = dot(point, vec2(-1.1, 3.65)) - TIME * 0.27 + bend.y * 1.9;
	float phase_c = dot(point, vec2(4.1, -3.2)) + TIME * 0.46 + bend.x * 1.5 + bend.y;
	float ripple = sin(phase_a) * 0.5 + sin(phase_b) * 0.32 + sin(phase_c) * 0.18;
	float detail = mix(0.24, 1.0, exp(-length(VERTEX) * 0.044));
	vec2 slope = vec2(cos(phase_a) * 0.034 + cos(phase_c) * 0.012,
		cos(phase_b) * 0.036 - cos(phase_c) * 0.010) * detail;
	vec3 rippled_normal = normalize(vec3(slope.x, 1.0, slope.y));
	vec3 world_view = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float sky = pow(1.0 - clamp(abs(dot(world_view, rippled_normal)), 0.0, 1.0), 3.0);
	NORMAL = (VIEW_MATRIX * vec4(rippled_normal, 0.0)).xyz;
	ALBEDO = mix(vec3(0.060, 0.078, 0.043), vec3(0.147, 0.177, 0.173), sky);
	ROUGHNESS = 0.32 + ripple * 0.038;
	SPECULAR = 0.27;
	ALPHA = mix(0.37, 0.81, sky) + drift * 0.025;
}
