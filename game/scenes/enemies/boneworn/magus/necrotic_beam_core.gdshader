shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never, depth_test_disabled, shadows_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
instance uniform vec4 energy_tint : source_color = vec4(0.12, 0.45, 0.26, 1.0);
instance uniform vec4 filament_tint : source_color = vec4(0.60, 0.93, 0.63, 1.0);
instance uniform float layer_energy = 1.0;
instance uniform float flow_speed = 1.0;
instance uniform vec2 camera_fade = vec2(0.55, 1.26);
instance uniform float segment_length = 1.0;
instance uniform float axis_sign = -1.0;
instance uniform float carrier_visibility = 1.0;

varying vec3 beam_point;
varying flat vec3 beam_eye;
varying flat float core_radius;

void vertex() {
	// Work in meters around the real segment axis, independent of the mesh scale.
	vec3 mesh_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 eye_offset = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
	beam_eye = vec3(dot(eye_offset, MODEL_MATRIX[0].xyz), dot(eye_offset, MODEL_MATRIX[1].xyz),
		dot(eye_offset, MODEL_MATRIX[2].xyz)) / max(mesh_scale, vec3(0.001));
	beam_eye.y *= axis_sign;
	core_radius = 0.03 * mesh_scale.x;
	VERTEX.xz *= 3.8;
	beam_point = VERTEX * mesh_scale;
	beam_point.y *= axis_sign;
}

float smoothly_end(float along, float length_m) {
	return smoothstep(0.0, 0.055, along) * smoothstep(0.0, 0.14, length_m - along);
}

void fragment() {
	vec3 ray = normalize(beam_point - beam_eye);
	float half_length = segment_length * 0.5;
	float axis_speed = abs(ray.y) > 0.00001 ? ray.y : 0.00001;
	vec2 caps = (vec2(-half_length, half_length) - beam_eye.y) / axis_speed;
	float entry = max(min(caps.x, caps.y), 0.0);
	float exit_distance = max(caps.x, caps.y);
	float proxy_radius = core_radius * 3.8;
	float radial_speed = max(dot(ray.xz, ray.xz), 0.0000001);
	float b = dot(beam_eye.xz, ray.xz);
	float c = dot(beam_eye.xz, beam_eye.xz) - proxy_radius * proxy_radius;
	float discriminant = b * b - radial_speed * c;
	if (discriminant <= 0.0) {
		discard;
	}
	float root = sqrt(discriminant);
	entry = max(entry, (-b - root) / radial_speed);
	exit_distance = min(exit_distance, (-b + root) / radial_speed);
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2.0 - 1.0;
#endif
	vec4 scene_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	exit_distance = min(exit_distance, length(scene_view.xyz / max(abs(scene_view.w), 0.00001)));
	if (exit_distance <= entry) {
		discard;
	}

	const int sample_count = 24;
	float step_m = (exit_distance - entry) / float(sample_count);
	float stream_density = 0.0;
	float vapor_density = 0.0;
	float knot_density = 0.0;
	float drift_time = TIME * flow_speed;
	for (int sample_index = 0; sample_index < sample_count; sample_index++) {
		float dist = entry + (float(sample_index) + 0.5) * step_m;
		vec3 point = beam_eye + ray * dist;
		float along = point.y + half_length;
		float caster_join = smoothstep(0.01, 0.31, along);
		float endpoint_fade = smoothly_end(along, segment_length);
		float lens = smoothstep(camera_fade.x, camera_fade.y, dist);
		float radius = core_radius * mix(0.40, 1.0, smoothstep(0.35, 1.95, dist));
		radius *= mix(0.25, 1.0, carrier_visibility);
		vec2 radial = point.xz / max(radius, 0.0001);

		// Slow broad curls carry finer threads. Changing their pitch along the
		// axis lets the silhouettes open and close without turning as one tube.
		float curl = along * 5.2 + drift_time * 2.3 + 0.84 * sin(along * 2.7 - drift_time * 1.6);
		vec2 lean = vec2(sin(along * 3.14 + drift_time * 1.33),
			sin(along * 2.46 - drift_time * 1.57 + 0.42)) * (0.26 * caster_join);
		vec2 thread_a = lean + vec2(cos(curl), sin(curl)) * (0.64 * caster_join);
		float curl_b = curl * 0.84 + 2.65 + 0.39 * sin(along * 3.42 + drift_time * 1.07);
		vec2 thread_b = lean + vec2(cos(curl_b), sin(curl_b)) * (0.78 * caster_join);
		float grain_a = 0.55 + 0.45 * sin(along * 8.8 + drift_time * 5.4 +
			0.72 * sin(along * 4.1 + drift_time * 1.4));
		float grain_b = 0.56 + 0.44 * sin(along * 10.1 + drift_time * 4.3 + 2.16);
		float shape_a = dot(radial - thread_a, radial - thread_a);
		float shape_b = dot(radial - thread_b, radial - thread_b);
		float stream_a = 1.0 - smoothstep(0.035, mix(0.19, 0.30, grain_a), shape_a);
		float stream_b = 1.0 - smoothstep(0.025, mix(0.12, 0.22, grain_b), shape_b);

		float knot_a = pow(max(0.0, sin(along * 6.4 + drift_time * 7.9 + 1.3)), 5.0);
		float knot_b = pow(max(0.0, sin(along * 7.25 + drift_time * 6.7 + 4.1)), 5.0);
		float thread = stream_a * mix(0.62, 1.0, grain_a) + stream_b * mix(0.35, 0.69, grain_b);
		float anchor = exp(-dot(radial, radial) * 5.5) * mix(0.68, 0.16, caster_join);
		float haze = exp(-shape_a * 0.8) * (0.25 + 0.38 * grain_a)
			+ exp(-shape_b * 1.3) * (0.15 + 0.27 * grain_b);
		float mask = endpoint_fade * lens;
		stream_density += (thread + anchor) * mask;
		vapor_density += haze * mask;
		knot_density += (0.86 * knot_a * stream_a + 0.66 * knot_b * stream_b) * mask;
	}

	float response = mix(4.0, 46.0, smoothstep(0.04, 0.52, length(ray.xz))) * step_m;
	float filament = 1.0 - exp(-stream_density * response);
	float vapor = 1.0 - exp(-vapor_density * response * 0.17);
	float knots = 1.0 - exp(-knot_density * response);
	vec3 dark_green = energy_tint.rgb * vec3(1.34, 1.00, 0.60);
	vec3 pale_green = filament_tint.rgb * vec3(1.05, 0.95, 0.54);
	float body = smoothstep(0.055, 0.52, filament);
	float hot = smoothstep(0.25, 0.76, filament + knots * 0.37);
	vec3 stained_light = mix(dark_green * 1.27, pale_green * 0.85, hot);
	stained_light += pale_green * knots * 0.22;
	float energy = layer_energy / (1.0 + 0.27 * max(0.0, layer_energy - 1.0));
	ALBEDO = stained_light * energy;
	ALPHA = max(body, vapor * 0.21) * carrier_visibility;
}
