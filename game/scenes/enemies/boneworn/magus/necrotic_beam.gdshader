shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform bool sheath = false;
instance uniform vec4 energy_tint : source_color = vec4(0.12, 0.45, 0.26, 1.0);
instance uniform vec4 filament_tint : source_color = vec4(0.60, 0.93, 0.63, 1.0);
instance uniform float layer_energy = 1.0;
instance uniform float flow_speed = 1.0;
instance uniform vec2 camera_fade = vec2(0.65, 1.80);
instance uniform float segment_length = 1.0;
instance uniform float axis_sign = -1.0;
instance uniform float carrier_visibility = 1.0;

varying float distance_along;
varying float across_beam;

void vertex() {
	// Unwrap the cylinder's side vertices into one continuous view-facing strip.
	// Its existing rings give us a subdivided, editable carrier in the scene.
	distance_along = (0.5 + VERTEX.y * axis_sign) * segment_length;
	across_beam = UV.x * 2.0 - 1.0;
	vec3 center = (MODEL_MATRIX * vec4(0.0, VERTEX.y, 0.0, 1.0)).xyz;
	vec3 camera_delta = INV_VIEW_MATRIX[3].xyz - center;
	float camera_distance = length(camera_delta);
	vec3 to_camera = camera_delta / max(camera_distance, 0.001);
	vec3 beam_axis = normalize(MODEL_MATRIX[1].xyz);
	float mesh_width_scale = length(MODEL_MATRIX[0].xyz);
	vec3 mesh_x = MODEL_MATRIX[0].xyz / max(mesh_width_scale, 0.001);
	vec3 mesh_z = normalize(MODEL_MATRIX[2].xyz);
	vec3 view_right = cross(beam_axis, to_camera);
	float lateral = length(view_right);
	vec2 local_right = lateral > 0.0001
		? vec2(dot(view_right, mesh_x), dot(view_right, mesh_z)) / lateral : vec2(1.0, 0.0);
	float axial = 1.0 - smoothstep(0.16, 0.46, lateral);
	// Perspective can blow out the profile even when the close intersection
	// is off-axis to the camera. Limit width in that region in both layers.
	float halo_taper = mix(0.08, 1.0, smoothstep(0.54, 2.4, camera_distance));
	float core_taper = mix(0.30, 1.0, smoothstep(0.42, 1.60, camera_distance));
	float view_taper = (sheath ? halo_taper : core_taper) * mix(1.0, 0.74, axial);
	float tail_taper = mix(sheath ? 0.60 : 0.13, 1.0, carrier_visibility);
	float radius = length(VERTEX.xz) * (sheath ? 2.72 : mix(1.12, 1.0, smoothstep(1.0, 3.0, camera_distance)));
	vec2 cross_section = local_right * across_beam * radius * view_taper;
	if (sheath) {
		// Near the axis, move the faint filaments around the real core in
		// both lateral directions so their advance reads in depth.
		float u = distance_along / segment_length;
		float ends = smoothstep(0.0, 0.11, u) * (1.0 - smoothstep(0.83, 1.0, u));
		float camera_clearance = smoothstep(0.42, 0.98, camera_distance);
		float phase = distance_along * 2.9 - TIME * flow_speed * 7.0;
		vec2 local_up = vec2(-local_right.y, local_right.x);
		vec2 orbit = local_right * cos(phase) + local_up * sin(phase);
		float twist = axial * 0.53 * sin(phase + 0.68);
		cross_section = (local_right * cos(twist) + local_up * sin(twist))
			* across_beam * radius * view_taper;
		cross_section += orbit * (0.036 * axial * ends * camera_clearance / max(mesh_width_scale, 0.001));
	}
	VERTEX.xz = cross_section * tail_taper;
}

void fragment() {
	float along = distance_along;
	float u = along / segment_length;
	float x = across_beam;
	float t = TIME * flow_speed;
	float along_tips = smoothstep(0.0, 0.05, along) * smoothstep(0.0, sheath ? 0.19 : 0.11, segment_length - along);
	float outer_fade = 1.0 - smoothstep(0.82, 1.0, abs(x));
	float camera_distance = length(VERTEX);
	float distance_fade = smoothstep(camera_fade.x, camera_fade.y, camera_distance);
	float near_energy = sheath ? mix(0.22, 1.0, smoothstep(0.49, 2.12, camera_distance))
		: mix(0.74, 1.0, smoothstep(0.42, 1.58, camera_distance));
	float origin = exp(-along * 13.0);

	float meander = sin(u * 15.0 + t * 1.9) * 0.26 + sin(u * 22.0 - t * 1.2) * 0.17;
	float secondary = sin(u * 13.0 - t * 1.8) * 0.30 + sin(u * 27.0 + t * 0.9) * 0.17;
	float threading = smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.84, 1.0, u));
	float ribbon_a = (x - (0.42 + meander) * threading) * 34.0;
	float ribbon_b = (x - (-0.43 + secondary) * threading) * 27.0;
	float ribbon_c = (x - (0.26 + secondary * 0.70) * threading) * 42.0;
	float ribbon_d = (x - (-0.26 + meander * 0.75) * threading) * 36.0;
	float fibers = (exp(-ribbon_a * ribbon_a) + exp(-ribbon_b * ribbon_b)
		+ 0.49 * (exp(-ribbon_c * ribbon_c) + exp(-ribbon_d * ribbon_d))) * threading;
	float broad_halo = exp(-x * x * 9.0) * (0.38 + 0.16 * sin(along * 7.9 - t * 4.7));
	float hot_line = exp(-x * x * 2.7);
	float current = 0.86 + 0.14 * sin(along * 12.0 - t * 14.0);
	vec3 tint = mix(energy_tint.rgb, filament_tint.rgb, sheath ? 0.24 + 0.31 * fibers : 0.91);
	float layer = sheath ? min(broad_halo + 0.43 * fibers, 1.0) : hot_line;
	vec3 radiant = tint * layer_energy * (current + origin * 0.44);
	float peak = max(radiant.g, max(radiant.r, radiant.b));

	// Preserve the saturated green around the hot line at high Inspector values.
	ALBEDO = radiant * near_energy / (1.0 + 0.60 * max(peak - 1.0, 0.0));
	ALPHA = along_tips * outer_fade * distance_fade * layer * carrier_visibility;
}
