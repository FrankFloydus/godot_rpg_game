shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D flow_map : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D contact_map : hint_default_black, filter_linear_mipmap, repeat_disable;
instance uniform vec4 energy_tint : source_color = vec4(0.28, 0.52, 0.15, 1.0);
instance uniform vec4 filament_tint : source_color = vec4(0.75, 0.90, 0.49, 1.0);
instance uniform float layer_energy = 1.0;
instance uniform float carrier_visibility = 1.0;
instance uniform float impact_pulse = 0.0;
instance uniform float impact_phase = 1.0;
instance uniform float receiver_flow_speed = 1.65;
instance uniform float receiver_trail_opacity = 1.0;

void vertex() {
	// Use the current view basis so the same material can also be inspected in the editor.
	vec3 size = vec3(length(MODELVIEW_MATRIX[0].xyz), length(MODELVIEW_MATRIX[1].xyz),
		length(MODELVIEW_MATRIX[2].xyz));
	MODELVIEW_MATRIX[0] = vec4(size.x, 0.0, 0.0, 0.0);
	MODELVIEW_MATRIX[1] = vec4(0.0, size.y, 0.0, 0.0);
	MODELVIEW_MATRIX[2] = vec4(0.0, 0.0, size.z, 0.0);
}

vec2 rotate_layer(vec2 position, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * position.x - s * position.y, s * position.x + c * position.y);
}

float density_sample(sampler2D map, vec2 uv) {
	vec2 border = min(uv, 1.0 - uv);
	float padding = smoothstep(0.0, 0.055, min(border.x, border.y));
	return texture(map, clamp(uv, vec2(0.0), vec2(1.0))).r * padding;
}

float gather(vec2 point, float delay, float angle, float phase, float time) {
	float sweep = smoothstep(0.0, 1.0, clamp((phase - delay) / (1.0 - delay), 0.0, 1.0));
	float envelope = smoothstep(delay, delay + 0.14, phase) * (1.0 - smoothstep(0.75, 1.0, phase));
	float scale = mix(1.12, 0.23, sweep);
	vec2 local = rotate_layer(point, angle + 0.16 * sweep) / scale;
	local.y += 0.038 * sin(local.x * 7.9 - time * 2.3 + angle);
	local.x += 0.018 * sin(local.y * 11.6 + time * 2.7);
	// The generated wisps converge near the right side of the source image.
	vec2 uv = vec2(0.853, 0.503) + local * vec2(0.73, 0.86);
	return density_sample(flow_map, uv) * envelope;
}

void fragment() {
	vec2 point = (UV - vec2(0.5)) * 2.0;
	float pulse = clamp(impact_pulse, 0.0, 1.0);
	float phase = clamp(impact_phase, 0.0, 1.0);
	float time = TIME * receiver_flow_speed;
	float primary = gather(point, 0.0, -0.07, phase, time);
	float opposing = gather(point, 0.09, 3.03, phase, time) * 0.80;
	float lower = gather(point, 0.16, -1.11, phase, time) * 0.48;
	float stream_density = max(primary, max(opposing, lower)) * receiver_trail_opacity;

	// The denser contact stays local while two offset texture layers expose different folds.
	vec2 close = point * vec2(2.42, 2.72);
	close.y *= 1.0 + 0.41 * smoothstep(0.0, 0.3, -close.y);
	close += vec2(sin(close.y * 5.2 + time * 1.34), cos(close.x * 4.1 - time * 1.8)) * 0.024;
	float inner_a = density_sample(contact_map, vec2(0.46, 0.535) + rotate_layer(close, 0.12 + phase * 0.12));
	float inner_b = density_sample(contact_map, vec2(0.54, 0.44) + rotate_layer(close * 1.36, -0.94));
	float contact_density = max(inner_a, inner_b * 0.72) * mix(0.72, 1.13, pulse);

	float draw_alpha = smoothstep(0.025, 0.56, stream_density) * 0.72;
	float contact_alpha = smoothstep(0.020, 0.57, contact_density) * mix(0.72, 0.98, pulse);
	float silver = smoothstep(0.24, 0.84, max(contact_density, stream_density));
	float folds = smoothstep(0.055, 0.54, max(contact_density, stream_density));
	vec3 shadow = energy_tint.rgb * vec3(0.72, 0.88, 0.61);
	vec3 diffuse = mix(shadow * 0.45, energy_tint.rgb * 1.22, folds);
	vec3 highlights = filament_tint.rgb * (0.25 + 0.73 * pulse) * silver;
	float edge = 1.0 - smoothstep(0.86, 0.997, max(abs(point.x), abs(point.y)));
	float emission = layer_energy / (1.0 + 0.62 * max(0.0, layer_energy - 1.0));
	ALBEDO = (diffuse + highlights) * emission;
	ALPHA = (1.0 - (1.0 - draw_alpha) * (1.0 - contact_alpha)) * carrier_visibility * edge;
}
