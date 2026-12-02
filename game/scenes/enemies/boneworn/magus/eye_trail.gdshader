shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 trail_color : source_color = vec4(1.0, 0.075, 0.014, 1.0);
uniform float trail_energy : hint_range(0.0, 5.0, 0.01) = 2.0;

void fragment() {
	float across = abs(UV.x * 2.0 - 1.0);
	float streak = 1.0 - smoothstep(0.10, 0.70, across);
	float feather = pow(max(1.0 - across, 0.0), 2.0);
	ALBEDO = trail_color.rgb * trail_energy;
	ALPHA = COLOR.a * (0.74 * streak + 0.26 * feather);
}
