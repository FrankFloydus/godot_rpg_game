shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 core_color : source_color = vec4(1.0, 0.19, 0.064, 1.0);
uniform vec4 halo_color : source_color = vec4(0.9, 0.022, 0.005, 1.0);
uniform float core_energy : hint_range(0.0, 8.0, 0.01) = 2.4;
uniform float halo_energy : hint_range(0.0, 2.0, 0.01) = 0.22;
instance uniform float motion_boost : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float radius = length(UV * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.16, 0.43, radius);
	float halo = pow(1.0 - smoothstep(0.21, 1.0, radius), 2.0);
	float facing = smoothstep(0.12, 0.48, dot(normalize(NORMAL), VIEW));
	ALBEDO = core_color.rgb * core * core_energy * (1.0 + 0.30 * motion_boost)
		+ halo_color.rgb * halo * halo_energy * (1.0 + 0.18 * motion_boost);
	ALPHA = facing * (1.0 - smoothstep(0.85, 1.0, radius));
}
