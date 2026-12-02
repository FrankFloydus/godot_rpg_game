shader_type spatial;
render_mode diffuse_burley, specular_disabled;

uniform sampler2D stone_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cover_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cover_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tone : source_color = vec4(0.8, 0.8, 0.8, 1.0);
uniform vec4 cover_tone : source_color = vec4(0.8, 0.8, 0.8, 1.0);
uniform vec2 tile_metres = vec2(3.0, 3.0);
uniform vec2 cover_tile_metres = vec2(2.0, 2.0);
uniform float relief : hint_range(0.0, 2.0) = 0.6;
uniform float cover_relief : hint_range(0.0, 2.0) = 0.45;
uniform bool blend_cover = false;

varying vec3 world_position;
varying vec3 world_normal;

float value_noise(vec2 position) {
	vec2 whole = floor(position);
	vec2 fraction = fract(position);
	vec2 soft = fraction * fraction * (3.0 - 2.0 * fraction);
	vec4 phases = vec4(0.0, 11.7, 37.3, 49.0) + dot(whole, vec2(11.7, 37.3));
	vec4 corners = fract(sin(phases) * 43758.55);
	return mix(mix(corners.x, corners.y, soft.x), mix(corners.z, corners.w, soft.x), soft.y);
}

vec3 triplanar_color(sampler2D source, vec3 point, vec2 scale, vec3 weights) {
	vec2 x_axis = point.zy / scale;
	vec2 y_axis = point.xz / scale;
	vec2 z_axis = point.xy / scale;
	return texture(source, x_axis).rgb * weights.x
		+ texture(source, y_axis).rgb * weights.y
		+ texture(source, z_axis).rgb * weights.z;
}

vec3 triplanar_slope(sampler2D source, vec3 point, vec2 scale, vec3 weights) {
	vec2 x_axis = texture(source, point.zy / scale).rg * 2.0 - 1.0;
	vec2 y_axis = texture(source, point.xz / scale).rg * 2.0 - 1.0;
	vec2 z_axis = texture(source, point.xy / scale).rg * 2.0 - 1.0;
	return vec3(0.0, x_axis.y, x_axis.x) * weights.x
		+ vec3(y_axis.x, 0.0, y_axis.y) * weights.y
		+ vec3(z_axis.x, z_axis.y, 0.0) * weights.z;
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 base_normal = normalize(world_normal);
	vec3 weights = pow(abs(base_normal), vec3(3.8));
	weights /= dot(weights, vec3(1.0));
	float macro = value_noise(world_position.xz * 0.074 + world_position.y * vec2(0.09, 0.03));
	float middle = value_noise(world_position.xz * 0.31 + world_position.y * vec2(0.04, 0.24));
	vec3 warp = vec3(middle - 0.5, (macro - 0.5) * 0.32, macro - 0.5) * 0.50;
	vec3 point = world_position + warp;
	vec3 paint = triplanar_color(stone_color, point, tile_metres, weights) * tone.rgb;
	vec3 slope = triplanar_slope(stone_normal, point, tile_metres, weights) * relief;
	if (blend_cover) {
		float mix_amount = smoothstep(0.12, 0.90, COLOR.r + (middle - 0.5) * 0.22);
		vec3 cover = triplanar_color(cover_color, point, cover_tile_metres, weights) * cover_tone.rgb;
		vec3 cover_slope = triplanar_slope(cover_normal, point, cover_tile_metres, weights) * cover_relief;
		paint = mix(paint, cover, mix_amount);
		slope = mix(slope, cover_slope, mix_amount);
	}
	float shade_variation = mix(0.75, 1.15, macro * 0.75 + middle * 0.25);
	vec3 perturbation = slope - base_normal * dot(slope, base_normal);
	NORMAL = (VIEW_MATRIX * vec4(normalize(base_normal + perturbation), 0.0)).xyz;
	ALBEDO = paint * shade_variation;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
