shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 pigment : source_color = vec4(1.0, 0.40, 0.13, 1.0);
instance uniform float intensity = 0.8;

void fragment() {
	vec2 point = (UV - 0.5) * 2.12;
	float radius = length(point);
	float aa = clamp(fwidth(radius), 0.002, 0.022);
	float outline = 1.0 - smoothstep(0.006, 0.012 + aa, abs(radius - 1.0));
	float halo = 1.0 - smoothstep(0.015, 0.054, abs(radius - 1.0));
	float glow = 1.0 - smoothstep(0.1, 0.9, radius);
	float arc = outline * 0.66 + halo * 0.23 + glow * 0.38;
	ALBEDO = pigment.rgb * arc;
	EMISSION = pigment.rgb * arc;
	ALPHA = clamp(arc * intensity, 0.0, 0.82);
}
