shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec2 shadow_center = vec2(0.50, 0.18);
uniform float shadow_radius = 0.54;
instance uniform float windup = 0.0;

void fragment() {
	float radius = length(UV);
	float shadow = length(UV - shadow_center);
	float footprint = max(radius - 1.0, shadow_radius - shadow);
	float aa = clamp(fwidth(footprint), 0.007, 0.026);
	float inside = 1.0 - smoothstep(-aa, aa, footprint);
	float edge = 1.0 - smoothstep(0.009, 0.026 + aa, abs(footprint));
	float fill = 1.0 - smoothstep(windup - aa, windup + aa, radius);
	float grain = 0.86 + 0.14 * sin(UV.x * 64.0 + UV.y * 24.0) * sin(UV.y * 78.0);
	vec3 flare = vec3(1.0, 0.16, 0.041);
	ALBEDO = flare * (0.50 + 0.34 * fill + 0.3 * edge) * grain;
	EMISSION = flare * (0.11 * fill + 0.54 * edge);
	ALPHA = clamp(inside * (0.10 + 0.28 * fill) * grain + edge * 0.62, 0.0, 0.84);
}
