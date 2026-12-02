shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform vec4 spark_tint : source_color = vec4(0.67, 1.0, 0.49, 1.0);
instance uniform vec2 camera_fade = vec2(0.0, 0.01);
instance uniform float particle_energy = 1.0;
varying float side_view;

void vertex() {
	// ParticleProcessMaterial aligns model Y with the particle velocity.
	// Project it onto a camera-facing plane instead of using a fixed billboard up.
	vec3 velocity_axis = normalize(MODELVIEW_MATRIX[1].xyz);
	vec3 toward_camera = normalize(-MODELVIEW_MATRIX[3].xyz);
	vec3 projected = velocity_axis - toward_camera * dot(velocity_axis, toward_camera);
	float projection_length = length(projected);
	side_view = projection_length;
	vec3 fallback = abs(toward_camera.y) > 0.96 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 up = projection_length > 0.02 ? projected / projection_length : fallback;
	vec3 right = normalize(cross(up, toward_camera));

	VERTEX.y *= mix(0.27, 1.0, projection_length);
	MODELVIEW_MATRIX[0] = vec4(right * length(MODELVIEW_MATRIX[0].xyz), 0.0);
	MODELVIEW_MATRIX[1] = vec4(up * length(MODELVIEW_MATRIX[1].xyz), 0.0);
	MODELVIEW_MATRIX[2] = vec4(toward_camera, 0.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float head = p.y + 0.32;
	float tail = exp(-head * head * (head > 0.0 ? 1.65 : 9.0));
	float halo = exp(-12.0 * p.x * p.x) * tail;
	float spark = exp(-44.0 * p.x * p.x - 19.0 * head * head);
	float border = smoothstep(0.0, 0.27, 1.0 - max(abs(p.x), abs(p.y)));
	vec3 color = mix(COLOR.rgb, spark_tint.rgb, 0.63 + 0.37 * spark);

	ALBEDO = color * (0.42 + 0.36 * halo + 0.8 * spark);
	ALPHA = COLOR.a * particle_energy * smoothstep(camera_fade.x, camera_fade.y, length(VERTEX))
		* border * mix(0.30, 1.0, side_view) * min(1.0, halo * 0.60 + spark * 0.48);
}
