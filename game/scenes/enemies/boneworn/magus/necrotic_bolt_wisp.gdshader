shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, specular_disabled;

uniform sampler2D cloud_map : filter_linear_mipmap, repeat_disable;
uniform vec4 shadow_tint : source_color = vec4(0.18, 0.31, 0.24, 1.0);
uniform vec4 vapor_tint : source_color = vec4(0.32, 0.54, 0.42, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.58;
instance uniform vec2 camera_fade = vec2(0.0, 0.01);
instance uniform float particle_energy = 1.0;

varying flat float particle_age;
varying flat float particle_seed;

void vertex() {
	particle_age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	particle_seed = fract(INSTANCE_CUSTOM.z);
	float angle = particle_seed * TAU + particle_age * 1.35;
	vec2 width_axis = vec2(cos(angle), sin(angle));
	vec2 height_axis = vec2(-width_axis.y, width_axis.x);
	float expansion = mix(0.58, 1.21, particle_age);
	MODELVIEW_MATRIX = mat4(
		vec4(width_axis * length(MODELVIEW_MATRIX[0].xyz) * expansion, 0.0, 0.0),
		vec4(height_axis * length(MODELVIEW_MATRIX[1].xyz) * expansion, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0),
		MODELVIEW_MATRIX[3]
	);
}

void fragment() {
	vec2 lookup = UV * 0.52 + vec2(particle_seed * 0.27, fract(particle_seed * 4.13) * 0.34);
	lookup.y += particle_age * 0.11;
	float folds = texture(cloud_map, lookup).r;
	float shape = 1.0 - smoothstep(0.16, 0.96, length(UV * 2.0 - 1.0));
	float body = smoothstep(0.13, 0.54, folds + 0.14 * shape);
	float remaining = 1.0 - smoothstep(0.10, 0.95, particle_age);
	ALBEDO = mix(shadow_tint.rgb, vapor_tint.rgb, smoothstep(0.20, 0.63, folds));
	ALPHA = body * shape * remaining * opacity * particle_energy
		* smoothstep(camera_fade.x, camera_fade.y, length(VERTEX));
}
