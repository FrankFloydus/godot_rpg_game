shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D flame_flipbook : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D opaque_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform float radiance_scale = 3.0;
instance uniform float frame_cursor = 0.0;

const vec2 FRAME_GRID = vec2(8.0, 12.0);
const float FRAME_COUNT = 96.0;
const float FRAME_GUTTER = 16.0;

void vertex() {
	vec3 up = normalize(MODEL_MATRIX[1].xyz);
	vec3 eye_offset = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	if (PROJECTION_MATRIX[3].w == 1.0) {
		eye_offset = INV_VIEW_MATRIX[2].xyz;
	}
	vec3 right = cross(up, eye_offset);
	if (dot(right, right) < 0.0001) {
		right = INV_VIEW_MATRIX[0].xyz;
	}
	right = normalize(right);
	vec3 facing = normalize(cross(right, up));
	vec2 scale = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec4 anchor = MODELVIEW_MATRIX[3];
	MODELVIEW_MATRIX = mat4(
		VIEW_MATRIX * vec4(right * scale.x, 0.0),
		VIEW_MATRIX * vec4(up * scale.y, 0.0),
		VIEW_MATRIX * vec4(facing, 0.0),
		anchor);
}

vec4 sample_frame(float index, vec2 pixel, vec2 tile, vec2 atlas, float mip) {
	vec2 cell = vec2(mod(index, FRAME_GRID.x), floor(index / FRAME_GRID.x));
	return textureLod(flame_flipbook, (cell * tile + pixel) / atlas, mip);
}

float surface_clearance(vec2 uv, mat4 inv_projection, float fragment_z) {
	float device_depth = textureLod(opaque_depth, uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	device_depth = device_depth * 2.0 - 1.0;
#endif
	vec4 surface = inv_projection * vec4(uv * 2.0 - 1.0, device_depth, 1.0);
	float scene_z = surface.z / max(abs(surface.w), 0.00001);
	return smoothstep(0.0, 0.011, fragment_z - scene_z);
}

void fragment() {
	vec2 atlas = vec2(textureSize(flame_flipbook, 0));
	vec2 tile = atlas / FRAME_GRID;
	vec2 interior = tile - 2.0 * FRAME_GUTTER;
	vec2 pixel = UV * interior + vec2(FRAME_GUTTER);
	float footprint = max(length(dFdx(pixel)), length(dFdy(pixel)));
	// The guarded tile is wide enough for a mip footprint of eight source texels.
	float mip = clamp(log2(max(footprint, 1.0)), 0.0, 3.0);
	float index = floor(frame_cursor);
	vec4 first = sample_frame(index, pixel, tile, atlas, mip);
	vec4 next = sample_frame(mod(index + 1.0, FRAME_COUNT), pixel, tile, atlas, mip);
	vec4 fire = mix(first, next, fract(frame_cursor));
	if (fire.a < 0.002) {
		discard;
	}
	// The file stores premultiplied radiance. Godot's blend mode multiplies ALBEDO by alpha.
	ALBEDO = fire.rgb * (radiance_scale / fire.a);
	ALPHA = fire.a * surface_clearance(SCREEN_UV, INV_PROJECTION_MATRIX, VERTEX.z);
}
