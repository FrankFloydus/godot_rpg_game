shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, specular_disabled, fog_disabled;

uniform sampler2D side_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D front_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D side_motion : filter_linear, repeat_disable;
uniform sampler2D front_motion : filter_linear, repeat_disable;
uniform float brightness : hint_range(0.0, 4.0) = 1.3;

const float ATLAS_COLUMNS = 3.0;
const float ATLAS_FRAMES = 9.0;
const float MOTION_RANGE = 0.095;

varying flat vec2 flight_on_screen;
varying flat float facing;
varying flat float frame_cursor;

vec2 atlas_uv(vec2 cell_uv, float frame_index) {
	vec2 cell = vec2(mod(frame_index, ATLAS_COLUMNS), floor(frame_index / ATLAS_COLUMNS));
	return (cell + clamp(cell_uv, vec2(0.003), vec2(0.997))) / ATLAS_COLUMNS;
}

vec3 atlas_sample(sampler2D atlas, vec2 cell_uv, float frame_index) {
	vec3 value = texture(atlas, atlas_uv(cell_uv, frame_index)).rgb;
	vec2 edge = smoothstep(vec2(0.0), vec2(0.025), min(cell_uv, 1.0 - cell_uv));
	return max(value - vec3(0.002), vec3(0.0)) * edge.x * edge.y;
}

vec3 animated_flame(sampler2D atlas, sampler2D motion_atlas, vec2 cell_uv) {
	float index = floor(frame_cursor);
	float phase = fract(frame_cursor);
	// Each tile stores the path from this frame to the next in RG and the return path in BA.
	vec4 motion = (texture(motion_atlas, atlas_uv(cell_uv, index)) * 255.0 - 128.0) * (MOTION_RANGE / 127.0);
	vec3 previous = atlas_sample(atlas, cell_uv - motion.rg * phase, index);
	vec3 next = atlas_sample(atlas, cell_uv - motion.ba * (1.0 - phase), mod(index + 1.0, ATLAS_FRAMES));
	return mix(previous, next, phase);
}

void vertex() {
	vec4 origin = MODELVIEW_MATRIX[3];
	vec3 flight = normalize(-MODELVIEW_MATRIX[2].xyz);
	vec3 to_eye = normalize(-origin.xyz);
	facing = abs(dot(flight, to_eye));
	vec3 projected = flight - to_eye * dot(flight, to_eye);
	vec2 projected_uv = vec2(projected.x, -projected.y);
	flight_on_screen = dot(projected_uv, projected_uv) > 0.00001
		? normalize(projected_uv) : vec2(1.0, 0.0);
	frame_cursor = fract(INSTANCE_CUSTOM.z) * ATLAS_FRAMES;

	MODELVIEW_MATRIX = mat4(
		vec4(length(MODELVIEW_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODELVIEW_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0),
		origin
	);
}

void fragment() {
	vec2 quad_offset = UV - 0.5;
	vec2 across = vec2(-flight_on_screen.y, flight_on_screen.x);
	vec2 side_uv = vec2(dot(quad_offset, flight_on_screen), dot(quad_offset, across));
	side_uv.x *= 1.18 / mix(1.0, 0.64, facing);
	side_uv += vec2(mix(0.71, 0.835, facing), 0.50);
	vec2 front_uv = quad_offset * 1.95 + 0.5;
	float front_weight = smoothstep(0.47, 0.90, facing);
	vec3 radiance = mix(animated_flame(side_atlas, side_motion, side_uv),
		animated_flame(front_atlas, front_motion, front_uv), front_weight);
	float intensity = max(radiance.g, max(radiance.r, radiance.b));
	if (intensity < 0.001) {
		discard;
	}
	ALBEDO = pow(radiance, vec3(0.85)) * vec3(0.82, 1.0, 1.08) * brightness;
	ALPHA = smoothstep(0.001, 0.018, intensity);
}
