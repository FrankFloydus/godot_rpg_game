shader_type spatial;
render_mode skip_vertex_transform, unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

uniform sampler3D density_field : filter_linear, repeat_enable;
uniform sampler2D opaque_depth : hint_depth_texture, filter_nearest, repeat_disable;

instance uniform float coverage : hint_range(0.0, 1.5) = 1.0;
instance uniform float smoke_intensity : hint_range(0.0, 2.0) = 1.0;
instance uniform float smoke_pulse : hint_range(0.0, 1.0) = 0.0;
instance uniform float smoke_motion_speed : hint_range(0.0, 4.0) = 1.65;
instance uniform float smoke_extent : hint_range(0.0, 1.5) = 1.0;
instance uniform vec4 smoke_tint : source_color = vec4(0.32, 0.72, 0.43, 1.0);

varying flat vec3 puff_center;
varying flat vec3 puff_inverse_x;
varying flat vec3 puff_inverse_y;
varying flat vec3 puff_inverse_z;
varying flat float puff_phase;
varying flat float puff_seed;
varying flat float puff_fringe;
varying vec3 proxy_view;

void vertex() {
	puff_center = MODELVIEW_MATRIX[3].xyz;
	puff_phase = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	puff_seed = INSTANCE_CUSTOM.z;
	puff_fringe = INSTANCE_CUSTOM.w;
	float size = length(MODELVIEW_MATRIX[0].xyz) * INSTANCE_CUSTOM.x;
	size *= mix(0.75, mix(1.20, 1.34, puff_fringe), smoothstep(0.0, 0.88, puff_phase));
	float radius = clamp(size * 1.02, 0.001, 0.37);
	vec3 radii = max(vec3(radius, size * 0.91, radius), vec3(0.001));
	// The puff axes stay upright as the beam retargets or the camera turns.
	vec3 axis_x = VIEW_MATRIX[0].xyz;
	vec3 axis_y = VIEW_MATRIX[1].xyz;
	vec3 axis_z = VIEW_MATRIX[2].xyz;
	puff_inverse_x = axis_x / radii.x;
	puff_inverse_y = axis_y / radii.y;
	puff_inverse_z = axis_z / radii.z;

	// Enclose the projected volume from the front so depth clipping never cuts the puffs into planes.
	vec3 x_support = axis_x * radii.x;
	vec3 y_support = axis_y * radii.y;
	vec3 z_support = axis_z * radii.z;
	vec3 bounds = sqrt(x_support * x_support + y_support * y_support + z_support * z_support);
	float front = max(0.07, -puff_center.z - bounds.z);
	float back = max(front, -puff_center.z + bounds.z);
	vec2 minimum = puff_center.xy - bounds.xy;
	vec2 maximum = puff_center.xy + bounds.xy;
	minimum = min(minimum, minimum * (front / back));
	maximum = max(maximum, maximum * (front / back));
	VERTEX = vec3(mix(minimum, maximum, VERTEX.xy + vec2(0.5)), -front);
	proxy_view = VERTEX;
}

vec3 to_puff(vec3 view_delta) {
	return vec3(dot(view_delta, puff_inverse_x), dot(view_delta, puff_inverse_y), dot(view_delta, puff_inverse_z));
}

float density_at(vec3 position, vec3 phase, float extent) {
	float radius = length(position);
	float support = 1.0 - smoothstep(0.34, 0.99, radius);
	// Sample relative to this puff's moving center and age.
	vec3 sample_position = position * 0.31 + phase;
	float body = texture(density_field, sample_position).r;
	float break_up = texture(density_field, sample_position * 3.30 + vec3(0.35, 0.12, 0.73)).r;
	float lower_edge = mix(0.23, 0.34, puff_fringe);
	float body_with_detail = body + (break_up - 0.50) * mix(0.35, 0.54, puff_fringe);
	float contours = smoothstep(lower_edge, 0.74, body_with_detail);
	float outer_field = smoothstep(0.39, 0.94, radius);
	float extent_weight = mix(outer_field * 0.53, mix(0.76, 1.0, outer_field), puff_fringe);
	return support * contours * mix(1.0, extent, extent_weight);
}

void fragment() {
	vec3 ray = normalize(proxy_view);
	vec3 scaled_ray = to_puff(ray);
	vec3 scaled_origin = to_puff(-puff_center);
	float quadratic = dot(scaled_ray, scaled_ray);
	float half_b = dot(scaled_ray, scaled_origin);
	float determinant = half_b * half_b - quadratic * (dot(scaled_origin, scaled_origin) - 1.0);
	if (determinant <= 0.0 || coverage <= 0.001) {
		discard;
	}
	float root_d = sqrt(determinant);
	float entry_depth = max((-half_b - root_d) / quadratic, 0.06);
	float exit_depth = (-half_b + root_d) / quadratic;
	float depth = textureLod(opaque_depth, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2.0 - 1.0;
#endif
	vec4 scene_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float scene_depth = length(scene_view.xyz / max(abs(scene_view.w), 0.00001));
	exit_depth = min(exit_depth, scene_depth);
	if (exit_depth <= entry_depth) {
		discard;
	}
	float life = smoothstep(0.0, 0.16, puff_phase) * (1.0 - smoothstep(0.60, 1.0, puff_phase));
	float lens_fade = smoothstep(0.24, 0.65, entry_depth);
	float exposed = smoothstep(0.0, 0.065, scene_depth - entry_depth);
	float step_m = (exit_depth - entry_depth) / 7.0;
	vec3 phase = fract(vec3(0.3183, 0.6718, 0.2173) * puff_seed);
	phase.y -= puff_phase * smoke_motion_speed * 0.035;
	float transmittance = 1.0;
	float scatter = 0.0;
	vec3 light_offset = vec3(-0.10, 0.20, -0.08);
	float extinction = mix(12.5, 5.75, puff_fringe);
	for (int index = 0; index < 7; index++) {
		float sample_m = entry_depth + (float(index) + 0.5) * step_m;
		vec3 position = scaled_origin + scaled_ray * sample_m;
		float density = density_at(position, phase, smoke_extent);
		float opacity = 1.0 - exp(-density * step_m * coverage * life * extinction);
		float shaded = density_at(position + light_offset, phase, smoke_extent);
		float light = clamp(0.08 + max(density - shaded, 0.0) * 2.15, 0.08, 1.0);
		scatter += light * opacity * transmittance;
		transmittance *= 1.0 - opacity;
	}
	float alpha = 1.0 - transmittance;
	if (alpha < 0.002) {
		discard;
	}
	float lit = scatter / alpha;
	ALBEDO = mix(smoke_tint.rgb * 0.073, smoke_tint.rgb * 0.55, lit);
	EMISSION = smoke_tint.rgb * lit * lit * smoke_intensity * (0.68 + smoke_pulse * 0.07);
	ALPHA = alpha * lens_fade * exposed * smoke_tint.a;
}
