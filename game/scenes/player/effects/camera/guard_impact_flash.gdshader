shader_type canvas_item;
render_mode blend_add, unshaded;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.77, 0.44, 1.0);

void fragment() {
	vec2 point = (UV - vec2(0.5)) * 2.0;
	float front = mix(0.12, 0.70, progress);
	float specks = 0.0;
	for (int index = 0; index < 5; index++) {
		float seed = float(index);
		float angle = seed * 2.39996 + 0.35;
		vec2 direction = vec2(cos(angle), sin(angle));
		float travel = dot(point, direction) - front * mix(0.58, 1.0, fract(seed * 0.327));
		float across = dot(point, vec2(-direction.y, direction.x));
		specks += exp(-abs(travel) * 15.0 - across * across * 630.0);
	}
	float center = exp(-dot(point, point) * 43.0) * (1.0 - smoothstep(0.0, 0.34, progress));
	float edge = 1.0 - smoothstep(0.72, 0.98, length(point));
	float fade = 1.0 - smoothstep(0.08, 1.0, progress);
	COLOR = vec4(mix(tint.rgb, vec3(1.0), center * 0.65), edge * fade * (center * 0.46 + specks * 0.64));
}
