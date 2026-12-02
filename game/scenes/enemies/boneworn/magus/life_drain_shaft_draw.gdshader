shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, skip_vertex_transform;

instance uniform float core_width = 0.05;
instance uniform float halo_width = 0.17;
instance uniform float core_intensity = 1.65;
instance uniform float halo_intensity = 0.55;
instance uniform vec4 energy_tint : source_color = vec4(0.28, 0.52, 0.15, 1.0);
instance uniform vec4 filament_tint : source_color = vec4(0.75, 0.90, 0.49, 1.0);
instance uniform float flow_speed = 1.0;
instance uniform vec2 camera_fade = vec2(0.65, 1.80);
instance uniform float carrier_visibility = 1.0;

const float POSITION_COUNT = 64.0;

varying vec2 particle_uv;
varying float distance_along;
varying flat float shaft_span;
varying flat float layer;
varying flat float coverage;

void vertex() {
	particle_uv = UV * 2.0 - 1.0;
	shaft_span = INSTANCE_CUSTOM.y;
	layer = INSTANCE_CUSTOM.z;
	float along = INSTANCE_CUSTOM.x;
	float interval = shaft_span / POSITION_COUNT;
	float axial_extent = interval * 1.12;
	distance_along = along + particle_uv.x * axial_extent;
	bool core = layer < 0.5;
	float width = max(core ? core_width : halo_width, 0.0);
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	vec3 axis = normalize(-MODELVIEW_MATRIX[2].xyz);
	float eye_distance = length(center);
	vec3 to_eye = eye_distance > 0.001 ? -center / eye_distance : vec3(0.0, 0.0, 1.0);
	vec3 projected_axis = axis - to_eye * dot(axis, to_eye);
	float side = min(length(projected_axis), 1.0);
	// A rounded particle cap stays visible when its axis projects to a point.
	vec3 reference_axis = abs(to_eye.x) < 0.90 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 fallback_axis = reference_axis - to_eye * dot(reference_axis, to_eye);
	vec3 major_axis = side > 0.0001 ? projected_axis / side : normalize(fallback_axis);
	vec3 minor_axis = normalize(cross(to_eye, major_axis));

	float flow = TIME * flow_speed;
	float s = distance_along;
	float window = smoothstep(0.01, 0.42, s) * smoothstep(0.06, 0.74, shaft_span - s);
	float drift = s * (1.30 + layer * 0.23) - flow * (1.12 + layer * 0.17) + layer * 2.68;
	float sweep = sin(drift + 0.48 * sin(s * 3.05 + flow * 0.84));
	float lift = sin(drift * 0.71 + s * 0.53 + 0.36 + layer * 1.21);
	vec3 radial = normalize(MODELVIEW_MATRIX[0].xyz) * sweep
		+ normalize(MODELVIEW_MATRIX[1].xyz) * lift;
	float taper = mix(core ? 0.42 : 0.36, 1.0, smoothstep(0.55, core ? 2.25 : 2.85, eye_distance));
	float outward = mix(0.21, layer < 1.5 ? 1.31 : 1.05, 0.5 + 0.5 * sweep);
	float lane_side = layer < 1.5 ? -1.0 : 1.0;
	vec3 wisp_offset = minor_axis * (lane_side * outward) + radial * 0.17;
	center += (core ? radial * 0.048 : wisp_offset * taper) * width * window;

	float cross_extent = width * taper * (core ? 1.08 : 0.52);
	float projected_extent = axial_extent * side;
	float cap_extent = cross_extent * (1.0 - side);
	float longitudinal_extent = length(vec2(projected_extent, cap_extent));
	VERTEX = center + major_axis * particle_uv.x * longitudinal_extent
		+ minor_axis * particle_uv.y * cross_extent;

	vec2 fade = core ? camera_fade * vec2(0.85, 0.70) : camera_fade;
	float lens = smoothstep(fade.x, max(fade.y, fade.x + 0.05), eye_distance);
	// Decrease each card's contribution where several tiles project onto the same spot.
	float overlap = min(1.0, (interval * side * 1.12 + 0.002) / max(longitudinal_extent, 0.002));
	coverage = lens * overlap * smoothstep(0.005, 0.22, shaft_span) * float(width > 0.0);
}

void fragment() {
	bool core = layer < 0.5;
	float energy = max(core ? core_intensity : halo_intensity, 0.0);
	float along = distance_along;
	float flow = TIME * flow_speed;
	float upstream = along * 4.38 + flow * 4.12 + layer * 2.28;
	float flow_mix = 0.55 + 0.45 * sin(upstream + 0.66 * sin(along * 3.52 - flow * 1.48));
	float across = particle_uv.y;
	float axial = max(0.0, 1.0 - abs(particle_uv.x) * 1.12);
	float card_edge = 1.0 - smoothstep(0.72, 1.0, abs(across));
	float ends = smoothstep(0.0, min(0.06, shaft_span * 0.25), along)
		* smoothstep(0.0, min(core ? 0.12 : 0.25, shaft_span * 0.30), shaft_span - along);
	float main_strand = exp(-across * across * 18.0);
	float haze = exp(-across * across * 3.8);
	float secondary = across - 0.41 * sin(upstream * 0.60 + layer * 0.91);
	float loose_strand = exp(-secondary * secondary * 42.0);
	float core_density = main_strand * mix(0.72, 0.84, flow_mix) + haze * 0.14;
	float wisp_peak = smoothstep(0.22, 0.79, flow_mix);
	float wisps = main_strand * mix(0.06, 0.46, wisp_peak)
		+ loose_strand * mix(0.01, 0.16, wisp_peak) + haze * 0.07;
	wisps *= mix(1.0, 0.76, smoothstep(1.0, 2.0, layer));
	float hot = core ? mix(0.58, 0.72, flow_mix) : mix(0.13, 0.46, flow_mix);
	vec3 saturated_green = energy_tint.rgb * vec3(0.92, 1.08, 0.86);
	vec3 pale_green = filament_tint.rgb * vec3(0.77, 1.02, 0.82);
	vec3 radiance = mix(saturated_green, pale_green, hot) * energy * (core ? 1.0 : 0.83);
	float peak = max(radiance.g, max(radiance.r, radiance.b));
	ALBEDO = radiance / (1.0 + 0.80 * max(peak - 1.0, 0.0));
	ALPHA = (core ? core_density : wisps) * axial * card_edge * ends * coverage * carrier_visibility;
}
